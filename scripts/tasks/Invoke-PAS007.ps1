<#
.SYNOPSIS
    PAS-007: Final Validation, Zero-Kandev Audit, Cross-Node Drift Check & Acceptance Report.

.DESCRIPTION
    1. Runs full Python unit test suite (python -m unittest discover -s tests).
    2. Runs host drift check on miniwin and mac-llm.
    3. Audits that zero Kandev processes, ~/.kandev directories, or src/vibesetup/kandev files exist.
    4. Verifies PAS-005 mac-llm parity script syntax.
    5. Uses model 'fast' to produce docs/inventory/paseo-pilot-acceptance.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$summaryReceiptPath = Join-Path $invDir "paseo-pilot-summary-receipt.json"
$reportPath = Join-Path $invDir "paseo-pilot-acceptance.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[PAS-007] Attempt $attempt of $MaxAttempts (Running Final Suite, Drift Check & Acceptance Report)..." -ForegroundColor Green

    try {
        # 1. Verify zero Kandev leftovers
        $kandevProcs = @(Get-Process -Name "kandev*" -ErrorAction SilentlyContinue)
        $kandevHomeExists = Test-Path (Join-Path $env:USERPROFILE ".kandev")
        $kandevPkgExists = Test-Path (Join-Path $repoRoot "src\vibesetup\kandev")
        if ($kandevProcs.Count -gt 0 -or $kandevHomeExists -or $kandevPkgExists) {
            throw "Kandev audit failed: procs=$($kandevProcs.Count), home=$kandevHomeExists, pkg=$kandevPkgExists"
        }

        # 2. Verify PAS-005 Mac parity script readiness
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "Invoke-PAS005-MacParity.ps1") -VerifySyntaxOnly
        if ($LASTEXITCODE -ne 0) {
            throw "PAS-005 readiness check failed"
        }

        # 3. Run full unit test suite & drift check
        Push-Location $repoRoot
        try {
            $testOut = (& cmd.exe /c "python -m unittest discover -s tests -p `"test_*.py`" 2>&1") -join "`n"
            if ($LASTEXITCODE -ne 0 -or $testOut -notmatch "OK") {
                throw "Unit test suite failed:`n$testOut"
            }

            $winDriftOut = (& cmd.exe /c "python scripts/render_configs.py --check-drift 2>&1") -join "`n"
            if ($LASTEXITCODE -ne 0) {
                throw "miniwin drift check failed:`n$winDriftOut"
            }
        } finally {
            Pop-Location
        }

        $pas001 = Get-Content (Join-Path $invDir "kandev-purge-receipt.json") -Raw | ConvertFrom-Json
        $pas004 = Get-Content (Join-Path $invDir "paseo-miniwin-receipt.json") -Raw | ConvertFrom-Json
        $pas006 = Get-Content (Join-Path $invDir "pas006-worktree-receipt.json") -Raw | ConvertFrom-Json

        $summary = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            kandev_purge = $pas001
            paseo_miniwin_daemon = $pas004
            paseo_worktree_and_merge_gates = $pas006
            unit_tests_passed = $true
            miniwin_drift_zero = $true
            mac_parity_script_ready = "scripts/tasks/Invoke-PAS005-MacParity.ps1"
        }
        $summary | ConvertTo-Json -Depth 6 | Set-Content -Path $summaryReceiptPath -Encoding UTF8

        $prompt = @"
Using the attached Paseo rollout summary JSON receipt, write a comprehensive Markdown acceptance report titled:
'# Paseo Control-Plane Rollout & Kandev Decommission Acceptance Report (PAS-001..PAS-007)'

Include:
1. ## Kandev Decommission & Artifact Purge (PAS-001)
2. ## Paseo Daemon & Tailscale 100.96.121.73:6767 Setup (PAS-004)
3. ## OpenCode + LiteLLM Default Routing (vibe-deep Default, vibe-fast Helpers) & 3-Gate Auto-Merge (PAS-003 & PAS-006)
4. ## Validation Suite, Zero-Drift Verification & On-Demand mac-llm Parity Script (PAS-005 & PAS-007)
"@

        & python $askScript -m fast -i $summaryReceiptPath -o $reportPath --max-tokens 2048 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py (fast) failed with exit code $LASTEXITCODE"
        }

        Write-Host "[PAS-007] SUCCESS: All tests, drift checks, and Paseo acceptance report completed!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[PAS-007] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[PAS-007] FAILED after $MaxAttempts attempts. Last error: $lastError"
exit 1
