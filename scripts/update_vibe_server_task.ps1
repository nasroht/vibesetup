# update_vibe_server_task.ps1
$ErrorActionPreference = "Stop"

$repoDir = Split-Path -Parent $PSScriptRoot
Copy-Item "$repoDir\templates\services\vibe-server.py" C:\Scripts\vibe-server.py -Force
Copy-Item "$repoDir\templates\services\image_admission.py" C:\Scripts\image_admission.py -Force
Copy-Item "$repoDir\templates\services\sdxl_runner.py" C:\Scripts\sdxl_runner.py -Force
Copy-Item "$repoDir\templates\services\start-vibe-server.ps1" C:\Scripts\start-vibe-server.ps1 -Force
Copy-Item "$repoDir\templates\services\run-vibe-server.ps1" C:\Scripts\run-vibe-server.ps1 -Force
Copy-Item "$repoDir\templates\services\flux-studio-pipe.py" C:\Scripts\flux-studio-pipe.py -Force

# Re-register Open WebUI functions in SQLite
python scripts/register_openwebui_actions.py

# Reconfigure VibeSetup-VibeServer-User to run the supervisor loop with infinite restart resilience
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-vibe-server.ps1"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 365)
Register-ScheduledTask -TaskName "VibeSetup-VibeServer-User" -Action $action -Settings $settings -Force

# Start task
Stop-ScheduledTask -TaskName "VibeSetup-VibeServer-User" -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Start-ScheduledTask -TaskName "VibeSetup-VibeServer-User"
Start-Sleep -Seconds 3

Write-Host "VibeSetup-VibeServer-User supervisor running." -ForegroundColor Green
Get-ScheduledTask -TaskName "VibeSetup-VibeServer-User"
