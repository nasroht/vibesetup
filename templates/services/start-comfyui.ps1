<#
.SYNOPSIS
    Manages the ComfyUI service and GPU lifecycle.
.PARAMETER Stop
    Stops any running ComfyUI process.
.PARAMETER Foreground
    Runs ComfyUI in the active console.
.PARAMETER Status
    Checks if ComfyUI is running and responds to HTTP requests.
#>

param(
    [switch]$Stop,
    [switch]$Foreground,
    [switch]$Status
)

$comfyDir = "D:\ComfyUI"
$py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
$logFile = "C:\Scripts\comfyui.log"
$errFile = "C:\Scripts\comfyui.err.log"

if ($Stop) {
    Write-Host "Stopping ComfyUI..." -ForegroundColor Yellow
    Get-CimInstance Win32_Process | Where-Object { 
        $_.CommandLine -like "*D:\ComfyUI\main.py*"
    } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Write-Host "ComfyUI stopped." -ForegroundColor Green
    return
}

if ($Status) {
    $proc = Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like "*D:\ComfyUI\main.py*" }
    if ($proc) {
        Write-Host "ComfyUI is RUNNING (PID: $($proc[0].ProcessId)) on http://127.0.0.1:8188" -ForegroundColor Green
        try {
            $res = Invoke-RestMethod -Uri "http://127.0.0.1:8188/system_stats" -TimeoutSec 3 -ErrorAction Stop
            Write-Host "System Stats: $($res.devices.name) - VRAM Free: $([math]::Round($res.devices.vram_free[0] / 1GB, 2)) GB" -ForegroundColor Cyan
        } catch {
            Write-Host "Server process active, waiting for HTTP readiness..." -ForegroundColor Yellow
        }
    } else {
        Write-Host "ComfyUI is NOT running." -ForegroundColor Red
    }
    return
}

# This gate runs before the legacy start path can stop an existing process or
# start a new GPU loader. Status/Stop remain available for safe administration.
& $py (Join-Path $PSScriptRoot 'image_admission.py') --entrypoint 'ComfyUI start-comfyui.ps1' --preempt-llms
if ($LASTEXITCODE -ne 0) {
    throw 'ComfyUI start blocked: coordinated image/guard admission is not accepted.'
}

# Stop any older instance
Get-CimInstance Win32_Process | Where-Object { 
    $_.CommandLine -like "*D:\ComfyUI\main.py*"
} | ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
}

if ($Foreground) {
    Write-Host "Starting ComfyUI in foreground on http://127.0.0.1:8188 ..." -ForegroundColor Cyan
    Set-Location $comfyDir
    & $py main.py --listen 0.0.0.0 --port 8188 --enable-cors-header --fast-disk
} else {
    Write-Host "Starting ComfyUI in background on http://127.0.0.1:8188 ..." -ForegroundColor Cyan
    Start-Process -FilePath $py -ArgumentList "main.py --listen 0.0.0.0 --port 8188 --enable-cors-header --fast-disk" -WorkingDirectory $comfyDir -WindowStyle Hidden -RedirectStandardOutput $logFile -RedirectStandardError $errFile
    Write-Host "ComfyUI started in background. Access UI at http://127.0.0.1:8188" -ForegroundColor Green
    Write-Host "Log file: $logFile" -ForegroundColor DarkGray
}
