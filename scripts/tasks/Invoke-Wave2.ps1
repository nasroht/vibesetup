<#
.SYNOPSIS
    Wave 2 Sequential Runner: Executes VS-004 (Kandev Localhost Install), VS-005 (Worktree Pilot), and VS-006 (Review Gate).

.DESCRIPTION
    Runs the dependent Kandev pilot steps in sequence on miniwin:
      1. Invoke-VS004.ps1 (Lock ~/.kandev/config.yaml to 127.0.0.1:38429, Scoop install kandev, verify loopback)
      2. Invoke-VS005.ps1 (Create isolated Git worktree, run vibe-fast coding task, verify unit tests & isolation)
      3. Invoke-VS006.ps1 (Enforce KandevReviewGate human approval gate, clean up disposable worktree, write report)
#>

[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$tasksDir = $PSScriptRoot
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " VIBESETUP WAVE 2: SEQUENTIAL KANDEV LOCALHOST PILOT & WORKTREE GATE" -ForegroundColor Cyan
Write-Host "  - Step 1: VS-004 (Kandev Localhost 127.0.0.1:38429 Install & Verify)" -ForegroundColor Green
Write-Host "  - Step 2: VS-005 (Isolated Git Worktree Coding Task via vibe-fast)" -ForegroundColor Green
Write-Host "  - Step 3: VS-006 (Mandatory Human Review Gate & Worktree Cleanup)" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan

foreach ($scriptName in @("Invoke-VS004.ps1", "Invoke-VS005.ps1", "Invoke-VS006.ps1")) {
    $scriptPath = Join-Path $tasksDir $scriptName
    Write-Host "`n>>> Launching $scriptName..." -ForegroundColor Yellow
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath
    if ($LASTEXITCODE -ne 0) {
        Write-Error "$scriptName failed after 3 attempts (exit code $LASTEXITCODE). Halting Wave 2."
        exit 1
    }
}

Write-Host "`n======================================================================" -ForegroundColor Green
Write-Host " WAVE 2 COMPLETE: ALL KANDEV PILOT STEPS (VS-004, VS-005, VS-006) PASSED!" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Green
exit 0
