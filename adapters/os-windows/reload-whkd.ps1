# Reload WHKD with fresh whkdrc
$ErrorActionPreference = "SilentlyContinue"
Get-Process whkd | Stop-Process -Force
Start-Sleep -Milliseconds 400

$src = "templates\configs\komorebi\whkdrc"
$dst = "$HOME\.config\komorebi\whkdrc"

Copy-Item $src $dst -Force

Start-Process "C:\Program Files\whkd\bin\whkd.exe" -ArgumentList "--config", $dst -WindowStyle Hidden
Write-Host "WHKD successfully restarted with updated whkdrc!" -ForegroundColor Green
