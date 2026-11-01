# update_task_robust.ps1
$ErrorActionPreference = "Stop"

$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 365)
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask -TaskName "VibeSetup-OpenWebUI-Boot" -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null

# Retire the former per-user task so it cannot launch a second watchdog.
$duplicate = Get-ScheduledTask -TaskName "VibeSetup-OpenWebUI-User" -ErrorAction SilentlyContinue
if ($duplicate) {
    Unregister-ScheduledTask -TaskName "VibeSetup-OpenWebUI-User" -Confirm:$false
    Write-Host "Removed duplicate VibeSetup-OpenWebUI-User task." -ForegroundColor Yellow
}

Write-Host "VibeSetup-OpenWebUI-Boot registered as the sole SYSTEM startup task." -ForegroundColor Green
