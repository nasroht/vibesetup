<#
.SYNOPSIS
    Manages the Open WebUI background service.
.DESCRIPTION
    Runs Open WebUI decoupled from the active shell session and manages user startup persistence.
.PARAMETER Stop
    Stops any running Open WebUI process.
.PARAMETER AutoStart
    Creates a shortcut in the user's Startup folder.
#>

param(
    [switch]$Stop,
    [switch]$AutoStart
)

$startupFolder = [Environment]::GetFolderPath('Startup')
$shortcutPath = Join-Path $startupFolder "OpenWebUI.lnk"

if ($Stop) {
    Write-Host "Stopping Open WebUI..." -ForegroundColor Yellow
    Get-CimInstance Win32_Process | Where-Object { 
        $_.CommandLine -like "*open-webui*" -or 
        $_.CommandLine -like "*run-open-webui*" -or 
        $_.CommandLine -like "*open_webui*" 
    } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    return
}

if ($AutoStart) {
    $wsh = New-Object -ComObject WScript.Shell
    $shortcut = $wsh.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = "powershell.exe"
    $shortcut.Arguments = "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
    $shortcut.WindowStyle = 7
    $shortcut.Save()
    Write-Host "User startup shortcut created at: '$shortcutPath'" -ForegroundColor Green
}

# Start decoupled via WScript.Shell
$wsh = New-Object -ComObject WScript.Shell
$wsh.Run("powershell.exe -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1", 0, $false)
Write-Host "Open WebUI started in detached background process." -ForegroundColor Green
