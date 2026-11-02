# register-open-webui-task.ps1 - Registers Open WebUI to start automatically at machine BOOT (SYSTEM account)
$ErrorActionPreference = "Stop"

$taskAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
$triggerBoot = New-ScheduledTaskTrigger -AtStartup
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask -TaskName "VibeSetup-OpenWebUI-Boot" -Action $taskAction -Trigger @($triggerBoot) -Settings $taskSettings -Principal $principal -Force
Write-Host "VibeSetup-OpenWebUI-Boot task registered successfully." -ForegroundColor Green

Start-ScheduledTask -TaskName "VibeSetup-OpenWebUI-Boot"
Write-Host "VibeSetup-OpenWebUI-Boot task started." -ForegroundColor Green
