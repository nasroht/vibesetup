<#
.SYNOPSIS
    Starts Standby LiteLLM Gateway on miniwin (RTX 5080 Windows node).
.DESCRIPTION
    Provides local redundant failover if mac-llm goes offline or during maintenance.
    Loads GEMINI_API_KEY securely from User Environment variables.
#>

$ErrorActionPreference = "Stop"

$ConfigPath = "$PSScriptRoot\litellm-config-miniwin.yaml"
if (-not (Test-Path $ConfigPath)) {
    $ConfigPath = "$HOME\.config\litellm\config.yaml"
}

# Ensure GEMINI_API_KEY is present
if (-not $env:GEMINI_API_KEY) {
    $env:GEMINI_API_KEY = [System.Environment]::GetEnvironmentVariable("GEMINI_API_KEY", "User")
}

if (-not $env:GEMINI_API_KEY) {
    Write-Warning "GEMINI_API_KEY environment variable is not set. Cloud safety net failover will be disabled."
}

# Resolve Tailscale IPv4 for miniwin (or bind 0.0.0.0 / Tailscale interface)
$TS_IP = $null
try {
    $tsOut = & "C:\Program Files\Tailscale\tailscale.exe" ip -4 2>$null
    if ($tsOut) {
        $TS_IP = $tsOut.Trim()
    }
} catch {}

if (-not $TS_IP) {
    $TS_IP = "100.92.178.17"
}

Write-Host "Starting Standby LiteLLM Gateway on ${TS_IP}:4000..." -ForegroundColor Cyan
& uv run --with litellm[proxy] litellm --config $ConfigPath --host $TS_IP --port 4000
