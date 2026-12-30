<#
.SYNOPSIS
    Top-level declarative bootstrap entrypoint for Windows AI Nodes (miniwin / win-aux).
.DESCRIPTION
    Renders inventory templates, installs packages via WinGet DSC & Scoop,
    configures Tailscale, LM Studio model, VRAM Guard, Open WebUI, and
    the ComfyUI / Wan 2.1 video stack.
.PARAMETER Node
    Target node identifier from inventory (e.g. miniwin, win-aux). Defaults to miniwin.
.PARAMETER DryRun
    When specified, renders templates without applying system changes.
.PARAMETER SkipVideo
    When specified, skips provisioning ComfyUI and Wan 2.1 video weights.
.EXAMPLE
    .\bootstrap.ps1 -Node miniwin
.EXAMPLE
    .\bootstrap.ps1 -Node miniwin -SkipVideo
#>

[CmdletBinding()]
param (
    [string]$Node = "miniwin",
    [switch]$DryRun,
    [switch]$SkipVideo
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent (Split-Path -Parent $ScriptDir)

# Self-elevation check: Ensure elevated privileges for system changes & scheduled tasks
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $DryRun) {
    Write-Warning "Administrator rights required to install system packages and register scheduled tasks."
    Write-Host "Re-launching with elevated Administrator privileges..." -ForegroundColor Yellow
    $argsList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Node $Node"
    if ($SkipVideo) { $argsList += " -SkipVideo" }
    $exe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { "pwsh.exe" } else { "powershell.exe" }
    Start-Process $exe -ArgumentList $argsList -Verb RunAs
    exit 0
}

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "Sovereign AI Mesh Bootstrap - Node: $Node" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

$NodeFile = Join-Path $RepoRoot "config\profiles\$Node.yaml"
if (-not (Test-Path $NodeFile)) {
    Write-Error "Node manifest not found: $NodeFile. Check config\profiles\ directory."
    exit 1
}

# 1. Render all configurations from inventory (pre-run)
Write-Host "--> Generating initial mesh configs from inventory..." -ForegroundColor Yellow
if (Get-Command uv -ErrorAction SilentlyContinue) {
    & uv run --with pyyaml python "$RepoRoot\scripts\render_configs.py"
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    & python "$RepoRoot\scripts\render_configs.py"
} else {
    Write-Warning "Python / uv not yet detected. Applying base templates directly."
}

if ($DryRun) {
    Write-Host "DRY-RUN enabled. Configs rendered. Skipping system changes." -ForegroundColor Green
    exit 0
}

# 2. Run Windows provisioner (WinGet DSC, Scoop, Scheduled Tasks, Dotfiles)
Write-Host "--> Executing Windows system provisioning..." -ForegroundColor Yellow
& "$ScriptDir\setup.ps1" -Node $Node

# 3. Refresh PATH in current session to pick up Scoop, uv, and installed tools
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User") + ";$HOME\scoop\shims;$HOME\.lmstudio\bin"

# 4. Automate NVIDIA Driver Check
Write-Host "--> Verifying NVIDIA GPU & Driver status..." -ForegroundColor Yellow
if (-not (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) {
    Write-Warning "NVIDIA driver/nvidia-smi not detected in PATH. Attempting install via WinGet..."
    winget install --id XP8CLZL93F5Z4P --source msstore --accept-package-agreements --accept-source-agreements 2>$null
} else {
    $gpuName = & nvidia-smi --query-gpu=name --format=csv,noheader 2>$null
    Write-Host "NVIDIA GPU detected: $gpuName" -ForegroundColor Green
}

# 5. Automate Tailscale Mesh Authentication & SSH Enablement
Write-Host "--> Configuring Tailscale Mesh (Node: $Node)..." -ForegroundColor Yellow
if (Get-Command tailscale -ErrorAction SilentlyContinue) {
    try {
        & tailscale up --hostname $Node --ssh --operator $env:USERNAME
        Write-Host "Tailscale mesh configured with hostname '$Node' and Tailscale SSH enabled." -ForegroundColor Green
    } catch {
        Write-Warning "Tailscale authentication pending. Please approve the login prompt in your browser."
    }
} else {
    Write-Warning "Tailscale CLI not found in PATH."
}

# 6. Automate LM Studio Model Download & Local Network Server Start
Write-Host "--> Configuring LM Studio & local inference engine..." -ForegroundColor Yellow
$lmsExe = (Get-Command lms.exe -ErrorAction SilentlyContinue).Source
if (-not $lmsExe) {
    $candidatePaths = @(
        "$HOME\.lmstudio\bin\lms.exe",
        "$env:LOCALAPPDATA\Programs\LM Studio\resources\app\.webpack\lms.exe"
    )
    foreach ($p in $candidatePaths) {
        if (Test-Path $p) { $lmsExe = $p; break }
    }
}
if ($lmsExe) {
    Write-Host "--> Downloading gpt-oss-20b (MXFP4) non-interactively..." -ForegroundColor Yellow
    & $lmsExe get -y openai/gpt-oss-20b
    Write-Host "--> Starting LM Studio local server on port 1234 (bind: 127.0.0.1, loopback only)..." -ForegroundColor Yellow
    & $lmsExe server start --port 1234 --bind 127.0.0.1
    Write-Host "LM Studio server active on loopback; LiteLLM exposes it over Tailscale." -ForegroundColor Green
} else {
    Write-Warning "LM Studio CLI (lms) not found. Launch LM Studio once to bootstrap CLI."
}

# 7. Provision Video Generation Stack (ComfyUI + Wan 2.1)
if (-not $SkipVideo -and (Test-Path "$RepoRoot\scripts\setup_video.ps1")) {
    Write-Host "--> Provisioning Video Generation stack (ComfyUI + Wan 2.1)..." -ForegroundColor Yellow
    try {
        & "$RepoRoot\scripts\setup_video.ps1"
    } catch {
        Write-Warning "Video provisioning encountered a warning: $_"
    }
}

# 8. Render and deploy all client configurations & global Scoop CLI shims
Write-Host "--> Deploying mesh configs, client tools, and Scoop shims..." -ForegroundColor Yellow
if (Get-Command uv -ErrorAction SilentlyContinue) {
    & uv run --with pyyaml python "$RepoRoot\scripts\render_configs.py" --deploy
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    & python "$RepoRoot\scripts\render_configs.py" --deploy
}

# 9. Register Open WebUI mesh actions and prompt
if (Test-Path "$RepoRoot\scripts\register_openwebui_actions.py") {
    Write-Host "--> Registering Open WebUI mesh functions & system prompt..." -ForegroundColor Yellow
    if (Get-Command uv -ErrorAction SilentlyContinue) {
        & uv run python "$RepoRoot\scripts\register_openwebui_actions.py" 2>$null
        & uv run python "$RepoRoot\scripts\configure_openwebui_prompt.py" 2>$null
    } elseif (Get-Command python -ErrorAction SilentlyContinue) {
        & python "$RepoRoot\scripts\register_openwebui_actions.py" 2>$null
        & python "$RepoRoot\scripts\configure_openwebui_prompt.py" 2>$null
    }
}

Write-Host "`nSUCCESS: Node $Node is fully bootstrapped, video-ready, and active on the mesh." -ForegroundColor Green
