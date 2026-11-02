<#
.SYNOPSIS
    Wave 1 Parallel Runner: Executes PAS-001 (miniwin/fast), PAS-002 (mac-llm/deep), and PAS-003 (monorepo refactor) in parallel.
#>

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$tasksDir = $PSScriptRoot
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " VIBESETUP PASEO WAVE 1: PARALLEL KANDEV PURGE, ADR & MONOREPO REFACTOR" -ForegroundColor Cyan
Write-Host "  - Lane 1 [miniwin / fast] -> PAS-001 (Halt & Purge Kandev)" -ForegroundColor Green
Write-Host "  - Lane 2 [mac-llm / deep] -> PAS-002 (ADR-0001 Paseo & Core Docs)" -ForegroundColor Cyan
Write-Host "  - Lane 3 [mesh    / code] -> PAS-003 (vibesetup.paseo & OpenCode Configs)" -ForegroundColor Magenta
Write-Host "======================================================================" -ForegroundColor Cyan

$jobLane1 = Start-Job -Name "Lane1_Miniwin_PAS001" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-PAS001.ps1")
    if ($LASTEXITCODE -ne 0) { throw "PAS-001 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobLane2 = Start-Job -Name "Lane2_Mac_PAS002" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-PAS002.ps1")
    if ($LASTEXITCODE -ne 0) { throw "PAS-002 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobLane3 = Start-Job -Name "Lane3_Refactor_PAS003" -ScriptBlock {
    param($dir)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "Invoke-PAS003.ps1")
    if ($LASTEXITCODE -ne 0) { throw "PAS-003 failed with exit code $LASTEXITCODE" }
} -ArgumentList $tasksDir

$jobs = @($jobLane1, $jobLane2, $jobLane3)
Write-Host "`nWaiting for all 3 parallel Wave 1 lanes to complete (0 cloud credits used)..." -ForegroundColor Yellow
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
    Write-Error "Paseo Wave 1 completed with one or more failed lanes."
    exit 1
}

Write-Host "`n======================================================================" -ForegroundColor Green
Write-Host " PASEO WAVE 1 COMPLETE: PAS-001, PAS-002, AND PAS-003 ALL PASSED!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Green
exit 0
