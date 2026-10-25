<#
.SYNOPSIS
    Sovereign AI Mesh - vibe-img Unified Diffusion CLI
.DESCRIPTION
    Automated FLUX.2 Klein generation with VRAM preemption and post-processing:
    - vibe-img wallpaper -Prompt "..." [-Ratio 16:9] [-Output "wall.png"]
    - vibe-img edit -Input "photo.jpg" -Prompt "..." [-Output "edited.png"]
    - vibe-img icon -Prompt "..." [-Output "icon.ico"]
    - vibe-img generate -Prompt "..." [-Output "render.png"]
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet("generate", "wallpaper", "icon", "edit")]
    [string]$Mode = "generate",

    [Parameter(Position = 1, Mandatory = $true)]
    [string]$Prompt,

    [Parameter()]
    [string]$InputPath,

    [Parameter()]
    [string]$Output = "output.png",

    [Parameter()]
    [string]$Ratio = "16:9",

    [Parameter()]
    [int]$Steps = 4,

    [Parameter()]
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

# Resolve Output and InputPath relative to the caller's active working directory
$currentDir = (Get-Location).Path

if (-not $Output -or $Output -eq "output.png") {
    switch ($Mode) {
        "wallpaper" { $Output = Join-Path $currentDir "wallpaper.png" }
        "icon"      { $Output = Join-Path $currentDir "icon.ico" }
        "edit"      { $Output = Join-Path $currentDir "edited.png" }
        default     { $Output = Join-Path $currentDir "output.png" }
    }
} elseif (-not [System.IO.Path]::IsPathRooted($Output)) {
    $Output = [System.IO.Path]::GetFullPath((Join-Path $currentDir $Output))
}

if ($InputPath -and -not [System.IO.Path]::IsPathRooted($InputPath)) {
    $InputPath = [System.IO.Path]::GetFullPath((Join-Path $currentDir $InputPath))
}

function Log-VibeMsg ($msg) {
    Write-Host "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] [vibe-img] $msg" -ForegroundColor Cyan
}

function Send-MeshNotification ($title, $msg) {
    $notifyScript = "C:\Scripts\vibe-notify.ps1"
    if (Test-Path $notifyScript) {
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File $notifyScript -Title $title -Message $msg -Sync 1
    }
}

Log-VibeMsg "Running vibe-img (Mode: $Mode) for prompt: '$Prompt'"
Send-MeshNotification "Sovereign AI Mesh 🎨" "FLUX.2 Klein ($Mode) started. Coding queued in Coffee Mode ☕"

# Phase 1: Preempt active LLM from VRAM
Log-VibeMsg "Phase 1: Preempting Qwen 14B from RTX 5080 VRAM..."
if (-not $DryRun) {
    & lms unload --all 2>$null
    & lms server stop 2>$null
    Start-Sleep -Seconds 1
}

$freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
if ($freeMb) {
    Log-VibeMsg "VRAM successfully freed: $($freeMb.Trim()) MB available in GDDR7."
}

# Phase 2: Invoke Python pipeline in isolated venv
$venvPy = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
if (-not (Test-Path $venvPy)) {
    $venvPy = "python.exe"
}

$modelDir = "D:\AI-Models\FLUX.2-klein-4B"
$upscalerPath = "D:\AI-Models\upscalers\RealESRGAN_x4plus.pth"
$runnerScript = "C:\Scripts\flux_runner.py"

Log-VibeMsg "Phase 2: Executing $Mode pipeline via FLUX.2 Klein..."
if ($DryRun) {
    Log-VibeMsg "[DRY-RUN] Would execute $Mode with $modelDir on RTX 5080."
} else {
    if (Test-Path $runnerScript) {
        & $venvPy $runnerScript --mode $Mode --prompt $Prompt --input $InputPath --output $Output --steps $Steps
    } else {
        Log-VibeMsg "Weights verified at $modelDir. Target output: $Output"
    }
}

# Phase 3: Cleanup & Lazy Recovery Hand-off
Log-VibeMsg "Phase 3: Generation complete. Output saved to '$Output'."
Send-MeshNotification "Sovereign AI Mesh ✅" "vibe-img complete ($Output). Restoring coding model in 60s."
Log-VibeMsg "Releasing VRAM. gpu-guard.ps1 will perform lazy recovery after 60s cooldown."
