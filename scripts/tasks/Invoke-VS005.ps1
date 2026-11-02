<#
.SYNOPSIS
    VS-005: Synthetic Git Worktree Fixture & Local Agent Execution (Model: fast / miniwin).

.DESCRIPTION
    1. Creates an isolated Git worktree on branch 'pilot/vs005-fixture'.
    2. Dispatches a bounded coding task to model 'fast' (vibe-fast on RTX 5080) inside the worktree.
    3. Executes independent unit tests inside the worktree, verifies zero cross-pollution in main repo,
       and saves the execution receipt to docs/inventory/vs005-worktree-receipt.json for VS-006.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$receiptPath = Join-Path $invDir "vs005-worktree-receipt.json"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"
$worktreePath = Join-Path ([System.IO.Path]::GetTempPath()) "vibesetup-vs005-fixture"
$branchName = "pilot/vs005-fixture"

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

    Write-Host "`n[VS-005] Creating isolated Git worktree at $worktreePath (branch: $branchName)..." -ForegroundColor Cyan
    & cmd.exe /c "git worktree add -B $branchName `"$worktreePath`" HEAD 2>&1" | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to create Git worktree at $worktreePath"
    }
} finally {
    Pop-Location
}

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[VS-005] Attempt $attempt of $MaxAttempts (Model: fast / Isolated Worktree Coding Task)..." -ForegroundColor Green

    $targetModule = Join-Path $worktreePath "worktree_probe.py"
    $targetTest = Join-Path $worktreePath "test_worktree_probe.py"

    $prompt = @"
Write ONLY raw Python code (no markdown code fences, no backticks, no explanations) for a module named worktree_probe.py.
It must define a function:
def format_task_card(task_id: str, title: str, state: str = "Running") -> dict:
    '''Normalize task_id = task_id.strip().upper() first.
    Validate that normalized task_id.startswith("VS-") and state is one of ("Backlog", "Ready", "Running", "Review", "Done", "Blocked").
    Return {"id": task_id, "title": title.strip(), "state": state}.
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

        # Strip accidental markdown code fences if the model included them
        $rawCode = Get-Content $targetModule -Raw -Encoding UTF8
        $cleanCode = ($rawCode -replace '(?m)^```[a-zA-Z]*\s*$', '').Trim()
        $cleanCode | Set-Content -Path $targetModule -Encoding UTF8

        # Write independent verification unit test in the worktree
        @'
import unittest
from worktree_probe import format_task_card

class TestWorktreeProbe(unittest.TestCase):
    def test_valid_card(self):
        res = format_task_card("vs-005", " Worktree Pilot ", "Running")
        self.assertEqual(res, {"id": "VS-005", "title": "Worktree Pilot", "state": "Running"})

    def test_invalid_id_raises(self):
        with self.assertRaises(ValueError):
            format_task_card("INVALID-1", "Title", "Running")

    def test_invalid_state_raises(self):
        with self.assertRaises(ValueError):
            format_task_card("VS-005", "Title", "InvalidState")

if __name__ == "__main__":
    unittest.main()
'@ | Set-Content -Path $targetTest -Encoding UTF8

        # Execute unit test inside the isolated worktree
        Push-Location $worktreePath
        try {
            $testOut = (& cmd.exe /c "python -m unittest test_worktree_probe.py 2>&1") -join "`n"
            if ($LASTEXITCODE -ne 0 -or $testOut -notmatch "OK") {
                throw "Worktree unit test failed:`n$testOut"
            }
            $wtStatus = (& cmd.exe /c "git status --short 2>&1") -join "; "
        } finally {
            Pop-Location
        }

        # Verify main repo does not contain worktree_probe.py
        if (Test-Path (Join-Path $repoRoot "worktree_probe.py")) {
            throw "Isolation breach: worktree_probe.py appeared in main repo root!"
        }

        $receipt = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            task_id = "VS-005"
            model_used = "vibe-fast"
            worktree_path = $worktreePath
            branch = $branchName
            card_state = "Review"
            test_passed = $true
            test_output = $testOut.Trim()
            worktree_status = $wtStatus
            main_repo_isolated = $true
            attempt = $attempt
        }

        $receipt | ConvertTo-Json -Depth 5 | Set-Content -Path $receiptPath -Encoding UTF8
        Write-Host "[VS-005] SUCCESS: Isolated worktree task passed unit tests on attempt $attempt! Receipt -> $receiptPath" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-005] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-005] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
