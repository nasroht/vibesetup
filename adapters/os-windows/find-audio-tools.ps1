# Locate EarTrumpet and SoundSwitch binaries
Write-Host "--- Checking EarTrumpet ---"
$etProc = Get-Process EarTrumpet -ErrorAction SilentlyContinue
if ($etProc) {
    Write-Host "EarTrumpet is running: $($etProc.Path)"
} else {
    Write-Host "EarTrumpet is NOT currently running in background."
}

Write-Host "--- Checking SoundSwitch ---"
$ssProc = Get-Process SoundSwitch -ErrorAction SilentlyContinue
if ($ssProc) {
    Write-Host "SoundSwitch is running: $($ssProc.Path)"
} else {
    Write-Host "SoundSwitch is NOT currently running in background."
}

$searchDirs = @($env:LOCALAPPDATA, $env:ProgramFiles, ${env:ProgramFiles(x86)})
foreach ($d in $searchDirs) {
    if ($d -and (Test-Path $d)) {
        Get-ChildItem -Path $d -Filter "*SoundSwitch*.exe" -Recurse -Depth 4 -ErrorAction SilentlyContinue | ForEach-Object {
            Write-Host "Found SoundSwitch binary: $($_.FullName)"
        }
    }
}
