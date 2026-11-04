# register-ai-gateway-task.ps1 - Registers Standby LiteLLM Gateway to start automatically at user logon
$ErrorActionPreference = "Stop"

$taskAction = New-ScheduledTaskAction -Execute "wscript.exe" -Argument '//B //NoLogo "C:\Scripts\start-ai-gateway-hidden.vbs"' -WorkingDirectory "C:\Scripts"
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 0)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName "VibeSetup-LiteLLM-Gateway" -Action $taskAction -Trigger @($triggerLogon) -Settings $taskSettings -Principal $principal -Force
Write-Host "VibeSetup-LiteLLM-Gateway task registered successfully." -ForegroundColor Green

Start-ScheduledTask -TaskName "VibeSetup-LiteLLM-Gateway"
Write-Host "VibeSetup-LiteLLM-Gateway task started." -ForegroundColor Green
