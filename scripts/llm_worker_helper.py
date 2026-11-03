#!/usr/bin/env python3
"""Atomic task-claiming helper for the LLM local-worker delegation system.

Usage (from an OpenCode session or standalone):
    python scripts/llm_worker_helper.py list
    python scripts/llm_worker_helper.py claim LLM-001
    python scripts/llm_worker_helper.py release LLM-001
    python scripts/llm_worker_helper.py status LLM-001
    python scripts/llm_worker_helper.py check-interrupted

All public functions are importable for use inside task implementations.
"""

import json
import os
import platform
import socket
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TASKS_DIR = ROOT / "LLM_Tasks"
CLAIMS_DIR = TASKS_DIR / "claims"
RESULTS_DIR = ROOT / "LLM_Results"

VALID_STATUSES = {
    "PENDING",
    "IN_PROGRESS",
    "COMPLETED_UNVERIFIED",
    "VERIFIED",
    "FAILED",
    "BLOCKED",
}


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------

def _now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _claim_path(task_id: str) -> Path:
    return CLAIMS_DIR / f"{task_id}.claim.json"


def _task_path(task_id: str) -> Path:
    return TASKS_DIR / f"{task_id}.md"


def _result_path(task_id: str) -> Path:
    return RESULTS_DIR / f"{task_id}.md"


def _pid_alive(pid: int) -> bool:
    """Return True if the given PID is still running on this host."""
    try:
        if platform.system() == "Windows":
            import subprocess
            result = subprocess.run(
                ["tasklist", "/FI", f"PID eq {pid}", "/NH", "/FO", "CSV"],
                capture_output=True, text=True, encoding="utf-8", errors="replace"
            )
            return str(pid) in result.stdout
        else:
            os.kill(pid, 0)
            return True
    except (ProcessLookupError, PermissionError):
        return False
    except Exception:
        return False


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

def claim_task(task_id: str, worker_id: str | None = None) -> dict:
    """Atomically claim task_id.  Raises RuntimeError if already claimed.

    Returns the claim record on success.
    """
    CLAIMS_DIR.mkdir(parents=True, exist_ok=True)
    claim_file = _claim_path(task_id)

    if not _task_path(task_id).exists():
        raise FileNotFoundError(f"Task file not found: {_task_path(task_id)}")

    record = {
        "task_id": task_id,
        "worker_id": worker_id or f"worker-{os.getpid()}",
        "pid": os.getpid(),
        "host": socket.gethostname(),
        "started_at": _now_iso(),
    }
    payload = json.dumps(record, indent=2).encode()

    # O_EXCL guarantees atomicity: fails if file already exists
    try:
        fd = os.open(str(claim_file), os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        try:
            os.write(fd, payload)
        finally:
            os.close(fd)
    except FileExistsError:
        existing = json.loads(claim_file.read_text(encoding="utf-8"))
        raise RuntimeError(
            f"Task {task_id} already claimed by worker '{existing.get('worker_id')}' "
            f"(PID {existing.get('pid')}) on {existing.get('host')} "
            f"since {existing.get('started_at')}"
        )

    return record


def release_claim(task_id: str) -> bool:
    """Delete the claim file for task_id.  Returns True if deleted, False if not found."""
    claim_file = _claim_path(task_id)
    if claim_file.exists():
        claim_file.unlink()
        return True
    return False


def find_pending_tasks(model_preference: str | None = None) -> list[str]:
    """Scan LLM_Tasks/*.md and return task IDs that are PENDING and unclaimed.

    Optionally filter by model_preference ('vibe-fast' or 'vibe-deep').
    Returns task IDs sorted by numeric suffix (LLM-001 < LLM-002 …).
    """
    if not TASKS_DIR.exists():
        return []

    claimed = {p.stem.replace(".claim", "") for p in CLAIMS_DIR.glob("*.claim.json")}
    results: list[str] = []

    for task_file in sorted(TASKS_DIR.glob("LLM-*.md")):
        task_id = task_file.stem
        if task_id in claimed:
            continue

        # Check result file for non-PENDING status
        result_file = _result_path(task_id)
        if result_file.exists():
            text = result_file.read_text(encoding="utf-8")
            for line in text.splitlines():
                if line.startswith("- **Status:**"):
                    status = line.split("**Status:**", 1)[1].strip()
                    if status != "PENDING":
                        break  # skip completed/failed tasks
            else:
                pass  # no status line found; include it
            # re-check the variable is defined
            status_val = ""
            for line in text.splitlines():
                if line.startswith("- **Status:**"):
                    status_val = line.split("**Status:**", 1)[1].strip()
                    break
            if status_val and status_val != "PENDING":
                continue

        # Filter by model preference
        if model_preference:
            text = task_file.read_text(encoding="utf-8")
            model_line = ""
            for line in text.splitlines():
                if line.startswith("- **Recommended model:**"):
                    model_line = line.lower()
                    break
            if model_preference.lower() not in model_line:
                continue

        results.append(task_id)

    return results


def write_result(task_id: str, status: str, data: dict) -> None:
    """Write or update LLM_Results/<task_id>.md with result data.

    ``status`` must be one of VALID_STATUSES.
    ``data`` keys (all optional):
        model, start_time, end_time, files_modified (list), summary,
        commands (list of str), test_results (list of str), failures (list of str),
        remaining_work (list of str), requires_review (bool), attempt (int).
    """
    if status not in VALID_STATUSES:
        raise ValueError(f"Invalid status '{status}'. Must be one of {VALID_STATUSES}")

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    result_file = _result_path(task_id)

    # Preserve previous attempt block if file already exists
    previous_block = ""
    if result_file.exists():
        existing = result_file.read_text(encoding="utf-8")
        marker = "## Previous Attempts"
        if marker in existing:
            previous_block = existing[existing.index(marker):]
        else:
            # First retry: wrap existing content as previous attempt
            attempt_num = data.get("attempt", 1) - 1
            if attempt_num >= 1:
                previous_block = f"## Previous Attempts\n\n### Attempt {attempt_num}\n\n{existing.strip()}\n"

    model = data.get("model", "unknown")
    start = data.get("start_time", _now_iso())
    end = data.get("end_time", _now_iso())
    files = "\n".join(f"  - {f}" for f in data.get("files_modified", [])) or "  (none)"
    summary = data.get("summary", "").strip() or "(no summary provided)"
    commands = "\n".join(f"  - `{c}`" for c in data.get("commands", [])) or "  (none)"
    test_results = "\n".join(f"  - {t}" for t in data.get("test_results", [])) or "  (none)"
    failures = "\n".join(f"  - {f}" for f in data.get("failures", [])) or "  (none)"
    remaining = "\n".join(f"  - {r}" for r in data.get("remaining_work", [])) or "  (none)"
    review = "Yes — do not promote to VERIFIED without Antigravity sign-off" if data.get("requires_review", True) else "No"
    attempt_num = data.get("attempt", 1)

    content = f"""# Result: {task_id}

- **Status:** {status}
- **Task:** LLM_Tasks/{task_id}.md
- **Model:** {model}
- **Attempt:** {attempt_num}
- **Start:** {start}
- **End:** {end}

## Files Modified

{files}

## Implementation Summary

{summary}

## Commands Executed

{commands}

## Test Results

{test_results}

## Failures / Uncertainty

{failures}

## Remaining Work

{remaining}

## Requires Independent Antigravity Review?

{review}

---
*A local model may set status to COMPLETED_UNVERIFIED but must not independently promote to VERIFIED.*
"""

    if previous_block:
        content = content + "\n" + previous_block

    result_file.write_text(content, encoding="utf-8")


def check_interrupted_claims() -> list[dict]:
    """Return a list of claim records where the owning PID is no longer alive."""
    CLAIMS_DIR.mkdir(parents=True, exist_ok=True)
    interrupted = []
    for claim_file in CLAIMS_DIR.glob("*.claim.json"):
        try:
            record = json.loads(claim_file.read_text(encoding="utf-8"))
        except Exception:
            interrupted.append({"claim_file": str(claim_file), "error": "unreadable"})
            continue
        pid = record.get("pid", -1)
        host = record.get("host", "")
        if host == socket.gethostname() and not _pid_alive(pid):
            interrupted.append(record)
    return interrupted


def get_claim(task_id: str) -> dict | None:
    """Return the current claim record for task_id, or None if unclaimed."""
    claim_file = _claim_path(task_id)
    if not claim_file.exists():
        return None
    try:
        return json.loads(claim_file.read_text(encoding="utf-8"))
    except Exception:
        return None


def task_status(task_id: str) -> str:
    """Return the current status string from the result file, or 'PENDING' if not found."""
    result_file = _result_path(task_id)
    if not result_file.exists():
        return "PENDING"
    for line in result_file.read_text(encoding="utf-8").splitlines():
        if line.startswith("- **Status:**"):
            return line.split("**Status:**", 1)[1].strip()
    return "PENDING"


# ---------------------------------------------------------------------------
# CLI entry point
# ---------------------------------------------------------------------------

def _cli(args: list[str]) -> int:
    if not args:
        print(__doc__)
        return 0

    cmd = args[0]

    if cmd == "list":
        model = args[1] if len(args) > 1 else None
        tasks = find_pending_tasks(model)
        if not tasks:
            print("No PENDING unclaimed tasks found.")
        for t in tasks:
            print(t)
        return 0

    if cmd == "claim":
        if len(args) < 2:
            print("Usage: claim <task-id>", file=sys.stderr)
            return 1
        task_id = args[1]
        try:
            record = claim_task(task_id)
            print(f"Claimed {task_id}: {json.dumps(record, indent=2)}")
            return 0
        except (RuntimeError, FileNotFoundError) as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1

    if cmd == "release":
        if len(args) < 2:
            print("Usage: release <task-id>", file=sys.stderr)
            return 1
        task_id = args[1]
        removed = release_claim(task_id)
        print(f"Released claim for {task_id}: {'removed' if removed else 'not found'}")
        return 0

    if cmd == "status":
        if len(args) < 2:
            print("Usage: status <task-id>", file=sys.stderr)
            return 1
        task_id = args[1]
        status = task_status(task_id)
        claim = get_claim(task_id)
        print(f"Status: {status}")
        if claim:
            print(f"Claim: {json.dumps(claim, indent=2)}")
        else:
            print("Claim: (none)")
        return 0

    if cmd == "check-interrupted":
        interrupted = check_interrupted_claims()
        if not interrupted:
            print("No interrupted claims detected.")
        else:
            for r in interrupted:
                print(json.dumps(r, indent=2))
        return len(interrupted)

    print(f"Unknown command: {cmd}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(_cli(sys.argv[1:]))
