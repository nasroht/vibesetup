# run-open-webui.ps1 - Background Service Runner for Open WebUI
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
Write-Output "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] Starting Open WebUI on http://0.0.0.0:8080..." | Tee-Object -FilePath $logFile -Append

& $openWebuiExe serve --host 0.0.0.0 --port 8080 *>> $logFile
