"""Offline collector tests. Host security queries are always mocked."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import hashlib


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/export_mac_security_evidence.py"
SPEC = importlib.util.spec_from_file_location("mac_security_export", SCRIPT)
collector = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(collector)


class EvidenceTests(unittest.TestCase):
    def test_capture_failure_retains_exit_status(self):
        result = subprocess.CompletedProcess(["fixture"], 1, "", "permission denied")
        with patch.object(collector.subprocess, "run", return_value=result) as run:
            record = collector.capture(["fixture"])
        self.assertEqual(record["status"], "failed")
        self.assertEqual(record["exit_code"], 1)
        self.assertEqual(record["stderr"], "permission denied")
        self.assertEqual(run.call_args.kwargs["timeout"], 30)
        self.assertNotIn("shell", run.call_args.kwargs)

    def test_timeout_does_not_leak_partial_output(self):
        with patch.object(collector.subprocess, "run", side_effect=subprocess.TimeoutExpired(
                "fixture", 30, output="PRIVATE_PARTIAL")):
            record = collector.capture(["fixture"])
        self.assertEqual(record["status"], "failed")
        self.assertNotIn("PRIVATE_PARTIAL", json.dumps(record))

    def test_partial_collection_is_incomplete_and_hashed(self):
        with tempfile.TemporaryDirectory() as parent:
            output = Path(parent) / "capture"
            old_umask = os.umask(0o077)
            try:
                with patch.object(collector, "COMMANDS", {"ok": ["one"], "denied": ["two"]}), patch.object(
                    collector, "capture", side_effect=[
                        {"status": "collected", "stdout": "fixture"},
                        {"status": "failed", "exit_code": 1},
                    ]):
                    self.assertEqual(collector.collect(output), 2)
            finally:
                os.umask(old_umask)
            manifest = json.loads((output / "manifest.json").read_text())
            self.assertEqual(manifest["failed_sections"], ["denied"])
            self.assertEqual(manifest["review_state"], "PRIVATE_UNREVIEWED")
            for entry in manifest["files"]:
                self.assertEqual(entry["sha256"], hashlib.sha256((output / entry["name"]).read_bytes()).hexdigest())
            # Never overwrite a prior capture, even if commands are mocked.
            with patch.object(collector, "capture") as capture:
                with self.assertRaises(FileExistsError):
                    collector.collect(output)
                capture.assert_not_called()

    def test_command_set_contains_only_reviewed_reads(self):
        pf_commands = [command for command in collector.COMMANDS.values() if command[0] == "/sbin/pfctl"]
        self.assertTrue(pf_commands)
        for command in pf_commands:
            self.assertIn("-s", command)
            self.assertFalse(set(command) & {"-e", "-d", "-f", "-F", "-k", "-K", "-z", "-T"})
        self.assertIn(["/sbin/pfctl", "-a", "*", "-v", "-s", "rules"], pf_commands)


if __name__ == "__main__":
    unittest.main()
