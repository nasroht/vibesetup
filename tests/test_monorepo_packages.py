import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from vibesetup.inference import MODEL_ALIASES, resolve_target
from vibesetup.media import get_image_admission_script
from vibesetup.node_agent import load_inventory
from vibesetup.operations import get_repository_checker_script
from vibesetup.paseo import (
    CANONICAL_PASEO_PROFILES,
    get_expected_daemon_listen,
    sync_paseo_config,
    verify_paseo_bind,
)
from vibesetup.work_executor import WorktreeSandbox


class TestMonorepoPackages(unittest.TestCase):
    def test_inference_aliases_cover_all_shorthands(self):
        self.assertEqual(resolve_target("local"), "vibe-local")
        self.assertEqual(resolve_target("vibe-local"), "vibe-local")
        self.assertEqual(resolve_target("fast"), "vibe-fast")
        self.assertEqual(resolve_target("14b"), "vibe-fast")
        self.assertEqual(resolve_target("miniwin"), "vibe-fast")
        self.assertEqual(resolve_target("gpt-4o"), "vibe-fast")
        self.assertEqual(resolve_target("research"), "vibe-research")
        self.assertEqual(resolve_target("gemma4"), "vibe-research")

    def test_node_agent_loads_profiles(self):
        nodes = load_inventory()
        self.assertIn("miniwin", nodes)
        self.assertIn("mac-llm", nodes)

    def test_paseo_config_sync_preserves_password_and_blocks_wildcard_bind(self):
        self.assertEqual(get_expected_daemon_listen("miniwin", 6767), "100.96.121.73:6767")
        self.assertEqual(get_expected_daemon_listen("mac-llm", 6767), "100.105.134.125:6767")
        self.assertTrue(verify_paseo_bind(["100.96.121.73", "127.0.0.1"], "100.96.121.73"))
        self.assertFalse(verify_paseo_bind(["0.0.0.0"], "100.96.121.73"))
        self.assertFalse(verify_paseo_bind(["::"], "100.96.121.73"))

        with tempfile.TemporaryDirectory() as tmp:
            cfg_file = Path(tmp) / "config.json"
            cfg_file.write_text(
                json.dumps({"daemon": {"auth": {"password": "$2b$10$existinghash"}}}),
                encoding="utf-8",
            )
            updated = sync_paseo_config(cfg_file, listen_address="100.96.121.73:6767")
            self.assertEqual(updated["daemon"]["listen"], "100.96.121.73:6767")
            self.assertEqual(updated["daemon"]["auth"]["password"], "$2b$10$existinghash")
            self.assertEqual(updated["daemon"]["relay"], {"enabled": False})

    def test_work_executor_spec_containment(self):
        sb = WorktreeSandbox(REPO_ROOT)
        spec = sb.build_spec("PAS-006-Fixture")
        self.assertEqual(spec.branch_name, "pilot/pas-006-fixture")
        self.assertTrue(str(spec.worktree_path).startswith(str(REPO_ROOT)))

    def test_media_and_operations_bridges(self):
        self.assertTrue(get_image_admission_script().is_file())
        self.assertTrue(get_repository_checker_script().is_file())

    def test_paseo_and_opencode_agent_profiles_parity(self):
        models = [p["model"] for p in CANONICAL_PASEO_PROFILES]
        self.assertEqual(
            models,
            [
                "litellm/vibe-fast",
                "litellm/vibe-local",
                "litellm/vibe-fast",
            ],
        )
        self.assertEqual([p["model"] for p in CANONICAL_PASEO_PROFILES if p["default"]], ["litellm/vibe-fast"])
        research = next(p for p in CANONICAL_PASEO_PROFILES if p["id"] == "research")
        self.assertEqual(research["modeId"], "research")
        self.assertNotIn("litellm/vibe-research", models)
        agents_dir = REPO_ROOT / ".opencode" / "agents"
        self.assertEqual(sorted(p.name for p in agents_dir.glob("*.md")), ["research.md", "vibe-fast.md"])

        oc_cfg = json.loads((REPO_ROOT / "templates" / "configs" / "opencode.json").read_text(encoding="utf-8"))
        self.assertEqual(oc_cfg["model"], "litellm/vibe-fast")
        self.assertEqual(oc_cfg["small_model"], "litellm/vibe-fast")
        self.assertTrue(oc_cfg["tools"]["execute"])


if __name__ == "__main__":
    unittest.main()
