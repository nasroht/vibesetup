<#
.SYNOPSIS
    PAS-001: Halt, Uninstall & Hard-Delete All Kandev Artifacts on miniwin.

.DESCRIPTION
    1. Stops all running kandev.exe processes and verifies TCP port 38429 has 0 listeners.
    2. Uninstalls kandev via Scoop and removes the kdlbs/scoop-kandev bucket.
    3. Recursively deletes ~/.kandev on miniwin.
    4. Removes docs/inventory/kandev-*, docs/inventory/vs005-*, docs/inventory/vs006-*,
       docs/adr/0001-kandev-orchestration-pilot.md, and legacy Invoke-VS*.ps1 / Invoke-Wave*.ps1 scripts.
    5. Writes docs/inventory/kandev-purge-receipt.json and uses model 'fast' (miniwin 14B) to generate
       docs/inventory/kandev-purge-report.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$receiptPath = Join-Path $invDir "kandev-purge-receipt.json"
$reportPath = Join-Path $invDir "kandev-purge-report.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $invDir)) {
    New-Item -ItemType Directory -Force -Path $invDir | Out-Null
}

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[PAS-001] Attempt $attempt of $MaxAttempts (Halting & Purging Kandev)..." -ForegroundColor Green

    try {
        # 1. Stop all running kandev processes
        $kandevProcs = @(Get-Process -Name "kandev*" -ErrorAction SilentlyContinue)
        $killedPids = @()
        foreach ($p in $kandevProcs) {
            $killedPids += $p.Id
            Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
        }
        if ($killedPids.Count -gt 0) {
            Start-Sleep -Seconds 2
        }

        $remainingProcs = @(Get-Process -Name "kandev*" -ErrorAction SilentlyContinue)
        if ($remainingProcs.Count -gt 0) {
            throw "Failed to stop all kandev processes; remaining PIDs: $($remainingProcs.Id -join ', ')"
        }

        # 2. Uninstall Kandev via Scoop and remove bucket
        $kandevCmd = Get-Command kandev -ErrorAction SilentlyContinue
        if ($kandevCmd) {
            Write-Host "[PAS-001] Uninstalling kandev via Scoop..." -ForegroundColor Yellow
            & cmd.exe /c "scoop uninstall kandev 2>&1" | Out-Host
        }
        $buckets = (& cmd.exe /c "scoop bucket list 2>&1") -join "`n"
        if ($buckets -match "kandev") {
            Write-Host "[PAS-001] Removing Scoop bucket 'kandev'..." -ForegroundColor Yellow
            & cmd.exe /c "scoop bucket rm kandev 2>&1" | Out-Host
        }

        # 3. Delete ~/.kandev directory
        $kandevHome = Join-Path $env:USERPROFILE ".kandev"
        if (Test-Path $kandevHome) {
            Write-Host "[PAS-001] Deleting $kandevHome..." -ForegroundColor Yellow
            Remove-Item -Path $kandevHome -Recurse -Force -ErrorAction Stop
        }

        # 4. Delete repository Kandev inventory & legacy VS task artifacts
        $removedRepoFiles = @()
        $targetsToDelete = @(
            (Join-Path $repoRoot "docs\adr\0001-kandev-orchestration-pilot.md"),
            (Join-Path $invDir "kandev-localhost-receipt.json"),
            (Join-Path $invDir "kandev-localhost-report.md"),
            (Join-Path $invDir "kandev-preflight-evidence.json"),
            (Join-Path $invDir "kandev-preflight-matrix.md"),
            (Join-Path $invDir "vs005-vs006-pilot-acceptance.md"),
            (Join-Path $invDir "vs005-worktree-receipt.json"),
            (Join-Path $invDir "vs006-review-gate-receipt.json")
        )
        foreach ($vsFile in (Get-ChildItem -Path $PSScriptRoot -Filter "Invoke-VS*.ps1" -ErrorAction SilentlyContinue)) {
            $targetsToDelete += $vsFile.FullName
        }
        foreach ($waveFile in @("Invoke-Wave1.ps1", "Invoke-Wave2.ps1")) {
            $targetsToDelete += (Join-Path $PSScriptRoot $waveFile)
        }

        foreach ($f in $targetsToDelete) {
            if (Test-Path $f) {
                Remove-Item -Path $f -Force -ErrorAction Stop
                $removedRepoFiles += $f
            }
        }

        # 5. Verify port 38429 is completely closed and kandev binary is gone
        $port38429 = @(Get-NetTCPConnection -LocalPort 38429 -State Listen -ErrorAction SilentlyContinue)
        if ($port38429.Count -gt 0) {
            throw "Port 38429 is still listening after Kandev termination!"
        }
        if (Get-Command kandev -ErrorAction SilentlyContinue) {
            throw "kandev command still resolves on PATH after Scoop uninstall!"
        }
        if (Test-Path $kandevHome) {
            throw "$kandevHome still exists after deletion!"
        }

        $receipt = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            task_id = "PAS-001"
            terminated_pids = $killedPids
            kandev_processes_remaining = 0
            port_38429_listening = $false
            scoop_kandev_uninstalled = $true
            dot_kandev_deleted = (-not (Test-Path $kandevHome))
            removed_repo_artifacts = $removedRepoFiles
            attempt = $attempt
        }
        $receipt | ConvertTo-Json -Depth 5 | Set-Content -Path $receiptPath -Encoding UTF8

        $prompt = @"
Using the attached JSON receipt, write a concise Markdown verification report titled:
'# Kandev Decommission & Artifact Purge Report (PAS-001)'

Include:
1. ## Process & Port Termination (Confirm 0 kandev processes running and TCP port 38429 closed)
2. ## Package & State Directory Removal (Confirm Scoop package/bucket uninstalled and ~/.kandev deleted)
3. ## Repository Artifact Cleanup (Summarize removed Kandev docs, receipts, and legacy VS task scripts)
"@

        & python $askScript -m fast -i $receiptPath -o $reportPath --max-tokens 1536 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py (fast) failed with exit code $LASTEXITCODE"
        }
        if (-not (Test-Path $reportPath) -or (Get-Content $reportPath -Raw).Length -lt 200) {
            throw "Generated report at $reportPath is missing or too short."
        }

        Write-Host "[PAS-001] SUCCESS: Kandev completely halted, uninstalled, and purged!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[PAS-001] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[PAS-001] FAILED after $MaxAttempts attempts. Last error: $lastError"
exit 1
