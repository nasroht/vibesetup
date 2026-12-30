# run-open-webui.ps1 - Resilient Background Service Runner for Open WebUI
$ErrorActionPreference = "Continue"

$env:PORT = "8080"
$env:HOST = "0.0.0.0"
$env:ENABLE_OLLAMA_API = "False"
$env:OPENAI_API_BASE_URL = "http://100.96.121.73:4000/v1"
$env:OPENAI_API_KEY = ([IO.File]::ReadAllText((Join-Path $HOME '.config/vibesetup/litellm.key'))).Trim()

# Data persistence directory (ensures SYSTEM service account and user access)
$dataDir = "D:\AI-Models\open-webui-data"
if (-not (Test-Path $dataDir)) {
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
}
$env:DATA_DIR = $dataDir

# --- Authentication ---------------------------------------------------------
# Per-person accounts are the intended mode: auth ON, public signup OFF, new
# accounts start "pending" until the admin approves them.
# Safety: an install created in no-auth mode owns a passwordless default admin
# and would be locked out. Auth therefore turns on only after
# scripts\Enable-OpenWebUIAuth.ps1 has given that admin credentials and written
# the flag file below. Fresh installs (no webui.db yet) start with auth ON.
$authFlag = Join-Path $dataDir 'auth-enabled.flag'
$freshInstall = -not (Test-Path (Join-Path $dataDir 'webui.db'))
if ($freshInstall -or (Test-Path $authFlag)) {
    $env:WEBUI_AUTH = "True"
    $env:ENABLE_SIGNUP = "False"
    $env:DEFAULT_USER_ROLE = "pending"
} else {
    $env:WEBUI_AUTH = "False"
    Write-Warning "Open WebUI is running WITHOUT authentication. Run scripts\Enable-OpenWebUIAuth.ps1."
}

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

function Write-RunnerLog ($Message) {
    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] $Message" | Out-File -FilePath $logFile -Append -Encoding utf8
}

# A named mutex prevents boot, logon, and manual launch paths from creating
# competing watchdog loops. A duplicate exits without touching the listener.
$runnerMutex = [System.Threading.Mutex]::new($false, 'Global\VibeSetup-OpenWebUI-Runner')
try {
    if (-not $runnerMutex.WaitOne(0)) {
        Write-RunnerLog 'Another Open WebUI watchdog already owns the runner; this instance is exiting.'
        exit 0
    }
} catch {
    $runnerMutex.Dispose()
    throw 'Cannot acquire Open WebUI runner mutex; refusing to launch a competing server.'
}

# Rotate log file if larger than 20MB
if ((Test-Path $logFile) -and ((Get-Item $logFile).Length -gt 20MB)) {
    $oldLog = "C:\Scripts\open-webui.old.log"
    Move-Item -Path $logFile -Destination $oldLog -Force -ErrorAction SilentlyContinue
}

$stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
"[$stamp] Starting Open WebUI supervisor watchdog loop..." | Out-File -FilePath $logFile -Append -Encoding utf8

# Immortal watchdog loop: auto-recovers from crashes and restarts server
try {
while ($true) {
    $listener = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($listener) {
        Write-RunnerLog "Port 8080 is already owned by PID $($listener.OwningProcess); leaving it untouched and retrying."
        Start-Sleep -Seconds 3
        continue
    }

    Start-Sleep -Milliseconds 500

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] Launching Open WebUI on http://0.0.0.0:8080..." | Out-File -FilePath $logFile -Append -Encoding utf8

    & $openWebuiExe serve --host 0.0.0.0 --port 8080 2>&1 | Out-File -FilePath $logFile -Append -Encoding utf8
    $exitCode = $LASTEXITCODE

    $stamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    "[$stamp] Open WebUI exited with code $exitCode. Restarting automatically in 3 seconds..." | Out-File -FilePath $logFile -Append -Encoding utf8
    Start-Sleep -Seconds 3
}
} finally {
    try { $runnerMutex.ReleaseMutex() } catch { }
    $runnerMutex.Dispose()
}
