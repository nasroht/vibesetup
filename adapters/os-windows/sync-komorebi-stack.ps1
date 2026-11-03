# Deploy komorebi configs via stream writing
$whkdSrc = "templates\configs\komorebi\whkdrc"
$whkdDst = "$HOME\.config\komorebi\whkdrc"

$komoSrc = "templates\configs\komorebi\komorebi.json"
$komoDst = "$HOME\.config\komorebi\komorebi.json"

Stop-Process -Name whkd -Force -ErrorAction SilentlyContinue
Stop-Process -Name komorebi -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

[System.IO.File]::WriteAllText($whkdDst, [System.IO.File]::ReadAllText($whkdSrc))
[System.IO.File]::WriteAllText($komoDst, [System.IO.File]::ReadAllText($komoSrc))

Start-Sleep -Milliseconds 200

# Relaunch Komorebi & WHKD
Start-Process "C:\Program Files\komorebi\bin\komorebi.exe" -ArgumentList "--config", $komoDst -WindowStyle Hidden
Start-Process "C:\Program Files\whkd\bin\whkd.exe" -ArgumentList "--config", $whkdDst -WindowStyle Hidden

Write-Host "Successfully updated configs and restarted Komorebi + WHKD!" -ForegroundColor Green
