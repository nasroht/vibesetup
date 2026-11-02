"""Executable regression tests: Python controller + simulated Codex, no network.

Run from this directory: py -B -m unittest -v test_controller_contract.py
"""
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

ENGINE = Path(__file__).resolve().parents[1] / "Resume-CleanupAudit.py"
spec = importlib.util.spec_from_file_location("audit_controller", ENGINE)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


def fixture():
    temp = tempfile.TemporaryDirectory()
    root = Path(temp.name)
    audit = root / "cleanup-audit-local"
    (audit / "findings").mkdir(parents=True)
    subprocess.run(["git", "init", "-q", str(root)], check=True, capture_output=True)
    entries, records = [], []
    for path in ("README.md", "scripts/helper.py"):
        file = root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(f"# {path}\nimport sys\n", encoding="utf-8")
        entries.append({"path": path, "sha256": mod.file_hash(file), "status": "COMPLETED", "finding": "findings/batch-00001.json"})
        records.append({"path": path, "purpose": "test fixture", "confidence": "LOW",
                        "evidence": [{"line": 1, "observation": "#"}],
                        **{key: [] for key in mod.LIST_FIELDS}})
    mod.atomic_json(audit / "findings" / "batch-00001.json", {"files": records})
    mod.atomic_json(audit / "CLEANUP_MANIFEST.json", {"root": str(root), "commit": "frozen", "files": entries})
    (audit / "CLEANUP_LOG.md").write_text("# Persistent history\n\n## Batch 001\n- KEEP task queue.\n", encoding="utf-8")
    return temp, root, audit


class FakeCodex:
    def __init__(self, bad=False, mutate=None):
        self.calls = 0
        self.bad = bad
        self.mutate = mutate
        self.prompts = []

    def __call__(self, prompt, output, model, provider, root, timeout):
        self.calls += 1
        self.prompts.append(prompt)
        if self.mutate:
            self.mutate(root)
        if self.bad:
            output.write_text("bad {", encoding="utf-8")
            return 0, "", ""
        if "ASSIGNMENTS=" in prompt:
            assigned = json.loads(re.search(r"ASSIGNMENTS=(\[.*?\])\nSOURCE:", prompt).group(1))
            files = []
            for path, index in assigned:
                header = re.search(rf"PATH={re.escape(path)} SHA256=([a-f0-9]+) CHUNK={index}\n", prompt)
                assert header
                proof = re.search(r"L(\d+) part (\d+): (.+)", prompt[header.end():])
                assert proof
                files.append({"path": path, "sha256": header.group(1), "chunk_index": index,
                              "purpose": "source", "confidence": "LOW",
                              "evidence": [{"line": int(proof.group(1)), "part": int(proof.group(2))}],
                              **{key: [] for key in mod.LIST_FIELDS}})
            result = {"files": files}
        else:
            group = re.search(r"BATCH=(ROLLUP-\d+|\d+)\n", prompt)
            index = (int(group.group(1)) if group and group.group(1).isdigit() else group.group(1)) if group else "FINAL"
            result = {"batch": index, "architecture_map": ["Preserve existing source"],
                      "deletion_candidates": [], "consolidation_candidates": [], "api_compatibility_risks": [],
                      "roadmap_steps": [], "deep_review": []}
        output.write_text(json.dumps(result), encoding="utf-8")
        return 0, "", ""


def arguments(root, *more):
    return ["--project-root", str(root), "--scope", "manifest", "--model", "local-model", "--local-provider", "lmstudio", *more]


class ControllerTests(unittest.TestCase):
    def test_first_inventory_is_not_reported_as_source_change(self):
        temp, root, audit = fixture()
        with temp:
            (root / "NEW_DOCUMENT.md").write_text("# Newly discovered\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "all", 262144)
            entry = next(f for f in state["files"] if f["path"] == "NEW_DOCUMENT.md")
            self.assertEqual(entry["status"], "PENDING")
            self.assertEqual(entry["note"], "New file discovered; no previous finding")

    def test_retry_failed_preserves_previously_verified_chunks_across_resume(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("".join(f"# line {i}\n" for i in range(1, 120)), encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            entry = next(f for f in state["files"] if f["path"] == "README.md")
            self.assertGreater(len(entry["chunks"]), 1)
            retained_path = "findings/recovered-first-chunk.json"
            entry["chunks"][0].update(status="VERIFIED", attempts=1, finding=retained_path)
            entry["chunks"][1].update(status="FAILED", attempts=3)
            entry["status"] = "FAILED"
            mod.checkpoint(audit, state)

            restarted = mod.read_state(root, audit, manifest)
            mod.refresh(restarted, root, audit, manifest, "manifest", 262144, retry_failed=True)
            retried = next(f for f in restarted["files"] if f["path"] == "README.md")
            self.assertEqual(retried["status"], "PENDING")
            self.assertEqual(retried["chunks"][0]["status"], "VERIFIED")
            self.assertEqual(retried["chunks"][0]["finding"], retained_path)
            self.assertEqual(retried["chunks"][0]["attempts"], 1)
            self.assertEqual(retried["chunks"][1]["status"], "PENDING")
            self.assertEqual(retried["chunks"][1]["attempts"], 0)
            self.assertNotIn(("README.md", 1), [(f["path"], c["index"]) for f, c in mod.pending_chunks(restarted, 5)])

    def test_grouped_legacy_findings_no_reaudit(self):
        temp, root, audit = fixture()
        with temp:
            fake = FakeCodex()
            self.assertEqual(mod.run(arguments(root, "--once"), runner=fake), 0)
            self.assertEqual(fake.calls, 0)
            state = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual({f["status"] for f in state["files"]}, {"VERIFIED"})

    def test_changed_readme_only_and_legacy_manifest_preserved(self):
        temp, root, audit = fixture()
        with temp:
            before = (audit / "CLEANUP_MANIFEST.json").read_bytes()
            (root / "README.md").write_text("# New README\n", encoding="utf-8")
            fake = FakeCodex()
            self.assertEqual(mod.run(arguments(root, "--once"), runner=fake), 0)
            self.assertEqual(fake.calls, 1)
            self.assertIn("README.md", fake.prompts[0])
            self.assertIn("evidence [{line: integer, part: integer}]", fake.prompts[0])
            self.assertNotIn("observation:", fake.prompts[0])
            self.assertEqual(before, (audit / "CLEANUP_MANIFEST.json").read_bytes())
            record = next(f for f in mod.load_json(audit / "AUDIT_PROGRESS_V2.json")["files"] if f["path"] == "README.md")
            self.assertEqual(record["status"], "VERIFIED")
            self.assertTrue((audit / record["finding"]).is_file())

    def test_historical_log_is_preserved_across_resumes(self):
        temp, root, audit = fixture()
        with temp:
            historical = (audit / "CLEANUP_LOG.md").read_text()
            (root / "README.md").write_text("# Update\n", encoding="utf-8")
            mod.run(arguments(root, "--once"), runner=FakeCodex())
            mod.run(arguments(root, "--once"), runner=FakeCodex())
            result = (audit / "CLEANUP_LOG.md").read_text()
            self.assertIn(historical, result)
            self.assertEqual(result.count(mod.MARK_OPEN), 1)

    def test_dry_run_no_disk_writes_and_no_model_needed(self):
        temp, root, audit = fixture()
        with temp:
            self.assertEqual(mod.run(["--project-root", str(root), "--scope", "manifest", "--dry-run"]), 0)
            self.assertFalse((audit / "AUDIT_PROGRESS_V2.json").exists())
            self.assertFalse((audit / "controller-v2.lock").exists())

    def test_three_invalid_attempts_stop_across_invocations(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# changed\n", encoding="utf-8")
            bad = FakeCodex(bad=True)
            self.assertEqual(mod.run(arguments(root, "--max-work-items", "3"), runner=bad), 2)
            self.assertEqual(bad.calls, 3)
            entry = next(f for f in mod.load_json(audit / "AUDIT_PROGRESS_V2.json")["files"] if f["path"] == "README.md")
            self.assertEqual(entry["status"], "FAILED")
            self.assertEqual(entry["chunks"][0]["attempts"], 3)
            self.assertEqual(mod.run(arguments(root), runner=bad), 2)
            self.assertEqual(bad.calls, 3)
            self.assertEqual(mod.run(arguments(root, "--retry-failed", "--once"), runner=FakeCodex()), 0)

    def test_evidence_is_verified_against_real_source(self):
        temp, root, audit = fixture()
        with temp:
            entry = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            chunk = mod.make_chunks(mod.get_source(root / "README.md"))[0]
            record = {"path": entry["path"], "sha256": entry["sha256"], "chunk_index": 1,
                      "purpose": "example", "confidence": "HIGH", "evidence": [{"line": 1, "observation": "invented evidence"}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            with self.assertRaisesRegex(ValueError, "Insufficient source-backed evidence"):
                mod.verify_chunk_output({"files": [record]}, [(entry, chunk)], root)

    def test_line_references_extract_exact_source_and_separate_interpretation(self):
        temp, root, audit = fixture()
        with temp:
            content = "# exact heading\n• Unicode source punctuation — preserved\n"
            source = root / "README.md"
            source.write_text(content, encoding="utf-8")
            item = {"path": "README.md", "sha256": mod.file_hash(source)}
            chunk = mod.make_chunks(content)[0]
            record = {"path": item["path"], "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "model interpretation", "confidence": "MEDIUM",
                      "evidence": [{"line": 1, "part": 1}, {"line": 2, "part": 1}],
                      **{key: ["model-authored interpretation"] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)[0]
            self.assertEqual([entry["observation"] for entry in accepted["evidence"]], content.splitlines())
            self.assertEqual([entry["line"] for entry in accepted["evidence"]], [1, 2])
            self.assertEqual(accepted["evidence_validation"]["contract"], "python_extracted_line_references")
            self.assertEqual(accepted["evidence_validation"]["scope"], "source location only; not deletion safety")
            self.assertEqual(accepted["model_interpretation"]["purpose"], "model interpretation")
            self.assertEqual(accepted["model_interpretation"]["risks"], ["model-authored interpretation"])
            self.assertEqual(accepted["risks"], accepted["model_interpretation"]["risks"])

    def test_line_references_preserve_chunk_boundaries_and_source_hash_gate(self):
        temp, root, audit = fixture()
        with temp:
            content = "".join(f"line {line}\n" for line in range(1, 121))
            source = root / "README.md"
            source.write_text(content, encoding="utf-8")
            item = {"path": "README.md", "sha256": mod.file_hash(source)}
            chunks = mod.make_chunks(content)
            self.assertGreater(len(chunks), 1)
            outside_line = mod.file_units(root, item)[chunks[1]["start"]][0]
            record = {"path": item["path"], "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "reference", "confidence": "LOW",
                      "evidence": [{"line": outside_line, "part": 1}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            with self.assertRaisesRegex(ValueError, "Insufficient source-backed evidence"):
                mod.verify_chunk_output({"files": [record]}, [(item, chunks[0])], root)

            item["sha256"] = "0" * 64
            record["sha256"] = item["sha256"]
            with self.assertRaisesRegex(ValueError, "Source hash changed"):
                mod.verify_chunk_output({"files": [record]}, [(item, chunks[0])], root)

    def test_line_reference_validation_does_not_mutate_existing_checkpoint(self):
        temp, root, audit = fixture()
        with temp:
            checkpoint = audit / "AUDIT_PROGRESS_V2.json"
            original = b'{"schema_version":2,"files":["preserve exactly"]}\n'
            checkpoint.write_bytes(original)
            content = "# first\n## second\n"
            (root / "README.md").write_text(content, encoding="utf-8")
            item = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            chunk = mod.make_chunks(content)[0]
            record = {"path": item["path"], "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "read-only verification", "confidence": "LOW",
                      "evidence": [{"line": 1, "part": 1}, {"line": 2, "part": 1}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)
            self.assertEqual(checkpoint.read_bytes(), original)

    def test_evidence_repair_keeps_only_source_backed_quotes(self):
        temp, root, audit = fixture()
        with temp:
            text = "# environment\n!.env.example\n" + "".join(f"line {n}\n" for n in range(3, 11)) + "\n\n"
            (root / "README.md").write_text(text, encoding="utf-8")
            item = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            chunk = mod.make_chunks(text)[0]
            proofs = [{"line": 1, "observation": "# environment"},
                      {"line": 2, "observation": r"!\.env\.example"}]
            proofs.extend({"line": n, "observation": f"line {n}"} for n in range(3, 11))
            proofs.extend([{"line": 11, "observation": ""}, {"line": 12, "observation": ""}])
            record = {"path": "README.md", "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "gitignore patterns", "confidence": "HIGH", "evidence": proofs,
                      **{key: [] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)[0]
            self.assertEqual(accepted["evidence_validation"]["submitted"], 12)
            self.assertEqual(accepted["evidence_validation"]["verified"], 10)
            self.assertEqual(accepted["evidence_validation"]["discarded"], 2)
            self.assertEqual(accepted["evidence"][1]["observation"], "!.env.example")
            self.assertEqual(accepted["evidence_validation"]["contract"], "python_extracted_line_references")
            self.assertEqual(accepted["model_interpretation"]["purpose"], "gitignore patterns")
            self.assertEqual(record["evidence"], proofs)  # Raw model result is not rewritten.

    def test_document_accepts_two_verified_quotes_with_one_bad_quote(self):
        temp, root, audit = fixture()
        with temp:
            content = "# status\n" + r"Task file not found: C:\Users\nasroht\Documents\task.md" + "\n## Review\n"
            (root / "README.md").write_text(content, encoding="utf-8")
            item = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            chunk = mod.make_chunks(content)[0]
            record = {"path": "README.md", "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "status memo", "confidence": "MEDIUM",
                      "evidence": [
                          {"line": 1, "observation": "# status"},
                          {"line": 2, "observation": r"Task file not found: C:\\Users\\nasroht\\Documents\\task.md"},
                          {"line": 3, "observation": "## Fabricated Review"},
                      ], **{key: [] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)[0]
            self.assertEqual(len(accepted["evidence"]), 2)
            self.assertEqual(accepted["evidence_validation"]["discarded"], 1)
            self.assertEqual(accepted["evidence_validation"]["policy"], "documentation")
            self.assertEqual(accepted["evidence"][1]["observation"], content.splitlines()[1])

    def test_code_evidence_still_requires_eighty_percent(self):
        temp, root, audit = fixture()
        with temp:
            file = root / "scripts" / "helper.py"
            file.write_text("# comment\nimport sys\nprint('ok')\n", encoding="utf-8")
            item = {"path": "scripts/helper.py", "sha256": mod.file_hash(file)}
            chunk = mod.make_chunks(mod.get_source(file))[0]
            record = {"path": item["path"], "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "helper", "confidence": "MEDIUM",
                      "evidence": [{"line": 1, "observation": "# comment"},
                                   {"line": 2, "observation": "import sys"},
                                   {"line": 3, "observation": "invented"}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            with self.assertRaisesRegex(ValueError, "80% coverage"):
                mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)

    def test_recover_raw_replays_valid_saved_response_without_model(self):
        temp, root, audit = fixture()
        with temp:
            content = "".join(f"# line {n}\n" for n in range(1, 11)) + "\n\n"
            (root / "README.md").write_text(content, encoding="utf-8")
            before_manifest = (audit / "CLEANUP_MANIFEST.json").read_bytes()
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            item["status"] = item["chunks"][0]["status"] = "FAILED"
            item["chunks"][0]["attempts"] = 3
            response = {"files": [{"path": "README.md", "sha256": item["sha256"],
                                    "chunk_index": 1, "purpose": "source", "confidence": "MEDIUM",
                                    "evidence": ([{"line": n, "observation": f"# line {n}"} for n in range(1, 11)]
                                                 + [{"line": 11, "observation": ""}, {"line": 12, "observation": ""}]),
                                    **{key: [] for key in mod.LIST_FIELDS}}]}
            relative = "raw/source-recovery-fixture.json"
            mod.atomic_text(audit / relative, "AUDIT_JSON_BEGIN\n" + json.dumps(response) + "\nAUDIT_JSON_END\n")
            state["last_source_output"] = relative
            mod.atomic_json(audit / "AUDIT_PROGRESS_V2.json", state)
            self.assertEqual(mod.run(["--project-root", str(root), "--scope", "manifest", "--recover-last"]), 0)
            updated = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            file = next(f for f in updated["files"] if f["path"] == "README.md")
            self.assertEqual(file["status"], "VERIFIED")
            evidence = mod.load_json(audit / file["chunks"][0]["finding"])["evidence_validation"]
            self.assertEqual(evidence["discarded"], 2)
            self.assertEqual(before_manifest, (audit / "CLEANUP_MANIFEST.json").read_bytes())

    def test_recover_named_raw_ignores_unrelated_latest_output(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# Updated README\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            item["status"] = item["chunks"][0]["status"] = "FAILED"
            record = {"files": [{"path": item["path"], "sha256": item["sha256"],
                                 "chunk_index": 1, "purpose": "updated memo", "confidence": "MEDIUM",
                                 "evidence": [{"line": 1, "observation": "# Updated README"}],
                                 **{key: [] for key in mod.LIST_FIELDS}}]}
            mod.atomic_json(audit / "raw" / "source-target.json", record)
            mod.atomic_text(audit / "raw" / "source-unrelated.json", "not-json")
            state["last_source_output"] = "raw/source-unrelated.json"
            mod.atomic_json(audit / "AUDIT_PROGRESS_V2.json", state)
            self.assertEqual(mod.run(["--project-root", str(root), "--scope", "manifest",
                                      "--recover-raw", "source-target.json"]), 0)
            updated = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual(next(f for f in updated["files"] if f["path"] == "README.md")["status"], "VERIFIED")
            with self.assertRaisesRegex(ValueError, "basename only"):
                mod.recover_last_model_output(updated, root, audit, "../source-target.json")

    def test_recover_last_skips_dangling_v7_attempt_pointer(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# Recover me\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            item["status"] = item["chunks"][0]["status"] = "FAILED"
            record = {"files": [{"path": item["path"], "sha256": item["sha256"], "chunk_index": 1,
                                 "purpose": "recovery", "confidence": "LOW",
                                 "evidence": [{"line": 1, "observation": "# Recover me"}],
                                 **{key: [] for key in mod.LIST_FIELDS}}]}
            mod.atomic_json(audit / "raw" / "source-recoverable.json", record)
            state["last_source_output"] = "raw/source-interrupted-missing.json"
            mod.atomic_json(audit / "AUDIT_PROGRESS_V2.json", state)
            self.assertEqual(mod.run(["--project-root", str(root), "--scope", "manifest", "--recover-last"]), 0)
            updated = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual(next(f for f in updated["files"] if f["path"] == "README.md")["status"], "VERIFIED")

    def test_evidence_rejection_fed_back_to_next_fresh_attempt(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# Alpha\n## Bravo\n### Charlie\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            batch = [(item, item["chunks"][0])]
            prompts = []

            def flawed_then_fixed(prompt, output, model, provider, project, timeout):
                prompts.append(prompt)
                proofs = ([{"line": 1, "observation": "# Alpha"},
                           {"line": 2, "observation": "## Bravo"},
                           {"line": 3, "observation": "invented"},
                           {"line": 2, "observation": "not source"},
                           {"line": 1, "observation": "also invented"}]
                          if len(prompts) == 1 else
                          [{"line": 1, "observation": "# Alpha"},
                           {"line": 2, "observation": "## Bravo"}])
                record = {"files": [{"path": item["path"], "sha256": item["sha256"],
                                     "chunk_index": 1, "purpose": "review", "confidence": "MEDIUM",
                                     "evidence": proofs, **{key: [] for key in mod.LIST_FIELDS}}]}
                mod.atomic_json(output, record)
                return 0, "", ""

            self.assertFalse(mod.model_batch(state, batch, root, audit, "local", "lmstudio", 60, flawed_then_fixed))
            self.assertIn("Insufficient source-backed evidence (2/5)", item["chunks"][0]["last_error"])
            # A new CLI process must learn from the prior failed response.
            state = mod.read_state(root, audit, manifest)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            batch = [(item, item["chunks"][0])]
            self.assertTrue(mod.model_batch(state, batch, root, audit, "local", "lmstudio", 60, flawed_then_fixed))
            self.assertEqual(item["status"], "VERIFIED")
            self.assertIn("EVIDENCE_RULE=Exactly 2", prompts[0])
            self.assertIn("PREVIOUS_REJECTION", prompts[1])
            self.assertIn("Insufficient source-backed evidence (2/5)", prompts[1])
            self.assertNotIn("PREVIOUS_REJECTION", prompts[0])

    def test_interrupted_model_preserves_last_completed_response_pointer(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# changed\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            prior = "raw/source-prior.json"
            mod.atomic_json(audit / prior, {"files": []})
            state["last_source_output"] = prior
            item = next(f for f in state["files"] if f["path"] == "README.md")

            def interrupted(*unused):
                raise KeyboardInterrupt("operator stopped the model")

            with self.assertRaises(KeyboardInterrupt):
                mod.model_batch(state, [(item, item["chunks"][0])], root, audit,
                                "local", "lmstudio", 60, interrupted)
            persisted = mod.read_state(root, audit, manifest)
            self.assertEqual(persisted["last_source_output"], prior)
            self.assertIn("inflight_source_output", persisted)
            self.assertFalse((audit / persisted["inflight_source_output"]).is_file())

    def test_recovery_rejects_stale_source_hash(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# updated before model\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(f for f in state["files"] if f["path"] == "README.md")
            item["status"] = item["chunks"][0]["status"] = "FAILED"
            raw = {"files": [{"path": "README.md", "sha256": item["sha256"], "chunk_index": 1,
                              "purpose": "source", "confidence": "LOW", "evidence": [{"line": 1, "observation": "# updated before model"}],
                              **{key: [] for key in mod.LIST_FIELDS}}]}
            relative = "raw/source-stale-fixture.json"
            mod.atomic_json(audit / relative, raw)
            state["last_source_output"] = relative
            mod.atomic_json(audit / "AUDIT_PROGRESS_V2.json", state)
            (root / "README.md").write_text("# now different\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "different file/hash"):
                mod.run(["--project-root", str(root), "--scope", "manifest", "--recover-last"])

    def test_exclusive_lock_blocks_second_process(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "audit.lock"
            with mod.single_controller(path):
                with self.assertRaisesRegex(RuntimeError, "controller is active"):
                    with mod.single_controller(path):
                        pass

    def test_lock_initialization_does_not_read_append_handle(self):
        # Windows can deny read() on an append+binary descriptor opened here.
        # Use seek/tell to initialize the lock file before msvcrt.locking.
        source = ENGINE.read_text(encoding="utf-8")
        lock_body = source.split("def single_controller(path):", 1)[1].split("\ndef relative_path", 1)[0]
        self.assertNotIn("handle.read(", lock_body)
        self.assertIn("handle.tell()", lock_body)

    def test_crash_does_not_mark_work_complete(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# update\n", encoding="utf-8")
            def interrupt(*unused):
                raise KeyboardInterrupt("simulated crash")
            with self.assertRaises(KeyboardInterrupt):
                mod.run(arguments(root), runner=interrupt)
            entry = next(f for f in mod.load_json(audit / "AUDIT_PROGRESS_V2.json")["files"] if f["path"] == "README.md")
            self.assertEqual(entry["status"], "PENDING")
            self.assertEqual(entry["chunks"][0]["attempts"], 1)
            self.assertEqual(mod.run(arguments(root, "--once"), runner=FakeCodex()), 0)

    def test_concurrent_source_change_invalidates_result(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("# before\n", encoding="utf-8")
            def mutate(project):
                (project / "README.md").write_text("# after\n", encoding="utf-8")
            mod.run(arguments(root, "--once"), runner=FakeCodex(mutate=mutate))
            item = next(f for f in mod.load_json(audit / "AUDIT_PROGRESS_V2.json")["files"] if f["path"] == "README.md")
            self.assertEqual(item["status"], "PENDING")

    def test_global_synthesis_then_hash_invalidation(self):
        temp, root, audit = fixture()
        with temp:
            fake = FakeCodex()
            self.assertEqual(mod.run(arguments(root), runner=fake), 0)
            self.assertEqual(fake.calls, 2)  # bounded group + global reducer
            self.assertTrue((audit / "findings" / "SYNTHESIS.md").is_file())
            (root / "scripts" / "helper.py").write_text("# New helper\n", encoding="utf-8")
            mod.run(arguments(root, "--once"), runner=FakeCodex())
            state = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual(state["synthesis"]["groups"], [])
            self.assertIsNone(state["synthesis"]["final"])

    def test_synthesis_rollup_is_resumable_without_repeating_groups(self):
        temp, root, audit = fixture()
        with temp:
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            findings = mod.load_json(audit / "findings" / "batch-00001.json")
            for n in range(26):
                path = f"templates/fixture-{n:02d}.py"
                file = root / path
                file.parent.mkdir(exist_ok=True)
                file.write_text(f"# source {n}\n", encoding="utf-8")
                manifest["files"].append({"path": path, "sha256": mod.file_hash(file),
                                          "status": "COMPLETED", "finding": "findings/batch-00001.json"})
                findings["files"].append({"path": path, "purpose": "fixture", "confidence": "LOW",
                                          "evidence": [{"line": 1, "observation": "#"}],
                                          **{key: [] for key in mod.LIST_FIELDS}})
            mod.atomic_json(audit / "CLEANUP_MANIFEST.json", manifest)
            mod.atomic_json(audit / "findings" / "batch-00001.json", findings)
            first = FakeCodex()
            self.assertEqual(mod.run(arguments(root, "--max-work-items", "7"), runner=first), 0)
            progress = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual(len(progress["synthesis"]["groups"]), 6)
            self.assertEqual(len(progress["synthesis"]["rollups"]), 1)
            second = FakeCodex()
            self.assertEqual(mod.run(arguments(root), runner=second), 0)
            self.assertEqual(second.calls, 2)  # remaining rollup and final
            self.assertEqual(mod.load_json(audit / "AUDIT_PROGRESS_V2.json")["phase"], "COMPLETE")

    def test_local_provider_and_sandbox_are_enforced(self):
        with self.assertRaisesRegex(ValueError, "Explicit"):
            mod.codex_args(Path("out"), "model", "local")
        with self.assertRaisesRegex(ValueError, "litellm"):
            mod.codex_args(Path("out"), "litellm/vibe-fast", "lmstudio")
        cmd = mod.codex_args(Path("out"), "actual-id", "lmstudio")
        self.assertIn("--oss", cmd)
        self.assertIn("--ignore-user-config", cmd)
        self.assertEqual(cmd[cmd.index("--sandbox")+1], "read-only")
        self.assertNotIn("--ask-for-approval", cmd)  # Unsupported by `codex exec` 0.166.0
        self.assertNotIn("--dangerously-bypass-approvals-and-sandbox", cmd)
        self.assertIn("--local-provider", cmd)
        self.assertEqual(cmd[cmd.index("--local-provider")+1], "lmstudio")

    def test_opencode_arguments_enforce_restricted_agent_and_aliases(self):
        cmd = mod.opencode_args("Audit provided source", "litellm/vibe-fast")
        self.assertEqual(cmd[:6], ["opencode", "run", "--agent", mod.OPENCODE_AGENT,
                                   "--model", "litellm/vibe-fast"])
        self.assertNotIn("--auto", cmd)
        self.assertNotIn("--continue", cmd)
        with self.assertRaisesRegex(ValueError, "approved LiteLLM"):
            mod.opencode_args("prompt", "litellm/cloud-gemini-argon")

    def test_opencode_fails_closed_without_packaged_no_tools_policy(self):
        temp, root, audit = fixture()
        with temp:
            with self.assertRaisesRegex(RuntimeError, "agent missing"):
                mod.require_restricted_opencode_agent(root)
            path = root / ".opencode" / "agents" / f"{mod.OPENCODE_AGENT}.md"
            path.parent.mkdir(parents=True)
            path.write_text(mod.OPENCODE_AGENT_TEXT, encoding="utf-8")
            mod.require_restricted_opencode_agent(root)
            path.write_text(mod.OPENCODE_AGENT_TEXT.replace("effect: deny", "effect: allow"), encoding="utf-8")
            with self.assertRaisesRegex(RuntimeError, "policy changed"):
                mod.require_restricted_opencode_agent(root)

    def test_opencode_backend_requires_owner_approval_and_resumes_failed_batch(self):
        temp, root, audit = fixture()
        with temp:
            path = root / ".opencode" / "agents" / f"{mod.OPENCODE_AGENT}.md"
            path.parent.mkdir(parents=True)
            shutil.copyfile(ENGINE.parents[1] / ".opencode" / "agents" / path.name, path)
            self.assertEqual(path.read_text(encoding="utf-8"), mod.OPENCODE_AGENT_TEXT)
            (root / "README.md").write_text("# newly edited\n", encoding="utf-8")
            args = ["--project-root", str(root), "--scope", "manifest", "--backend", "opencode",
                    "--model", "litellm/vibe-fast", "--once"]
            with self.assertRaisesRegex(ValueError, "--allow-configured-fallback"):
                mod.run(args, runner=FakeCodex())
            fake = FakeCodex()
            self.assertEqual(mod.run([*args, "--allow-configured-fallback"], runner=fake), 0)
            self.assertEqual(fake.calls, 1)
            self.assertIn("AUDIT_JSON_BEGIN", fake.prompts[0])
            state = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            self.assertEqual(next(f for f in state["files"] if f["path"] == "README.md")["status"], "VERIFIED")

    def test_opencode_runner_saves_stdout_for_existing_response_validator(self):
        temp, root, audit = fixture()
        with temp:
            path = root / ".opencode" / "agents" / f"{mod.OPENCODE_AGENT}.md"
            path.parent.mkdir(parents=True)
            path.write_text(mod.OPENCODE_AGENT_TEXT, encoding="utf-8")
            output = audit / "raw" / "reply.json"
            wrapped = '> cleanup-batch-classifier · vibe-fast\nAUDIT_JSON_BEGIN\n{"files": []}\nAUDIT_JSON_END\n'
            response = subprocess.CompletedProcess([], 0, stdout=wrapped, stderr="")
            with mock.patch.object(mod.subprocess, "run", return_value=response) as called:
                code, stdout, stderr = mod.opencode_process_runner("prompt", output, "litellm/vibe-fast", None, root, 60)
            self.assertEqual(code, 0)
            self.assertEqual(mod.parse_output(output.read_text(encoding="utf-8")), {"files": []})
            self.assertEqual(called.call_args.args[0][:2], ["opencode", "run"])

    def test_inventory_adds_untracked_legacy_queue(self):
        temp, root, audit = fixture()
        with temp:
            path = root / "LLM_Tasks" / "LLM-011.md"
            path.parent.mkdir()
            path.write_text("# TASK\n", encoding="utf-8")
            found = mod.scan_paths(root, mod.load_json(audit / "CLEANUP_MANIFEST.json"), "all")
            self.assertIn("LLM_Tasks/LLM-011.md", found)
            self.assertNotIn("cleanup-audit-local/CLEANUP_LOG.md", found)

    def test_high_volume_evaluation_trees_inventory_without_model_reviews(self):
        temp, root, audit = fixture()
        with temp:
            for folder in ("architecture-confidence", "final-evaluation"):
                directory = root / "overnight" / folder
                directory.mkdir(parents=True)
                for index in range(12):
                    (directory / f"result-{index:02d}.json").write_text('{"result": "historical"}\n', encoding="utf-8")
            script = root / "overnight" / "run_models.py"
            script.write_text("# source script still audited\n", encoding="utf-8")
            fake = FakeCodex()
            self.assertEqual(mod.run(arguments(root, "--scope", "all", "--once"), runner=fake), 0)
            state = mod.load_json(audit / "AUDIT_PROGRESS_V2.json")
            evidence = [item for item in state["files"] if mod.inventory_only(item["path"])]
            self.assertEqual(len(evidence), 24)
            self.assertTrue(all(item["status"] == "EXCLUDED_EVIDENCE" and len(item["sha256"]) == 64
                                and not item["chunks"] for item in evidence))
            self.assertEqual(fake.calls, 1)
            self.assertIn("overnight/run_models.py", fake.prompts[0])
            self.assertNotIn("result-00.json", fake.prompts[0])

    def test_evaluation_prefix_has_strict_directory_boundary(self):
        self.assertTrue(mod.inventory_only("overnight/final-evaluation/results/0001.json"))
        self.assertFalse(mod.inventory_only("overnight/final-evaluation.py"))
        self.assertFalse(mod.inventory_only("overnight/results/result.json"))

    def test_directory_in_manifest_not_misreported_as_missing(self):
        temp, root, audit = fixture()
        with temp:
            directory = root / "overnight" / "client-deep-windows"
            directory.mkdir(parents=True)
            (directory / "worker.py").write_text("# nested repository content\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            manifest["files"].append({"path": "overnight/client-deep-windows", "status": "PENDING"})
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 262144)
            item = next(item for item in state["files"] if item["path"] == "overnight/client-deep-windows")
            self.assertEqual(item["status"], "EXCLUDED_DIRECTORY")
            self.assertEqual(item["chunks"], [])

    def test_excluded_inventory_summary_bounded_even_for_thousands_of_paths(self):
        state = {"files": [{"path": f"overnight/final-evaluation/result-{i:05d}.json",
                            "status": "EXCLUDED_EVIDENCE"} for i in range(2000)]}
        summary = mod.excluded_inventory_summary(state)
        self.assertEqual(summary["overnight/final-evaluation"]["count"], 2000)
        self.assertLess(len(json.dumps(summary)), 550)

    def test_empty_dependencies_are_valid_in_grouped_finding(self):
        temp, root, audit = fixture()
        with temp:
            self.assertTrue(mod.valid_finding(audit, "findings/batch-00001.json", "README.md"))
            self.assertTrue(mod.valid_finding(audit, "findings/batch-00001.json", "scripts/helper.py"))

    def test_oversized_file_is_deferred(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("X" * 6000, encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "manifest", 4096)
            self.assertEqual(next(f for f in state["files"] if f["path"] == "README.md")["status"], "NEEDS_DEEP_REVIEW")
            mod.refresh(state, root, audit, manifest, "manifest", 8192)
            self.assertEqual(next(f for f in state["files"] if f["path"] == "README.md")["status"], "PENDING")

    def test_disappearing_untracked_file_is_not_silently_kept(self):
        temp, root, audit = fixture()
        with temp:
            extra = root / "LLM_Results" / "LLM-011.md"
            extra.parent.mkdir()
            extra.write_text("# Result\n", encoding="utf-8")
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            state = mod.initial_state(root, manifest)
            mod.refresh(state, root, audit, manifest, "all", 262144)
            self.assertEqual(next(f for f in state["files"] if f["path"] == "LLM_Results/LLM-011.md")["status"], "PENDING")
            extra.unlink()
            mod.refresh(state, root, audit, manifest, "all", 262144)
            self.assertEqual(next(f for f in state["files"] if f["path"] == "LLM_Results/LLM-011.md")["status"], "MISSING")

    def test_empty_file_chunk_has_explicit_sentinel(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("", encoding="utf-8")
            chunk = mod.make_chunks("")[0]
            item = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            record = {"path": "README.md", "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "empty", "confidence": "LOW", "evidence": [{"line": 1, "observation": "[EMPTY FILE]"}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)
            self.assertEqual(accepted[0]["evidence"], [{"line": 1, "part": 1, "observation": "[EMPTY FILE]"}])
            self.assertEqual(accepted[0]["evidence_validation"]["discarded"], 0)

    def test_unsubstantiated_verified_deletion_is_rejected(self):
        result = {"batch": "FINAL", "architecture_map": [], "consolidation_candidates": [],
                  "api_compatibility_risks": [], "roadmap_steps": [], "deep_review": [],
                  "deletion_candidates": [{"path": "important.py", "confidence": "VERIFIED", "evidence": [],
                                           "blockers": [], "verification": "none"}]}
        self.assertFalse(mod.synthesis_valid(result, "FINAL"))

    def test_protected_inventory_cannot_be_nominated_for_deletion(self):
        result = {"batch": "FINAL", "architecture_map": [], "consolidation_candidates": [],
                  "api_compatibility_risks": [], "roadmap_steps": [], "deep_review": [],
                  "deletion_candidates": [{"path": "overnight/final-evaluation/result-0001.json",
                                           "confidence": "CANDIDATE", "evidence": ["historical-looking"],
                                           "blockers": [], "verification": "manual review"}]}
        self.assertFalse(mod.synthesis_valid(result, "FINAL"))
        result["deletion_candidates"][0]["path"] = "overnight/client-deep-windows"
        self.assertFalse(mod.synthesis_valid(result, "FINAL", ["overnight/client-deep-windows"]))

    def test_narrow_windows_escape_repair_and_markers(self):
        sample = 'AUDIT_JSON_BEGIN\n{"path":"C:\\AI-Models\\local"}\nAUDIT_JSON_END'
        self.assertEqual(mod.parse_output(sample)["path"], r"C:\AI-Models\local")
        with self.assertRaises(ValueError):
            mod.parse_output("not JSON at all")

    def test_launcher_falls_back_to_py_without_dash_three(self):
        wrapper = (ENGINE.parent / "Resume-CleanupAudit.ps1").read_text(encoding="utf-8")
        self.assertIn("Resume-CleanupAudit.py", wrapper)
        self.assertNotIn("'-3'", wrapper)

    def test_whitespace_only_file_treated_as_empty_sentinel(self):
        temp, root, audit = fixture()
        with temp:
            (root / "README.md").write_text("\n\n   \n", encoding="utf-8")
            chunk = mod.make_chunks("\n\n   \n")[0]
            item = {"path": "README.md", "sha256": mod.file_hash(root / "README.md")}
            units = mod.file_units(root, item)
            self.assertEqual(units, [(1, 1, "[EMPTY FILE]")])
            record = {"path": "README.md", "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "whitespace only", "confidence": "LOW",
                      "evidence": [{"line": 1, "part": 1}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)
            self.assertEqual(accepted[0]["evidence"], [{"line": 1, "part": 1, "observation": "[EMPTY FILE]"}])
            self.assertEqual(accepted[0]["evidence_validation"]["discarded"], 0)

    def test_line_and_part_with_explanatory_observation_succeeds(self):
        temp, root, audit = fixture()
        with temp:
            content = "def calculate():\n    return 42\n"
            file = root / "scripts" / "helper.py"
            file.write_text(content, encoding="utf-8")
            item = {"path": "scripts/helper.py", "sha256": mod.file_hash(file)}
            chunk = mod.make_chunks(content)[0]
            record = {"path": "scripts/helper.py", "sha256": item["sha256"], "chunk_index": 1,
                      "purpose": "helper", "confidence": "HIGH",
                      "evidence": [{"line": 1, "part": 1, "observation": "Main entry point calculation function"}],
                      **{key: [] for key in mod.LIST_FIELDS}}
            accepted = mod.verify_chunk_output({"files": [record]}, [(item, chunk)], root)[0]
            self.assertEqual(accepted["evidence"][0]["line"], 1)
            self.assertEqual(accepted["evidence"][0]["part"], 1)
            self.assertEqual(accepted["evidence"][0]["observation"], "def calculate():")

    def test_batch_size_recovers_after_consecutive_successes(self):
        temp, root, audit = fixture()
        with temp:
            manifest = mod.load_json(audit / "CLEANUP_MANIFEST.json")
            for i in range(1, 5):
                f = root / f"file_{i}.py"
                f.write_text(f"# file {i}\nx = {i}\n", encoding="utf-8")
                manifest["files"].append({"path": f"file_{i}.py", "sha256": "0"*64, "status": "PENDING"})
            mod.atomic_json(audit / "CLEANUP_MANIFEST.json", manifest)

            attempt = 0
            batch_sizes_seen = []
            def track_runner(prompt, output, model, provider, project, timeout):
                nonlocal attempt
                attempt += 1
                assigned = json.loads(re.search(r"ASSIGNMENTS=(\[.*?\])\nSOURCE:", prompt).group(1))
                batch_sizes_seen.append(len(assigned))
                if attempt == 1:
                    output.write_text("bad {", encoding="utf-8")
                    return 0, "", ""
                files = []
                for path, index in assigned:
                    header = re.search(rf"PATH={re.escape(path)} SHA256=([a-f0-9]+) CHUNK={index}\n", prompt)
                    files.append({"path": path, "sha256": header.group(1), "chunk_index": index,
                                  "purpose": "test", "confidence": "LOW",
                                  "evidence": [{"line": 1, "part": 1}],
                                  **{key: [] for key in mod.LIST_FIELDS}})
                output.write_text(json.dumps({"files": files}), encoding="utf-8")
                return 0, "", ""

            mod.run(arguments(root, "--batch-size", "2", "--max-work-items", "4"), runner=track_runner)
            self.assertEqual(batch_sizes_seen, [2, 1, 1, 2])


if __name__ == "__main__":
    unittest.main()
