# run-vibe-server.ps1 - Resilient Background Service Runner for vibe-server
$ErrorActionPreference = "Continue"

$port = 8801
$py = (Get-Command python.exe -ErrorAction SilentlyContinue).Source
if (-not $py -or -not (Test-Path $py)) {
    foreach ($u in @($env:USERNAME, "nasroht")) {
        $candidate = "C:\Users\$u\scoop\apps\python\current\python.exe"
        if (Test-Path $candidate) {
            $py = $candidate
            break
        }
    }
}
$serverScript = "C:\Scripts\vibe-server.py"
$logFile = "C:\Scripts\vibe-server.log"

# A port conflict must fail closed; never kill an unrelated listener.

# Rotate log file if larger than 20MB
if ((Test-Path $logFile) -and ((Get-Item $logFile).Length -gt 20MB)) {
    $oldLog = "C:\Scripts\vibe-server.old.log"
    Move-Item -Path $logFile -Destination $oldLog -Force -ErrorAction SilentlyContinue
}

$stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
"[$stamp] Starting vibe-server supervisor watchdog loop on port $port..." | Out-File -FilePath $logFile -Append -Encoding utf8

while ($true) {
    if (Test-Path "$PSScriptRoot\vibe-image.maintenance") {
        Start-Sleep -Seconds 2
        continue
    }
    Start-Sleep -Milliseconds 500

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] Launching vibe-server on loopback and Tailscale IPv4 port $port..." | Out-File -FilePath $logFile -Append -Encoding utf8

    & $py $serverScript $port 2>&1 | Out-File -FilePath $logFile -Append -Encoding utf8
    $exitCode = $LASTEXITCODE

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] vibe-server exited with code $exitCode. Restarting in 2 seconds..." | Out-File -FilePath $logFile -Append -Encoding utf8
    Start-Sleep -Seconds 2
}
