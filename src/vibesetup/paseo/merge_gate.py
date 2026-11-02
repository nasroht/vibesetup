"""Three-Gate Autonomous Worktree Merge, Rollback Ref & Failure Notification Helper."""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path
import subprocess
import sys

from vibesetup.tools.notify import main as notify_main
from vibesetup.tools.sync import find_repo_root


class MergeGateError(RuntimeError):
    """Raised when one of the 3 mandatory pre-merge validation gates fails."""


@dataclass
class MergeGateResult:
    branch: str
    tests_passed: bool
    drift_passed: bool
    gitleaks_passed: bool
    rollback_ref: str
    merged: bool
    pushed: bool


def _run_cmd(cmd: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, check=False)


def run_auto_merge_gates(
    repo_root: Path,
    branch_name: str,
    worktree_path: Path | None = None,
    *,
    dry_run: bool = False,
    push_remote: bool = True,
) -> MergeGateResult:
    """Run unit tests, drift check, and gitleaks before recording rollback ref and merging to main."""
    repo_root = Path(repo_root).resolve()
    check_dir = Path(worktree_path).resolve() if worktree_path else repo_root

    # Gate 1: Full unit test suite
    res_tests = _run_cmd([sys.executable, "-m", "unittest", "discover", "-s", "tests", "-p", "test_*.py"], cwd=check_dir)
    if res_tests.returncode != 0:
        raise MergeGateError(f"Gate 1 (Unit Tests) failed:\n{res_tests.stdout}\n{res_tests.stderr}")

    # Gate 2: Host configuration drift check
    res_drift = _run_cmd([sys.executable, "scripts/render_configs.py", "--check-drift"], cwd=check_dir)
    if res_drift.returncode != 0:
        raise MergeGateError(f"Gate 2 (Host Drift Check) failed:\n{res_drift.stdout}\n{res_drift.stderr}")

    # Gate 3: Gitleaks secret scan
    res_leaks = _run_cmd(["gitleaks", "detect", "--no-banner", "--source", str(check_dir)], cwd=check_dir)
    if res_leaks.returncode != 0:
        raise MergeGateError(f"Gate 3 (Gitleaks Secret Scan) failed:\n{res_leaks.stdout}\n{res_leaks.stderr}")

    safe_branch = branch_name.replace("/", "-")
    rollback_ref = f"refs/rollback/{safe_branch}"

    if dry_run:
        return MergeGateResult(
            branch=branch_name,
            tests_passed=True,
            drift_passed=True,
            gitleaks_passed=True,
            rollback_ref=rollback_ref,
            merged=False,
            pushed=False,
        )

    # Record pre-merge rollback ref on main
    _run_cmd(["git", "update-ref", rollback_ref, "HEAD"], cwd=repo_root)

    # Merge branch into main
    res_merge = _run_cmd(["git", "merge", "--no-ff", "-m", f"chore(paseo): auto-merge verified branch {branch_name}", branch_name], cwd=repo_root)
    if res_merge.returncode != 0:
        raise MergeGateError(f"Git merge failed:\n{res_merge.stdout}\n{res_merge.stderr}")

    pushed = False
    if push_remote:
        res_push = _run_cmd(["git", "push", "origin", "main"], cwd=repo_root)
        if res_push.returncode != 0:
            raise MergeGateError(f"Git push failed:\n{res_push.stdout}\n{res_push.stderr}")
        pushed = True

    return MergeGateResult(
        branch=branch_name,
        tests_passed=True,
        drift_passed=True,
        gitleaks_passed=True,
        rollback_ref=rollback_ref,
        merged=True,
        pushed=pushed,
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Paseo 3-gate worktree auto-merge and rollback helper")
    parser.add_argument("--branch", required=True, help="Worktree branch name to validate and merge")
    parser.add_argument("--worktree", default=None, help="Optional path to the worktree checkout")
    parser.add_argument("--dry-run", action="store_true", help="Run the 3 validation gates without merging or pushing")
    parser.add_argument("--no-push", action="store_true", help="Merge locally without pushing to origin")
    args = parser.parse_args(argv)

    root = find_repo_root()
    wt = Path(args.worktree) if args.worktree else None
    try:
        res = run_auto_merge_gates(
            root,
            args.branch,
            wt,
            dry_run=args.dry_run,
            push_remote=(not args.no_push),
        )
        notify_main(["Paseo Auto-Merge PASS", f"Branch {res.branch} passed all 3 gates (rollback: {res.rollback_ref})."])
        return 0
    except MergeGateError as exc:
        notify_main(["Paseo Auto-Merge BLOCKED", f"Branch {args.branch} failed validation gates; worktree preserved."])
        print(str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
