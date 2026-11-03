# Deploy komorebi configs via stream writing and restart stack cleanly
$configDir = "$HOME\.config\komorebi"
if (-not (Test-Path $configDir)) { New-Item -ItemType Directory -Path $configDir -Force | Out-Null }

$ahkSrc = "templates\configs\komorebi\komorebi.ahk"
$ahkDst = "$configDir\komorebi.ahk"

$komoSrc = "templates\configs\komorebi\komorebi.json"
$komoDst = "$configDir\komorebi.json"

$restSrc = "templates\configs\komorebi\restore_all.ps1"
$restDst = "$configDir\restore_all.ps1"

if (Test-Path $ahkSrc) { [System.IO.File]::WriteAllText($ahkDst, [System.IO.File]::ReadAllText($ahkSrc)) }
[System.IO.File]::WriteAllText($komoDst, [System.IO.File]::ReadAllText($komoSrc))
if (Test-Path $restSrc) { [System.IO.File]::WriteAllText($restDst, [System.IO.File]::ReadAllText($restSrc)) }

# Relaunch Komorebi & AutoHotkey stack via interactive Scheduled Task or launch_workspaces.vbs
try {
    schtasks /run /tn "VibeSetup-Launch-WM" 2>$null
} catch {
    Start-Process "wscript.exe" "$HOME\launch_workspaces.vbs"
}
Start-Sleep -Seconds 3

$procs = Get-Process | Where-Object { $_.ProcessName -match "komorebi|AutoHotkey" } | Select-Object Id, ProcessName
Write-Host "Successfully updated configs and restarted Komorebi + AHK v2 stack!" -ForegroundColor Green
$procs | Format-Table
