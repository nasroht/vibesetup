# run-open-webui.ps1 - Resilient Background Service Runner for Open WebUI
$ErrorActionPreference = "Continue"

$env:PORT = "8080"
$env:HOST = "0.0.0.0"
$env:WEBUI_AUTH = "False"
$env:ENABLE_OLLAMA_API = "False"
$env:OPENAI_API_BASE_URL = "http://mac-llm:4000/v1"
$env:OPENAI_API_KEY = "litellm-local"

# Data persistence directory (ensures SYSTEM service account and user access)
$dataDir = "D:\AI-Models\open-webui-data"
if (-not (Test-Path $dataDir)) {
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
}
$env:DATA_DIR = $dataDir

# Secret Key persistence
$secretKeyFile = Join-Path $dataDir "webui_secret_key.txt"
if (Test-Path $secretKeyFile) {
    $env:WEBUI_SECRET_KEY = (Get-Content $secretKeyFile -Raw).Trim()
} else {
    $newKey = [System.Guid]::NewGuid().ToString("N") + [System.Guid]::NewGuid().ToString("N")
    Set-Content -Path $secretKeyFile -Value $newKey -Force
    $env:WEBUI_SECRET_KEY = $newKey
}

# Web Search (Tavily integration)
$env:ENABLE_RAG_WEB_SEARCH = "True"
$env:RAG_WEB_SEARCH_ENGINE = "tavily"
$env:RAG_WEB_SEARCH_RESULT_NUM = "5"

# Auto-load TAVILY_API_KEY if available in secrets.env
if (-not $env:TAVILY_API_KEY) {
    $secretsFile = "$HOME\.config\vibesetup\secrets.env"
    if (Test-Path $secretsFile) {
        $line = Get-Content $secretsFile | Where-Object { $_ -match "^export TAVILY_API_KEY=(.*)" }
        if ($line) {
            $env:TAVILY_API_KEY = ($line -replace "^export TAVILY_API_KEY=", "").Trim("'`"")
        }
    }
}

# Image generation via vibe-image (FLUX.2 Klein on RTX 5080)
$env:ENABLE_IMAGE_GENERATION = "True"
$env:IMAGE_GENERATION_ENGINE = "openai"
$env:IMAGE_GENERATION_API_BASE_URL = "http://localhost:8801/v1"
$env:IMAGE_SIZE = "1920x1080"

# Set working directory to dataDir so temp/cache files land cleanly on D:
Set-Location -Path $dataDir

# Python virtual environment binary
$openWebuiExe = "D:\AI-Models\open-webui-env\Scripts\open-webui.exe"
if (-not (Test-Path $openWebuiExe)) {
    Write-Error "[open-webui] Executable not found at '$openWebuiExe'"
    exit 1
}

$logFile = "C:\Scripts\open-webui.log"

function Cleanup-Port8080 {
    $conns = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue
    foreach ($conn in $conns) {
        if ($conn.OwningProcess -and $conn.OwningProcess -ne $PID) {
            $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
            "[$stamp] Freeing port 8080 from orphaned process $($conn.OwningProcess)..." | Out-File -FilePath $logFile -Append -Encoding utf8
            Stop-Process -Id $conn.OwningProcess -Force -ErrorAction SilentlyContinue
        }
    }
}

# Rotate log file if larger than 20MB
if ((Test-Path $logFile) -and ((Get-Item $logFile).Length -gt 20MB)) {
    $oldLog = "C:\Scripts\open-webui.old.log"
    Move-Item -Path $logFile -Destination $oldLog -Force -ErrorAction SilentlyContinue
}

$stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
"[$stamp] Starting Open WebUI supervisor watchdog loop..." | Out-File -FilePath $logFile -Append -Encoding utf8

# Immortal watchdog loop: auto-recovers from crashes and restarts server
while ($true) {
    Cleanup-Port8080
    Start-Sleep -Milliseconds 500

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] Launching Open WebUI on http://0.0.0.0:8080..." | Out-File -FilePath $logFile -Append -Encoding utf8

    & $openWebuiExe serve --host 0.0.0.0 --port 8080 2>&1 | Out-File -FilePath $logFile -Append -Encoding utf8
    $exitCode = $LASTEXITCODE

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] Open WebUI exited with code $exitCode. Restarting automatically in 3 seconds..." | Out-File -FilePath $logFile -Append -Encoding utf8
    Start-Sleep -Seconds 3
}
