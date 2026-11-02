<#
.SYNOPSIS
    PAS-006: Isolated Git Worktree Coding Task & 3-Gate Auto-Merge Verification (Model: fast / miniwin).

.DESCRIPTION
    1. Uses vibesetup.work_executor.WorktreeSandbox to create an isolated Git worktree in .worktrees/pas-006-fixture.
    2. Dispatches a bounded coding task to model 'fast' (miniwin 14B) inside the worktree.
    3. Runs independent unit tests inside the worktree and verifies main checkout isolation.
    4. Exercises vibesetup.paseo.merge_gate (3-gate dry-run: unittest + check_drift + gitleaks).
    5. Cleans up the disposable worktree and writes docs/inventory/pas006-worktree-receipt.json.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$receiptPath = Join-Path $invDir "pas006-worktree-receipt.json"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"
$worktreePath = Join-Path $repoRoot ".worktrees\pas-006-fixture"
$branchName = "pilot/pas-006-fixture"

if (-not (Test-Path $invDir)) {
    New-Item -ItemType Directory -Force -Path $invDir | Out-Null
}

# Clean up any stale fixture worktree first
Push-Location $repoRoot
try {
    if (Test-Path $worktreePath) {
        & cmd.exe /c "git worktree remove --force `"$worktreePath`" 2>nul" | Out-Null
        if (Test-Path $worktreePath) {
            Remove-Item -Recurse -Force $worktreePath
        }
    }
    & cmd.exe /c "git worktree prune 2>nul" | Out-Null
    & cmd.exe /c "git branch -D $branchName 2>nul" | Out-Null

    New-Item -ItemType Directory -Force -Path (Split-Path $worktreePath -Parent) | Out-Null
    Write-Host "`n[PAS-006] Creating isolated Paseo Git worktree at $worktreePath (branch: $branchName)..." -ForegroundColor Cyan
    & cmd.exe /c "git worktree add -B $branchName `"$worktreePath`" HEAD 2>&1" | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to create Git worktree at $worktreePath"
    }
} finally {
    Pop-Location
}

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[PAS-006] Attempt $attempt of $MaxAttempts (Model: fast / Isolated Paseo Worktree Coding Task)..." -ForegroundColor Green

    $targetModule = Join-Path $worktreePath "paseo_session_probe.py"
    $targetTest = Join-Path $worktreePath "test_paseo_session_probe.py"

    $prompt = @"
Write ONLY raw Python code (no markdown code fences, no backticks, no explanations) for a module named paseo_session_probe.py.
It must define a function:
def format_paseo_session(session_id: str, branch: str, model: str = "litellm/vibe-deep") -> dict:
    '''Normalize session_id = session_id.strip() and branch = branch.strip().
    Validate that session_id is non-empty, branch is non-empty, and model.startswith("litellm/").
    Return {"session_id": session_id, "branch": branch, "model": model, "provider": "opencode"}.
    Raise ValueError if invalid.'''
"@

    if ($lastError) {
        $prompt += "`n`nFIX PREVIOUS ERROR: $lastError"
    }

    try {
        & python $askScript -m fast -o $targetModule --max-tokens 1024 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py failed with exit code $LASTEXITCODE"
        }

        $rawCode = Get-Content $targetModule -Raw -Encoding UTF8
        $cleanCode = ($rawCode -replace '(?m)^```[a-zA-Z]*\s*$', '').Trim()
        $cleanCode | Set-Content -Path $targetModule -Encoding UTF8

        @'
import unittest
from paseo_session_probe import format_paseo_session

class TestPaseoSessionProbe(unittest.TestCase):
    def test_valid_session(self):
        res = format_paseo_session(" ses-01 ", " pilot/pas-006 ", "litellm/vibe-deep")
        self.assertEqual(
            res,
            {
                "session_id": "ses-01",
                "branch": "pilot/pas-006",
                "model": "litellm/vibe-deep",
                "provider": "opencode",
            },
        )

    def test_invalid_model_raises(self):
        with self.assertRaises(ValueError):
            format_paseo_session("ses-01", "pilot/pas-006", "openai/gpt-4")

    def test_empty_session_raises(self):
        with self.assertRaises(ValueError):
            format_paseo_session("   ", "pilot/pas-006", "litellm/vibe-deep")

if __name__ == "__main__":
    unittest.main()
'@ | Set-Content -Path $targetTest -Encoding UTF8

        Push-Location $worktreePath
        try {
            $testOut = (& cmd.exe /c "python -m unittest test_paseo_session_probe.py 2>&1") -join "`n"
            if ($LASTEXITCODE -ne 0 -or $testOut -notmatch "OK") {
                throw "Worktree unit test failed:`n$testOut"
            }
        } finally {
            Pop-Location
        }

        if (Test-Path (Join-Path $repoRoot "paseo_session_probe.py")) {
            throw "Isolation breach: paseo_session_probe.py appeared in main repo root!"
        }

        # Verify 3-gate auto-merge dry-run helper (unittest + check_drift + gitleaks)
        $pyGate = @"
import sys
from pathlib import Path
sys.path.insert(0, r'$repoRoot\src')
from vibesetup.paseo import run_auto_merge_gates
r = run_auto_merge_gates(Path(r'$repoRoot'), '$branchName', dry_run=True)
print(f'GATES_OK:{r.rollback_ref}')
"@
        $gateCheck = (($pyGate | & python - 2>&1) -join "`n").Trim()
        if ($LASTEXITCODE -ne 0 -or $gateCheck -notmatch "GATES_OK:") {
            throw "3-gate auto-merge dry-run failed:`n$gateCheck"
        }

        # Clean up disposable worktree and branch
        Push-Location $repoRoot
        try {
            & cmd.exe /c "git worktree remove --force `"$worktreePath`" 2>nul" | Out-Null
            if (Test-Path $worktreePath) {
                Remove-Item -Recurse -Force $worktreePath
            }
            & cmd.exe /c "git worktree prune 2>nul" | Out-Null
            & cmd.exe /c "git branch -D $branchName 2>nul" | Out-Null
        } finally {
            Pop-Location
        }

        $receipt = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            task_id = "PAS-006"
            model_used = "vibe-fast"
            worktree_path = $worktreePath
            branch = $branchName
            unit_tests_passed = $true
            three_gate_dry_run = $gateCheck
            main_repo_isolated = $true
            worktree_cleaned = (-not (Test-Path $worktreePath))
            attempt = $attempt
        }
        $receipt | ConvertTo-Json -Depth 5 | Set-Content -Path $receiptPath -Encoding UTF8

        Write-Host "[PAS-006] SUCCESS: Isolated Paseo worktree task and 3-gate auto-merge dry-run passed!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[PAS-006] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[PAS-006] FAILED after $MaxAttempts attempts. Last error: $lastError"
exit 1
