<#
.SYNOPSIS
    Wave 1 Parallel Runner: Executes VS-001 (Mac/deep), VS-002+VS-003 (miniwin/fast), and VS-007 (Cloud/argon) simultaneously.

.DESCRIPTION
    Dispatches 3 non-contending compute lanes in parallel PowerShell background jobs:
      - Lane 1 (mac-llm M2 Pro / deep):   Invoke-VS001.ps1 (ADR-0001 Authoring)
      - Lane 2 (miniwin RTX 5080 / fast): Invoke-VS002.ps1 -> Invoke-VS003.ps1 (Topology Inventory + Preflight)
      - Lane 3 (Cloud Gemini 4 / argon):  Invoke-VS007.ps1 (Monorepo Architecture & ADR-0002)
#>

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$tasksDir = $PSScriptRoot
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " VIBESETUP WAVE 1: PARALLEL MULTI-HOST & CLOUD EXECUTION" -ForegroundColor Cyan
Write-Host "  - Lane 1 [mac-llm / deep]  -> VS-001 (ADR-0001)" -ForegroundColor Cyan
Write-Host "  - Lane 2 [miniwin / fast]  -> VS-002 (Inventory) + VS-003 (Preflight)" -ForegroundColor Green
Write-Host "  - Lane 3 [Cloud   / argon] -> VS-007 (Monorepo Packaging & ADR-0002)" -ForegroundColor Magenta
Write-Host "======================================================================" -ForegroundColor Cyan

$jobLane1 = Start-Job -Name "Lane1_Mac_VS001" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-VS001.ps1")
    if ($LASTEXITCODE -ne 0) { throw "VS-001 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobLane2 = Start-Job -Name "Lane2_Miniwin_VS002_VS003" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-VS002.ps1")
    if ($LASTEXITCODE -ne 0) { throw "VS-002 failed with exit code $LASTEXITCODE" }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-VS003.ps1")
    if ($LASTEXITCODE -ne 0) { throw "VS-003 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobLane3 = Start-Job -Name "Lane3_Argon_VS007" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-VS007.ps1")
    if ($LASTEXITCODE -ne 0) { throw "VS-007 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobs = @($jobLane1, $jobLane2, $jobLane3)
Write-Host "`nWaiting for all 3 parallel compute lanes to complete (0 cloud tokens used while waiting)..." -ForegroundColor Yellow
Wait-Job -Job $jobs | Out-Null

$failed = $false
foreach ($j in $jobs) {
    Write-Host "`n--- Output from $($j.Name) [$($j.State)] ---" -ForegroundColor Cyan
    Receive-Job -Job $j -ErrorAction Continue
    if ($j.State -ne "Completed") {
        $failed = $true
        Write-Warning "Lane $($j.Name) finished with state: $($j.State)"
    }
    Remove-Job -Job $j -Force
}

if ($failed) {
    Write-Error "Wave 1 completed with one or more failed lanes. Inspect output above."
    exit 1
}

Write-Host "`n======================================================================" -ForegroundColor Green
Write-Host " WAVE 1 COMPLETE: ALL 3 PARALLEL LANES (VS-001, VS-002, VS-003, VS-007) PASSED!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Green
exit 0
