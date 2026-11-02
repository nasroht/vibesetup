"""Isolated Git worktree lifecycle manager for local agent execution."""
from __future__ import annotations

import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class WorktreeSpec:
    task_id: str
    branch_name: str
    worktree_path: Path


class WorktreeSandbox:
    """Manages disposable Git worktrees with strict path containment."""

    def __init__(self, repo_root: Path) -> None:
        self.repo_root = Path(repo_root).resolve()

    def build_spec(self, task_id: str, base_dir: Path | None = None) -> WorktreeSpec:
        safe_id = "".join(c if c.isalnum() or c in "-_" else "-" for c in task_id.lower())
        root_dir = Path(base_dir).resolve() if base_dir else (self.repo_root / ".worktrees")
        wt_path = (root_dir / safe_id).resolve()
        if self.repo_root not in wt_path.parents and wt_path.parent != root_dir:
            raise ValueError(f"Worktree path {wt_path} escapes allowed root {root_dir}")
        return WorktreeSpec(
            task_id=task_id,
            branch_name=f"pilot/{safe_id}",
            worktree_path=wt_path,
        )

    def create(self, spec: WorktreeSpec) -> Path:
        spec.worktree_path.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["git", "worktree", "add", "-B", spec.branch_name, str(spec.worktree_path), "HEAD"],
            cwd=self.repo_root,
            check=True,
            capture_output=True,
            text=True,
        )
        return spec.worktree_path

    def remove(self, spec: WorktreeSpec) -> None:
        if spec.worktree_path.exists():
            subprocess.run(
                ["git", "worktree", "remove", "--force", str(spec.worktree_path)],
                cwd=self.repo_root,
                check=False,
                capture_output=True,
                text=True,
            )
        subprocess.run(
            ["git", "branch", "-D", spec.branch_name],
            cwd=self.repo_root,
            check=False,
            capture_output=True,
            text=True,
        )
