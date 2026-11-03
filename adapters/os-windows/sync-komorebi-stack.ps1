# Deploy komorebi configs via stream writing and restart stack cleanly
$configDir = "$HOME\.config\komorebi"
if (-not (Test-Path $configDir)) { New-Item -ItemType Directory -Path $configDir -Force | Out-Null }

$whkdSrc = "templates\configs\komorebi\whkdrc"
$whkdDst = "$configDir\whkdrc"

$komoSrc = "templates\configs\komorebi\komorebi.json"
$komoDst = "$configDir\komorebi.json"

$barSrc = "templates\configs\komorebi\komorebi.bar.json"
$barDst = "$configDir\komorebi.bar.json"

$restSrc = "templates\configs\komorebi\restore_all.ps1"
$restDst = "$configDir\restore_all.ps1"

[System.IO.File]::WriteAllText($whkdDst, [System.IO.File]::ReadAllText($whkdSrc))
[System.IO.File]::WriteAllText($komoDst, [System.IO.File]::ReadAllText($komoSrc))
if (Test-Path $barSrc) { [System.IO.File]::WriteAllText($barDst, [System.IO.File]::ReadAllText($barSrc)) }
if (Test-Path $restSrc) { [System.IO.File]::WriteAllText($restDst, [System.IO.File]::ReadAllText($restSrc)) }

# Relaunch Komorebi & WHKD stack via interactive Scheduled Task or launch_workspaces.vbs
try {
    schtasks /run /tn "VibeSetup-Launch-WM" 2>$null
} catch {
    Start-Process "wscript.exe" "$HOME\launch_workspaces.vbs"
}
Start-Sleep -Seconds 3

$procs = Get-Process | Where-Object { $_.ProcessName -match "komorebi|whkd" } | Select-Object Id, ProcessName
Write-Host "Successfully updated configs and restarted Komorebi + WHKD stack!" -ForegroundColor Green
$procs | Format-Table
