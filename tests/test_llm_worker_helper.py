"""Unit tests for scripts/llm_worker_helper.py.

Tests atomic claiming, duplicate prevention, release, find_pending_tasks,
write_result, check_interrupted_claims, and interruption recovery detection.

Run with:
    python -m unittest tests/test_llm_worker_helper.py -v
"""

import json
import os
import sys
import unittest
import tempfile
from pathlib import Path
from unittest.mock import patch

# Insert repo root so we can import the helper
REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "scripts"))

import llm_worker_helper as helper


class _TempRepoMixin:
    """Redirect helper module paths to a temporary directory."""

    def setUp(self):
        self._tmpdir = tempfile.TemporaryDirectory()
        self._root = Path(self._tmpdir.name)
        self._tasks = self._root / "LLM_Tasks"
        self._claims = self._tasks / "claims"
        self._results = self._root / "LLM_Results"
        self._tasks.mkdir(parents=True)
        self._claims.mkdir(parents=True)
        self._results.mkdir(parents=True)

        # Redirect module-level paths
        self._orig = {
            "TASKS_DIR": helper.TASKS_DIR,
            "CLAIMS_DIR": helper.CLAIMS_DIR,
            "RESULTS_DIR": helper.RESULTS_DIR,
        }
        helper.TASKS_DIR = self._tasks
        helper.CLAIMS_DIR = self._claims
        helper.RESULTS_DIR = self._results

    def tearDown(self):
        helper.TASKS_DIR = self._orig["TASKS_DIR"]
        helper.CLAIMS_DIR = self._orig["CLAIMS_DIR"]
        helper.RESULTS_DIR = self._orig["RESULTS_DIR"]
        self._tmpdir.cleanup()

    def _make_task(self, task_id: str, model: str = "vibe-fast") -> Path:
        p = self._tasks / f"{task_id}.md"
        p.write_text(
            f"# {task_id}\n\n- **Recommended model:** {model}\n", encoding="utf-8"
        )
        return p

    def _make_result(self, task_id: str, status: str = "PENDING") -> Path:
        p = self._results / f"{task_id}.md"
        p.write_text(f"- **Status:** {status}\n", encoding="utf-8")
        return p


class TestClaimTask(_TempRepoMixin, unittest.TestCase):

    def test_claim_creates_file(self):
        self._make_task("LLM-001")
        record = helper.claim_task("LLM-001", worker_id="test-worker")
        claim_file = self._claims / "LLM-001.claim.json"
        self.assertTrue(claim_file.exists())
        data = json.loads(claim_file.read_text())
        self.assertEqual(data["task_id"], "LLM-001")
        self.assertEqual(data["worker_id"], "test-worker")
        self.assertEqual(data["pid"], os.getpid())

    def test_claim_returns_record(self):
        self._make_task("LLM-002")
        record = helper.claim_task("LLM-002")
        self.assertIn("task_id", record)
        self.assertIn("started_at", record)

    def test_duplicate_claim_raises(self):
        self._make_task("LLM-003")
        helper.claim_task("LLM-003", worker_id="first")
        with self.assertRaises(RuntimeError) as ctx:
            helper.claim_task("LLM-003", worker_id="second")
        self.assertIn("first", str(ctx.exception))

    def test_claim_missing_task_raises(self):
        with self.assertRaises(FileNotFoundError):
            helper.claim_task("LLM-999")

    def test_release_removes_claim(self):
        self._make_task("LLM-004")
        helper.claim_task("LLM-004")
        removed = helper.release_claim("LLM-004")
        self.assertTrue(removed)
        self.assertFalse((self._claims / "LLM-004.claim.json").exists())

    def test_release_nonexistent_returns_false(self):
        removed = helper.release_claim("LLM-999")
        self.assertFalse(removed)

    def test_reclaim_after_release(self):
        self._make_task("LLM-005")
        helper.claim_task("LLM-005", worker_id="first")
        helper.release_claim("LLM-005")
        record = helper.claim_task("LLM-005", worker_id="second")
        self.assertEqual(record["worker_id"], "second")


class TestFindPendingTasks(_TempRepoMixin, unittest.TestCase):

    def test_returns_pending_unclaimed(self):
        self._make_task("LLM-010")
        self._make_result("LLM-010", "PENDING")
        tasks = helper.find_pending_tasks()
        self.assertIn("LLM-010", tasks)

    def test_excludes_claimed(self):
        self._make_task("LLM-011")
        self._make_result("LLM-011", "PENDING")
        helper.claim_task("LLM-011")
        tasks = helper.find_pending_tasks()
        self.assertNotIn("LLM-011", tasks)

    def test_excludes_completed(self):
        self._make_task("LLM-012")
        self._make_result("LLM-012", "COMPLETED_UNVERIFIED")
        tasks = helper.find_pending_tasks()
        self.assertNotIn("LLM-012", tasks)

    def test_excludes_failed(self):
        self._make_task("LLM-013")
        self._make_result("LLM-013", "FAILED")
        tasks = helper.find_pending_tasks()
        self.assertNotIn("LLM-013", tasks)

    def test_model_filter_fast(self):
        self._make_task("LLM-014", model="vibe-fast")
        self._make_task("LLM-015", model="vibe-deep")
        tasks_fast = helper.find_pending_tasks("vibe-fast")
        tasks_deep = helper.find_pending_tasks("vibe-deep")
        self.assertIn("LLM-014", tasks_fast)
        self.assertNotIn("LLM-015", tasks_fast)
        self.assertIn("LLM-015", tasks_deep)
        self.assertNotIn("LLM-014", tasks_deep)

    def test_empty_when_no_tasks(self):
        tasks = helper.find_pending_tasks()
        self.assertEqual(tasks, [])

    def test_includes_task_without_result_file(self):
        # No result file means PENDING by default
        self._make_task("LLM-016")
        tasks = helper.find_pending_tasks()
        self.assertIn("LLM-016", tasks)


class TestWriteResult(_TempRepoMixin, unittest.TestCase):

    def test_writes_result_file(self):
        helper.write_result("LLM-020", "COMPLETED_UNVERIFIED", {
            "model": "vibe-fast",
            "summary": "Added docstrings.",
            "files_modified": ["scripts/foo.py"],
            "test_results": ["3 passed"],
        })
        result = (self._results / "LLM-020.md").read_text()
        self.assertIn("COMPLETED_UNVERIFIED", result)
        self.assertIn("Added docstrings.", result)
        self.assertIn("scripts/foo.py", result)
        self.assertIn("3 passed", result)

    def test_rejects_invalid_status(self):
        with self.assertRaises(ValueError):
            helper.write_result("LLM-021", "NONSENSE", {})

    def test_preserves_previous_attempt_on_retry(self):
        # First attempt
        helper.write_result("LLM-022", "FAILED", {
            "attempt": 1,
            "summary": "First attempt failed due to import error.",
        })
        # Second attempt overwrites but preserves history
        helper.write_result("LLM-022", "COMPLETED_UNVERIFIED", {
            "attempt": 2,
            "summary": "Second attempt succeeded.",
        })
        text = (self._results / "LLM-022.md").read_text()
        self.assertIn("Second attempt succeeded.", text)
        self.assertIn("First attempt failed", text)


class TestCheckInterrupted(_TempRepoMixin, unittest.TestCase):

    def test_no_claims_returns_empty(self):
        self.assertEqual(helper.check_interrupted_claims(), [])

    def test_live_pid_not_reported(self):
        self._make_task("LLM-030")
        helper.claim_task("LLM-030", worker_id="live-worker")
        # PID is our own process, which is alive
        interrupted = helper.check_interrupted_claims()
        self.assertEqual(interrupted, [])

    def test_dead_pid_reported(self):
        self._make_task("LLM-031")
        claim_file = self._claims / "LLM-031.claim.json"
        import socket
        dead_record = {
            "task_id": "LLM-031",
            "worker_id": "dead-worker",
            "pid": 99999999,  # Very unlikely to be alive
            "host": socket.gethostname(),
            "started_at": "2026-01-01T00:00:00+00:00",
        }
        claim_file.write_text(json.dumps(dead_record), encoding="utf-8")
        # Mock _pid_alive to return False for that PID
        with patch.object(helper, "_pid_alive", return_value=False):
            interrupted = helper.check_interrupted_claims()
        self.assertEqual(len(interrupted), 1)
        self.assertEqual(interrupted[0]["task_id"], "LLM-031")


class TestTaskStatus(_TempRepoMixin, unittest.TestCase):

    def test_returns_pending_when_no_file(self):
        self.assertEqual(helper.task_status("LLM-040"), "PENDING")

    def test_reads_status_from_file(self):
        self._make_result("LLM-041", "VERIFIED")
        self.assertEqual(helper.task_status("LLM-041"), "VERIFIED")


class TestGetClaim(_TempRepoMixin, unittest.TestCase):

    def test_none_when_unclaimed(self):
        self.assertIsNone(helper.get_claim("LLM-050"))

    def test_returns_record_when_claimed(self):
        self._make_task("LLM-051")
        helper.claim_task("LLM-051", worker_id="wk")
        claim = helper.get_claim("LLM-051")
        self.assertIsNotNone(claim)
        self.assertEqual(claim["worker_id"], "wk")


if __name__ == "__main__":
    unittest.main()
