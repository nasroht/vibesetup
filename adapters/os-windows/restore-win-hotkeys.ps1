<#
.SYNOPSIS
    Restores original Windows 11 default Win+Key shortcuts.
#>
[CmdletBinding()]
param(
    [switch]$RestartExplorer = $true
)

$ErrorActionPreference = "Stop"

$explorerPolicyPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
if (Test-Path $explorerPolicyPath) {
    if (Get-ItemProperty -Path $explorerPolicyPath -Name "DisabledHotkeys" -ErrorAction SilentlyContinue) {
        Write-Host "Removing DisabledHotkeys policy..." -ForegroundColor Cyan
        Remove-ItemProperty -Path $explorerPolicyPath -Name "DisabledHotkeys" -Force -ErrorAction SilentlyContinue
    }
}

$copilotPolicyPath = "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot"
if (Test-Path $copilotPolicyPath) {
    if (Get-ItemProperty -Path $copilotPolicyPath -Name "TurnOffWindowsCopilot" -ErrorAction SilentlyContinue) {
        Write-Host "Restoring Windows Copilot..." -ForegroundColor Cyan
        Remove-ItemProperty -Path $copilotPolicyPath -Name "TurnOffWindowsCopilot" -Force -ErrorAction SilentlyContinue
    }
}

if ($RestartExplorer) {
    Write-Host "Restarting Windows Explorer..." -ForegroundColor Yellow
    Stop-Process -Name explorer -Force
    Start-Sleep -Seconds 1
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer.exe
    }
}

Write-Host "Windows default shortcuts restored successfully!" -ForegroundColor Green
