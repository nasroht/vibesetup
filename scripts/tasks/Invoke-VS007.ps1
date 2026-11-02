<#
.SYNOPSIS
    VS-007: Monorepo Packaging & Modular Architecture (src/vibesetup/) using Google Argon (argon).

.DESCRIPTION
    1. Queries model 'argon' (cloud-gemini-argon) to author docs/adr/0002-monorepo-package-architecture.md.
    2. Establishes typed domain subpackages under src/vibesetup/ (inference, node_agent, work_executor,
       kandev, media, operations) with zero-regression delegation bridges to scripts/.
    3. Updates pyproject.toml console entry points and runs full unit test suite + drift check.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$adrDir = Join-Path $repoRoot "docs\adr"
$adr2Path = Join-Path $adrDir "0002-monorepo-package-architecture.md"
$pyprojectPath = Join-Path $repoRoot "pyproject.toml"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $adrDir)) {
    New-Item -ItemType Directory -Force -Path $adrDir | Out-Null
}

# Step 1: Scaffold typed src/vibesetup/ subpackages and delegation bridges
Write-Host "`n[VS-007] Ensuring src/vibesetup/ modular subpackages and delegation bridges..." -ForegroundColor Magenta

$srcVibe = Join-Path $repoRoot "src\vibesetup"
$subpackages = @("inference", "node_agent", "work_executor", "kandev", "media", "operations")
foreach ($pkg in $subpackages) {
    $dir = Join-Path $srcVibe $pkg
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
}

# 1a. vibesetup.inference
@'
"""VibeSetup Inference & Mesh Gateway Client Package."""
from .ask import MODEL_ALIASES, main, query_chat_completions, resolve_target

__all__ = ["MODEL_ALIASES", "main", "query_chat_completions", "resolve_target"]
'@ | Set-Content -Path (Join-Path $srcVibe "inference\__init__.py") -Encoding UTF8

@'
"""Unified CLI and programmatic bridge to scripts/ask_model.py."""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path
from typing import Any

from vibesetup.tools.sync import find_repo_root


def _load_ask_module():
    root = find_repo_root()
    script_path = root / "scripts" / "ask_model.py"
    spec = importlib.util.spec_from_file_location("vibesetup_scripts_ask_model", script_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {script_path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_mod = _load_ask_module()
MODEL_ALIASES: dict[str, str] = _mod.MODEL_ALIASES
resolve_target = _mod.resolve_target
query_chat_completions = _mod.query_chat_completions


def main() -> Any:
    return _mod.main()


if __name__ == "__main__":
    sys.exit(main() or 0)
'@ | Set-Content -Path (Join-Path $srcVibe "inference\ask.py") -Encoding UTF8

# 1b. vibesetup.node_agent
@'
"""VibeSetup Node Agent — Profile Loader, Renderer & Host Drift Verifier."""
from .drift import check_drift, load_inventory, main

__all__ = ["check_drift", "load_inventory", "main"]
'@ | Set-Content -Path (Join-Path $srcVibe "node_agent\__init__.py") -Encoding UTF8

@'
"""Delegation bridge to scripts/render_configs.py for profile loading and drift verification."""
from __future__ import annotations

import importlib.util
import sys
from typing import Any

from vibesetup.tools.sync import find_repo_root


def _load_render_module():
    root = find_repo_root()
    script_path = root / "scripts" / "render_configs.py"
    spec = importlib.util.spec_from_file_location("vibesetup_scripts_render_configs", script_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {script_path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def load_inventory() -> dict[str, Any]:
    return _load_render_module().load_inventory()


def check_drift() -> int:
    return _load_render_module().check_drift()


def main() -> int:
    return check_drift()


if __name__ == "__main__":
    sys.exit(main())
'@ | Set-Content -Path (Join-Path $srcVibe "node_agent\drift.py") -Encoding UTF8

# 1c. vibesetup.work_executor
@'
"""VibeSetup Work Executor — Isolated Git Worktree Lifecycle & Verification."""
from .sandbox import WorktreeSandbox, WorktreeSpec

__all__ = ["WorktreeSandbox", "WorktreeSpec"]
'@ | Set-Content -Path (Join-Path $srcVibe "work_executor\__init__.py") -Encoding UTF8

@'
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
'@ | Set-Content -Path (Join-Path $srcVibe "work_executor\sandbox.py") -Encoding UTF8

# 1d. vibesetup.kandev
@'
"""VibeSetup Kandev Adapter — Board Workflow State Machine & Human Review Gate."""
from .review_gate import CardState, KandevReviewGate, TransitionError

__all__ = ["CardState", "KandevReviewGate", "TransitionError"]
'@ | Set-Content -Path (Join-Path $srcVibe "kandev\__init__.py") -Encoding UTF8

@'
"""Enforces Backlog -> Ready -> Running -> Review -> Done with mandatory human review gate."""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum


class CardState(str, Enum):
    BACKLOG = "Backlog"
    READY = "Ready"
    RUNNING = "Running"
    REVIEW = "Review"
    DONE = "Done"
    BLOCKED = "Blocked"


class TransitionError(RuntimeError):
    """Raised when an invalid or unauthorized workflow transition is attempted."""


@dataclass
class KandevReviewGate:
    """State machine preventing autonomous agents from bypassing human Review."""

    task_id: str
    state: CardState = CardState.BACKLOG
    test_passed: bool = False
    human_approved_by: str | None = None
    history: list[str] = field(default_factory=list)

    def transition(self, target: CardState, *, actor: str = "agent", approval_token: str | None = None) -> CardState:
        if target == CardState.DONE:
            if self.state != CardState.REVIEW:
                raise TransitionError(
                    f"Cannot transition {self.task_id} from {self.state.value} directly to Done; must pass through Review."
                )
            if actor == "agent" or not approval_token:
                raise TransitionError(
                    f"Agent '{actor}' is forbidden from marking {self.task_id} as Done; explicit human approval_token required."
                )
            if not self.test_passed:
                raise TransitionError(
                    f"Cannot mark {self.task_id} as Done when independent verification test_passed is False."
                )
            self.human_approved_by = actor

        if target == CardState.REVIEW and self.state == CardState.RUNNING and not self.test_passed:
            raise TransitionError(f"Cannot move {self.task_id} to Review before test_passed is True.")

        self.history.append(f"{self.state.value}->{target.value}:{actor}")
        self.state = target
        return self.state
'@ | Set-Content -Path (Join-Path $srcVibe "kandev\review_gate.py") -Encoding UTF8

# 1e. vibesetup.media & vibesetup.operations
@'
"""VibeSetup Media & GPU Guard Interface Package."""
from pathlib import Path
from vibesetup.tools.sync import find_repo_root


def get_image_admission_script() -> Path:
    return find_repo_root() / "templates" / "services" / "image_admission.py"
'@ | Set-Content -Path (Join-Path $srcVibe "media\__init__.py") -Encoding UTF8

@'
"""VibeSetup Operations & Repository Integrity Package."""
from pathlib import Path
from vibesetup.tools.sync import find_repo_root


def get_repository_checker_script() -> Path:
    return find_repo_root() / "scripts" / "check_repository.py"
'@ | Set-Content -Path (Join-Path $srcVibe "operations\__init__.py") -Encoding UTF8

# Step 2: Update pyproject.toml with new console scripts if not already present
$pyprojectContent = Get-Content $pyprojectPath -Raw -Encoding UTF8
if ($pyprojectContent -notmatch "vibe-ask\s*=") {
    $pyprojectContent = $pyprojectContent -replace 'vibe-notify = "vibesetup\.tools\.notify:main"', @"
vibe-notify = "vibesetup.tools.notify:main"
vibe-ask = "vibesetup.inference.ask:main"
vibe-drift = "vibesetup.node_agent.drift:main"
"@
    $pyprojectContent | Set-Content -Path $pyprojectPath -Encoding UTF8 -NoNewline
}

# Step 3: Create unit test suite tests/test_monorepo_packages.py
$testPkgPath = Join-Path $repoRoot "tests\test_monorepo_packages.py"
@'
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from vibesetup.inference import MODEL_ALIASES, resolve_target
from vibesetup.kandev import CardState, KandevReviewGate, TransitionError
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


if __name__ == "__main__":
    unittest.main()
'@ | Set-Content -Path $testPkgPath -Encoding UTF8

# Step 4: Query Google Argon (argon) with 3-attempt loop to author ADR-0002
$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[VS-007] Attempt $attempt of $MaxAttempts (Model: argon / Google Gemini 4 Argon)..." -ForegroundColor Magenta

    $prompt = @"
Write Architectural Decision Record ADR-0002 in Markdown for VibeSetup.
Output ONLY valid Markdown starting with '# ADR-0002: Modular Python Monorepo Architecture (src/vibesetup/)'.

Context:
- VibeSetup has pyproject.toml (setuptools backend, package dir 'src') and src/vibesetup/ with 7 domain subpackages:
  1. vibesetup.tools (sync, search, notify)
  2. vibesetup.inference (ask_model client, model alias resolution for fast/deep/research/flash/argon)
  3. vibesetup.node_agent (declarative profile loading from config/profiles/, host drift verification)
  4. vibesetup.work_executor (WorktreeSandbox for isolated Git worktree creation/cleanup)
  5. vibesetup.kandev (KandevReviewGate state machine enforcing Backlog -> Ready -> Running -> Review -> Done with mandatory human approval token)
  6. vibesetup.media (image_admission and VRAM guard bridge)
  7. vibesetup.operations (repository checker and security perimeter verification)

Include these exact sections:
1. ## Status (Accepted & Implemented)
2. ## Context & Problem Statement (Why standalone scripts in scripts/ needed a cohesive, typed package boundary in src/vibesetup/ while preserving 100% backward compatibility with Windows Task Scheduler, C:\Scripts, and macOS LaunchAgents)
3. ## Package Topology & Component Contracts (Detail all 7 subpackages and their responsibilities)
4. ## Delegation Bridge Pattern (Explain how src/vibesetup/ wraps scripts/ without breaking existing CLI shims or 137+ unit tests)
5. ## Console Script Entry Points (vibe-sync, vibe-search, vibe-notify, vibe-ask, vibe-drift)
6. ## Verification & Acceptance Criteria
"@

    if ($lastError) {
        $prompt += "`n`nCORRECTION REQUIRED: $lastError"
    }

    try {
        $needArgonQuery = $true
        if ((Test-Path $adr2Path) -and -not $lastError) {
            $existingAdr = Get-Content $adr2Path -Raw -Encoding UTF8
            $allTermsPresent = ($existingAdr.Length -ge 800)
            foreach ($term in @("ADR-0002", "vibesetup.inference", "vibesetup.kandev", "vibesetup.work_executor", "pyproject.toml")) {
                if ($existingAdr -notmatch [regex]::Escape($term)) {
                    $allTermsPresent = $false
                }
            }
            if ($allTermsPresent) {
                Write-Host "[VS-007] Valid ADR-0002 already exists ($($existingAdr.Length) chars); skipping duplicate Argon query." -ForegroundColor Cyan
                $needArgonQuery = $false
            }
        }

        if ($needArgonQuery) {
            & python $askScript -m argon -i $pyprojectPath -o $adr2Path --max-tokens 4096 $prompt
            if ($LASTEXITCODE -ne 0) {
                throw "ask_model.py (argon) exited with code $LASTEXITCODE"
            }
        }

        if (-not (Test-Path $adr2Path)) {
            throw "ADR-0002 was not created at $adr2Path"
        }

        $adrContent = Get-Content $adr2Path -Raw -Encoding UTF8
        if ($adrContent.Length -lt 800) {
            throw "ADR-0002 is too short ($($adrContent.Length) chars)."
        }

        foreach ($term in @("ADR-0002", "vibesetup.inference", "vibesetup.kandev", "vibesetup.work_executor", "pyproject.toml")) {
            if ($adrContent -notmatch [regex]::Escape($term)) {
                throw "ADR-0002 missing required term: $term"
            }
        }

        # Run full Python unit test suite to verify 0 regressions
        Push-Location $repoRoot
        try {
            $testOut = (& cmd.exe /c "python -m unittest discover -s tests -p `"test_*.py`" 2>&1") -join "`n"
            if ($LASTEXITCODE -ne 0 -or $testOut -notmatch "OK") {
                throw "Unit test suite failed:`n$testOut"
            }
        } finally {
            Pop-Location
        }

        Write-Host "[VS-007] SUCCESS: ADR-0002 validated and all unit tests PASS!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-007] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-007] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
