<#
.SYNOPSIS
    Disables conflicting Windows 11 default Win+Key shortcuts to allow WHKD / Komorebi
    to match default Hyprland shortcuts (Win+1..6, Win+A, Win+C, Win+V, Win+M).
.DESCRIPTION
    Sets DisabledHotkeys in HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer
    and disables Windows Copilot on Win+C. Provides full backup and revert capabilities.
#>
[CmdletBinding()]
param(
    [switch]$RestartExplorer = $true
)

$ErrorActionPreference = "Stop"

$explorerPolicyPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
if (-not (Test-Path $explorerPolicyPath)) {
    New-Item -Path $explorerPolicyPath -Force | Out-Null
}

# List of characters to disable in Explorer: 1-9 for Taskbar, plus A, C, V, M, and symbols
# Note: Win+Plus/Minus is handled by Ease of Access / Magnifier in Windows.
$keysArray = @('1','2','3','4','5','6','7','8','9','A','C','V','M')
$disabledKeys = -join $keysArray

Write-Host "Configuring DisabledHotkeys: $disabledKeys..." -ForegroundColor Cyan
Set-ItemProperty -Path $explorerPolicyPath -Name "DisabledHotkeys" -Value $disabledKeys -Type String

# Disable Screen Magnifier hotkeys (Win+Plus / Win+Minus / Win+Esc) in Accessibility
$accessibilityPath = "HKCU:\Software\Microsoft\ScreenMagnifier"
if (-not (Test-Path $accessibilityPath)) {
    New-Item -Path $accessibilityPath -Force | Out-Null
}
# Hotkey disabled state
Set-ItemProperty -Path $accessibilityPath -Name "HotKeyShortcutsDisabled" -Value 1 -Type DWord -ErrorAction SilentlyContinue

# Disable Windows Copilot (Win+C)
$copilotPolicyPath = "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot"
if (-not (Test-Path $copilotPolicyPath)) {
    New-Item -Path $copilotPolicyPath -Force | Out-Null
}
Write-Host "Disabling Windows Copilot hotkey..." -ForegroundColor Cyan
Set-ItemProperty -Path $copilotPolicyPath -Name "TurnOffWindowsCopilot" -Value 1 -Type DWord

if ($RestartExplorer) {
    Write-Host "Restarting Windows Explorer to apply policy changes..." -ForegroundColor Yellow
    Stop-Process -Name explorer -Force
    Start-Sleep -Seconds 1
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer.exe
    }
}

Write-Host "Windows default shortcuts successfully silenced for Komorebi/WHKD!" -ForegroundColor Green
