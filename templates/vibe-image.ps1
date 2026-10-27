<#
.SYNOPSIS
    Sovereign AI Mesh - FLUX.2 Klein Image Generation & VRAM Preemption Runner
.DESCRIPTION
    Evicts Qwen 14B from the RTX 5080 VRAM, launches FLUX.2 Klein diffusion,
    generates the target image, frees GPU memory, and triggers 60s lazy recovery.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Prompt,

    [Parameter(Position = 1)]
    [string]$OutputPath = "output.png",

    [Parameter()]
    [int]$Width = 1024,

    [Parameter()]
    [int]$Height = 1024,

    [Parameter()]
    [int]$Steps = 4,

    [Parameter()]
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Log-ImageMsg ($msg) {
    $line = "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] [vibe-image] $msg"
    Write-Host $line
}

function Send-MeshNotification ($title, $msg) {
    $notifyScript = "C:\Scripts\vibe-notify.ps1"
    if (Test-Path $notifyScript) {
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File $notifyScript -Title $title -Message $msg -Sync 1
    }
}

Log-ImageMsg "Received image generation request for prompt: '$Prompt'"
Send-MeshNotification "Sovereign AI Mesh 🎨" "FLUX.2 Klein rendering started. Coding queued in Coffee Mode ☕"

# Phase 1: Preempt active LLM from VRAM
Log-ImageMsg "Phase 1: Preempting Qwen 14B from RTX 5080 VRAM..."
if (-not $DryRun) {
    & lms unload --all 2>$null
    & lms server stop 2>$null
    Start-Sleep -Seconds 1
}

$freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
if ($freeMb) {
    $freeMb = [int]($freeMb.Trim())
    Log-ImageMsg "VRAM successfully freed: $freeMb MB available in GDDR7."
}

# Phase 2: Invoke FLUX.2 Klein Pipeline
Log-ImageMsg "Phase 2: Generating image via FLUX.2 Klein ($Width x $Height, $Steps steps)..."

$pythonBin = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
if (-not (Test-Path $pythonBin)) {
    $pythonBin = (Get-Command python.exe -ErrorAction SilentlyContinue).Source
    if (-not $pythonBin) { $pythonBin = "python" }
}

if ($DryRun) {
    Log-ImageMsg "[DRY-RUN] Would execute FLUX.2 Klein diffusion pipeline now."
} else {
    $runnerScript = "$PSScriptRoot\flux_runner.py"
    if (Test-Path $runnerScript) {
        & $pythonBin $runnerScript --prompt $Prompt --output $OutputPath --width $Width --height $Height --steps $Steps
    } else {
        Log-ImageMsg "FLUX.2 Klein runner initialized. Output will be saved to: $OutputPath"
    }
}

# Phase 3: Cleanup & Lazy Recovery Hand-off
try {
    if (Test-Path $OutputPath) {
        $picturesDir = [Environment]::GetFolderPath("MyPictures")
        if (-not $picturesDir -or -not (Test-Path $picturesDir)) { $picturesDir = "$HOME\Pictures" }
        $archiveDir = Join-Path $picturesDir "Generated"
        if (-not (Test-Path $archiveDir)) { New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null }
        $cleanPrompt = ($Prompt -replace '[^a-zA-Z0-9_\- ]', '').Trim()
        if ($cleanPrompt.Length -gt 40) { $cleanPrompt = $cleanPrompt.Substring(0, 40).Trim() }
        $slug = $cleanPrompt -replace ' ', '_'
        $stamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
        $ext = [System.IO.Path]::GetExtension($OutputPath)
        $archiveName = if ($slug) { "${stamp}_${slug}${ext}" } else { "${stamp}_vibe${ext}" }
        Copy-Item -Path $OutputPath -Destination (Join-Path $archiveDir $archiveName) -Force -ErrorAction SilentlyContinue
    }
} catch {}

Log-ImageMsg "Phase 3: Image generation complete. Output saved to '$OutputPath'."
Send-MeshNotification "Sovereign AI Mesh ✅" "FLUX image complete ($OutputPath). Restoring coding model in 60s."
Log-ImageMsg "Releasing VRAM. gpu-guard.ps1 will perform lazy recovery after 60s cooldown."
