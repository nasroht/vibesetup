# Deploy komorebi configs via stream writing and restart stack cleanly
$whkdSrc = "templates\configs\komorebi\whkdrc"
$whkdDst = "$HOME\.config\komorebi\whkdrc"

$komoSrc = "templates\configs\komorebi\komorebi.json"
$komoDst = "$HOME\.config\komorebi\komorebi.json"

[System.IO.File]::WriteAllText($whkdDst, [System.IO.File]::ReadAllText($whkdSrc))
[System.IO.File]::WriteAllText($komoDst, [System.IO.File]::ReadAllText($komoSrc))

# Relaunch Komorebi & WHKD stack via launch_workspaces.vbs
Start-Process "wscript.exe" "$HOME\launch_workspaces.vbs"
Start-Sleep -Seconds 2

$procs = Get-Process | Where-Object { $_.ProcessName -match "komorebi|whkd" } | Select-Object Id, ProcessName
Write-Host "Successfully updated configs and restarted Komorebi + WHKD stack!" -ForegroundColor Green
$procs | Format-Table
