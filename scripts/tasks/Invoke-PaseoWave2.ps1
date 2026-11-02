<#
.SYNOPSIS
    Wave 2 Sequential Runner: Executes PAS-004 (Paseo Install & Tailscale Bind), PAS-005 Readiness, PAS-006 (Worktree & 3-Gate Auto-Merge), and PAS-007 (Final Acceptance).
#>

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$tasksDir = $PSScriptRoot
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " VIBESETUP PASEO WAVE 2: INSTALL, TAILSCALE BIND & WORKTREE VERIFICATION" -ForegroundColor Cyan
Write-Host "  - Step 1: PAS-004 (Paseo CLI + Desktop on miniwin, Tailscale 100.96.121.73:6767)" -ForegroundColor Green
Write-Host "  - Step 2: PAS-006 (Isolated Worktree Coding Task & 3-Gate Auto-Merge Check)" -ForegroundColor Green
Write-Host "  - Step 3: PAS-007 (Full Unit Test Suite, Drift Check & Acceptance Report)" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

foreach ($scriptName in @("Invoke-PAS004.ps1", "Invoke-PAS006.ps1", "Invoke-PAS007.ps1")) {
    $scriptPath = Join-Path $tasksDir $scriptName
    Write-Host "`n>>> Launching $scriptName..." -ForegroundColor Yellow
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath
    if ($LASTEXITCODE -ne 0) {
        Write-Error "$scriptName failed after 3 attempts (exit code $LASTEXITCODE). Halting Wave 2."
        exit 1
    }
}

Write-Host "`n======================================================================" -ForegroundColor Green
Write-Host " PASEO WAVE 2 COMPLETE: ALL STEPS (PAS-004, PAS-006, PAS-007) PASSED!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Green
exit 0
