<#
.SYNOPSIS
    Starts and manages the vibe-img Mobile Gateway Daemon on miniwin.
.DESCRIPTION
    Exposes FLUX.2 Klein image generation over Tailscale (port 8800) for iOS Shortcuts,
    Android, and mobile Web clients.
.PARAMETER Background
    Runs the server hidden in the background.
.PARAMETER AutoStart
    Configures the server to start automatically on login via the user Startup folder.
.PARAMETER RemoveAutoStart
    Removes the startup link.
.PARAMETER Stop
    Stops any running vibe-server process.
#>

[CmdletBinding()]
param(
    [switch]$Background,
    [switch]$AutoStart,
    [switch]$RemoveAutoStart,
    [switch]$Stop,
    [int]$Port = 8800
)

$ServerScript = "C:\Scripts\vibe-server.py"
$startupFolder = [Environment]::GetFolderPath('Startup')
$shortcutPath = Join-Path $startupFolder "VibeImgGateway.lnk"

if ($Stop) {
    Write-Host "Stopping any running vibe-server instances..." -ForegroundColor Yellow
    Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*vibe-server.py*" } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force
        Write-Host "Killed PID $($_.ProcessId)" -ForegroundColor Green
    }
    return
}

if ($AutoStart) {
    Write-Host "Configuring user startup shortcut..." -ForegroundColor Yellow
    $py = (Get-Command python.exe).Source
    $wsh = New-Object -ComObject WScript.Shell
    $shortcut = $wsh.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $py
    $shortcut.Arguments = "`"$ServerScript`""
    $shortcut.WindowStyle = 7 # Minimized
    $shortcut.Save()
    Write-Host "Auto-start enabled: '$shortcutPath'" -ForegroundColor Green
    return
}

if ($RemoveAutoStart) {
    if (Test-Path $shortcutPath) {
        Remove-Item $shortcutPath -Force
        Write-Host "Removed auto-start shortcut." -ForegroundColor Green
    } else {
        Write-Host "No auto-start shortcut found." -ForegroundColor Yellow
    }
    return
}

if ($Background) {
    Write-Host "Starting vibe-server in background on port $Port..." -ForegroundColor Cyan
    $pyw = "$HOME\scoop\apps\python\current\pythonw.exe"
    if (-not (Test-Path $pyw)) {
        $pyw = (Get-Command pythonw.exe -ErrorAction SilentlyContinue).Source
    }
    if (-not $pyw -or -not (Test-Path $pyw)) {
        $pyw = (Get-Command python.exe).Source
    }
    Start-Process -FilePath $pyw -ArgumentList "`"$ServerScript`"" -WindowStyle Hidden
    Write-Host "vibe-server started in background. Access at http://100.92.178.17:$Port" -ForegroundColor Green
    return
}

# Default: Run in foreground
Write-Host "Starting vibe-server in foreground (Ctrl+C to stop)..." -ForegroundColor Cyan
& python.exe $ServerScript
