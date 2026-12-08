# register-lmstudio-server-task.ps1 - Registers LM Studio local server to start automatically & silently at user logon
$ErrorActionPreference = "Stop"

$taskAction = New-ScheduledTaskAction -Execute "wscript.exe" -Argument '//B //NoLogo "C:\Scripts\start-lmstudio-server-hidden.vbs"' -WorkingDirectory "C:\Scripts"
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 0)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName "VibeSetup-LMStudio-Server" -Action $taskAction -Trigger @($triggerLogon) -Settings $taskSettings -Principal $principal -Force
Write-Host "VibeSetup-LMStudio-Server task registered successfully." -ForegroundColor Green
