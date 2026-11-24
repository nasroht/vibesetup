#Requires -RunAsAdministrator
# register-keyboard-guard-task.ps1 - Immediately repairs Welcome/Lock screen keyboard layout
# and registers VibeSetup-Keyboard-Guard (NT AUTHORITY\SYSTEM) at startup and after Windows Updates.
$ErrorActionPreference = "Stop"

$GuardScript = "C:\Scripts\fix-keyboard-and-accessibility.ps1"
if (-not (Test-Path -LiteralPath $GuardScript)) {
    throw "Required keyboard guard script not found at $GuardScript. Run 'python scripts/render_configs.py --deploy' first."
}

$SystemPowerShell = "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe"
if (-not (Test-Path -LiteralPath $SystemPowerShell)) {
    throw "System Windows PowerShell 5.1 not found at $SystemPowerShell."
}

Write-Host "1/3 Applying user + Welcome/Lock screen keyboard repair (and reloading LogonUI if drifted)..."
& $GuardScript -ApplySystem -RestartLogonUI
if ($LASTEXITCODE -ne 0) {
    throw "Keyboard guard repair exited with code $LASTEXITCODE."
}

Write-Host "2/3 Registering VibeSetup-Keyboard-Guard scheduled task (NT AUTHORITY\SYSTEM)..."
$taskAction = New-ScheduledTaskAction `
    -Execute $SystemPowerShell `
    -Argument '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Scripts\fix-keyboard-and-accessibility.ps1" -SystemOnly -RestartLogonUI' `
    -WorkingDirectory "C:\Scripts"

$startupTrigger = New-ScheduledTaskTrigger -AtStartup

$eventTriggerClass = Get-CimClass -Namespace "Root/Microsoft/Windows/TaskScheduler" -ClassName "MSFT_TaskEventTrigger"
$wuEventTrigger = New-CimInstance -CimClass $eventTriggerClass -ClientOnly
$wuEventTrigger.Enabled = $true
$wuEventTrigger.Subscription = '<QueryList><Query Id="0" Path="System"><Select Path="System">*[System[Provider[@Name=''Microsoft-Windows-WindowsUpdateClient''] and EventID=19]]</Select></Query></QueryList>'

$taskSettings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

$principal = New-ScheduledTaskPrincipal `
    -UserId "NT AUTHORITY\SYSTEM" `
    -LogonType ServiceAccount `
    -RunLevel Highest

Register-ScheduledTask `
    -TaskName "VibeSetup-Keyboard-Guard" `
    -Action $taskAction `
    -Trigger @($startupTrigger, $wuEventTrigger) `
    -Settings $taskSettings `
    -Principal $principal `
    -Description "Self-heals Norwegian (00000414) Welcome/Lock screen keyboard layout in HKEY_USERS\.DEFAULT at boot and after Windows Updates." `
    -Force | Out-Null

Write-Host "VibeSetup-Keyboard-Guard task registered successfully." -ForegroundColor Green

Write-Host "3/3 Verifying zero remaining HKCU and HKU\.DEFAULT keyboard drift..."
& $GuardScript -CheckOnly
if ($LASTEXITCODE -ne 0) {
    throw "Post-registration keyboard audit failed with exit code $LASTEXITCODE."
}

Write-Host "Keyboard guard verified: 0 drift in HKCU and HKU\.DEFAULT." -ForegroundColor Green
