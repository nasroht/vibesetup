import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from vibesetup.inference import MODEL_ALIASES, resolve_target
from vibesetup.kandev import (
    CANONICAL_KANDEV_PROFILES,
    CardState,
    KandevReviewGate,
    TransitionError,
)
from vibesetup.media import get_image_admission_script
from vibesetup.node_agent import load_inventory
from vibesetup.operations import get_repository_checker_script
from vibesetup.work_executor import WorktreeSandbox


class TestMonorepoPackages(unittest.TestCase):
    def test_inference_aliases_cover_all_shorthands(self):
        self.assertEqual(resolve_target("fast"), "vibe-fast")
        self.assertEqual(resolve_target("14b"), "vibe-fast")
        self.assertEqual(resolve_target("miniwin"), "vibe-fast")
        self.assertEqual(resolve_target("gpt-4o"), "vibe-fast")
        self.assertEqual(resolve_target("deep"), "vibe-deep")
        self.assertEqual(resolve_target("30b"), "vibe-deep")
        self.assertEqual(resolve_target("mac"), "vibe-deep")
        self.assertEqual(resolve_target("research"), "vibe-research")
        self.assertEqual(resolve_target("flash"), "cloud-gemini-flash")
        self.assertEqual(resolve_target("cloud"), "cloud-gemini-flash")
        self.assertEqual(resolve_target("argon"), "cloud-gemini-argon")
        self.assertEqual(resolve_target("gemini-argon"), "cloud-gemini-argon")

    def test_node_agent_loads_profiles(self):
        nodes = load_inventory()
        self.assertIn("miniwin", nodes)
        self.assertIn("mac-llm", nodes)

    def test_kandev_review_gate_blocks_agent_done_bypass(self):
        gate = KandevReviewGate(task_id="VS-005")
        gate.transition(CardState.READY)
        gate.transition(CardState.RUNNING)
        with self.assertRaises(TransitionError):
            gate.transition(CardState.DONE, actor="agent")
        gate.test_passed = True
        gate.transition(CardState.REVIEW, actor="agent")
        with self.assertRaises(TransitionError):
            gate.transition(CardState.DONE, actor="agent")
        final = gate.transition(CardState.DONE, actor="owner", approval_token="OWNER-APPROVED")
        self.assertEqual(final, CardState.DONE)
        self.assertEqual(gate.human_approved_by, "owner")

    def test_work_executor_spec_containment(self):
        sb = WorktreeSandbox(REPO_ROOT)
        spec = sb.build_spec("VS-005-Fixture")
        self.assertEqual(spec.branch_name, "pilot/vs-005-fixture")
        self.assertTrue(str(spec.worktree_path).startswith(str(REPO_ROOT)))

    def test_media_and_operations_bridges(self):
        self.assertTrue(get_image_admission_script().is_file())
        self.assertTrue(get_repository_checker_script().is_file())

    def test_kandev_and_opencode_agent_profiles_parity(self):
        models = [p["model"] for p in CANONICAL_KANDEV_PROFILES]
        self.assertEqual(
            models,
            [
                "litellm/vibe-fast",
                "litellm/vibe-deep",
                "litellm/cloud-gemini-flash",
                "litellm/cloud-gemini-argon",
            ],
        )
        agents_dir = REPO_ROOT / ".opencode" / "agents"
        for expected in ("vibe-fast.md", "vibe-deep.md", "cloud-flash.md", "cloud-argon.md"):
            self.assertTrue((agents_dir / expected).is_file(), f"Missing {expected}")


if __name__ == "__main__":
    unittest.main()
