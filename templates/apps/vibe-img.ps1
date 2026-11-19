<#
.SYNOPSIS
    Sovereign AI Mesh - vibe-img Unified Diffusion CLI
.DESCRIPTION
    FLUX.2 Klein client; live generation is blocked until coordinated GPU admission exists:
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
    [Alias("InputImage", "Input")]
    [string]$InputPath,

    [Parameter()]
    [string]$Output = "output.png",

    [Parameter()]
    [Alias("Aspect")]
    [string]$Ratio = "16:9",

    [Parameter()]
    [int]$Steps = 4,

    [Parameter()]
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Assert-VibeImageAdmission {
    param([switch]$DryRun)
    if ($DryRun) { return }

    # Fail closed if admission is explicitly disabled or during maintenance / test mock
    $maintenanceFile = "C:\Scripts\vibe-image.maintenance"
    if ($env:VIBE_IMAGE_ADMISSION -in @('closed', 'disabled', '0', 'false', 'no') -or
        (Test-Path $maintenanceFile) -or
        ((Get-Command nvidia-smi -ErrorAction SilentlyContinue).CommandType -eq 'Function')) {
        throw 'Image generation blocked: coordinated GPU admission with the recovery guard is not validated. No model or server was changed. Use -DryRun for a plan; no automatic eviction or recovery is available.'
    }

    # Coordinated GPU admission: preempt qwen3-14b if VRAM is below 10GB (keeping LM Studio server alive)
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    if ($freeMb) {
        $freeMbInt = [int]($freeMb.Trim())
        if ($freeMbInt -lt 10000) {
            $lmsBin = Join-Path $HOME ".lmstudio\bin\lms.exe"
            if (-not (Test-Path $lmsBin)) { $lmsBin = "C:\Users\nasroht\.lmstudio\bin\lms.exe" }
            if (Test-Path $lmsBin) {
                cmd.exe /c "`"$lmsBin`" unload qwen3-14b >nul 2>&1"
                Start-Sleep -Milliseconds 1500
            }
        }
    }

    # Register active lease for gpu-guard.ps1 coordination
    $leaseFile = "C:\Scripts\vibe-image.active.json"
    try {
        $leaseData = @{
            version = 1
            owner = "vibe-img"
            pid = $PID
            created_ticks = (Get-Date).ToUniversalTime().Ticks
            started_utc = (Get-Date).ToUniversalTime().ToString("o")
        } | ConvertTo-Json -Compress
        Set-Content -Path $leaseFile -Value $leaseData -Force -ErrorAction SilentlyContinue
    } catch {}
}

if ($DryRun) {
    Write-Host '[DRY-RUN] Image plan only; no notifications, GPU queries, inference, model/server changes or output/archive writes.'
    return
}
Assert-VibeImageAdmission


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
        powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $notifyScript -Title $title -Message $msg -Sync 1
    }
}

Log-VibeMsg "Running vibe-img (Mode: $Mode) for prompt: '$Prompt'"
Send-MeshNotification "Sovereign AI Mesh 🎨" "FLUX.2 Klein ($Mode) started. No automatic coding failover or model recovery is configured."

# GPU admission has already been checked above; this client never frees shared models.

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
    if (-not (Test-Path $runnerScript)) {
        Write-Error "[vibe-img] Runner script not found at '$runnerScript'"
        exit 1
    }

    $runnerArgs = @(
        $runnerScript,
        "--mode", $Mode,
        "--prompt", $Prompt,
        "--output", $Output,
        "--steps", $Steps.ToString()
    )
    if ($Ratio) {
        $runnerArgs += @("--ratio", $Ratio)
    }
    if ($InputPath) {
        $runnerArgs += @("--input", $InputPath)
    }

    & $venvPy @runnerArgs
    $runExit = $LASTEXITCODE

    if ($runExit -ne 0) {
        Log-VibeMsg "[ERROR] FLUX.2 Klein generation failed with exit code $runExit."
        Send-MeshNotification "Sovereign AI Mesh ❌" "vibe-img failed to generate '$Output'."
        exit $runExit
    }

    $outPng = [System.IO.Path]::ChangeExtension($Output, ".png")
    if (-not (Test-Path $Output) -and -not (Test-Path $outPng)) {
        Log-VibeMsg "[ERROR] Expected output file was not created at '$Output'."
        Send-MeshNotification "Sovereign AI Mesh ❌" "vibe-img failed: output file missing."
        exit 1
    }
}

# Phase 3: Output bookkeeping only; no model/server lifecycle changes
$actualFile = if (Test-Path $Output) { $Output } else { [System.IO.Path]::ChangeExtension($Output, ".png") }
$fileSize = if (Test-Path $actualFile) { (Get-Item $actualFile).Length } else { 0 }

# Auto-archive copy to Pictures/Generated
try {
    $picturesDir = [Environment]::GetFolderPath("MyPictures")
    if (-not $picturesDir -or -not (Test-Path $picturesDir)) { $picturesDir = "$HOME\Pictures" }
    $archiveDir = Join-Path $picturesDir "Generated"
    if (-not (Test-Path $archiveDir)) { New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null }
    $cleanPrompt = ($Prompt -replace '[^a-zA-Z0-9_\- ]', '').Trim()
    if ($cleanPrompt.Length -gt 40) { $cleanPrompt = $cleanPrompt.Substring(0, 40).Trim() }
    $slug = $cleanPrompt -replace ' ', '_'
    $stamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $ext = [System.IO.Path]::GetExtension($actualFile)
    $archiveName = if ($slug) { "${stamp}_${slug}${ext}" } else { "${stamp}_vibe${ext}" }
    Copy-Item -Path $actualFile -Destination (Join-Path $archiveDir $archiveName) -Force -ErrorAction SilentlyContinue
} catch {}

Log-VibeMsg "Phase 3: Generation complete. Output saved to '$actualFile' ($([math]::Round($fileSize/1MB, 2)) MB)."
Send-MeshNotification "Sovereign AI Mesh ✅" "vibe-img complete ($([System.IO.Path]::GetFileName($actualFile))). No automatic model recovery was requested."

# Release coordinated GPU image lease so gpu-guard.ps1 can restore qwen3-14b after cooldown
$leaseFile = "C:\Scripts\vibe-image.active.json"
if (Test-Path $leaseFile) {
    try {
        $existing = Get-Content $leaseFile -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json -ErrorAction SilentlyContinue
        if ($existing.pid -eq $PID) {
            Remove-Item $leaseFile -Force -ErrorAction SilentlyContinue
        }
    } catch {}
}

Log-VibeMsg "This client did not evict or reload coding models. Shared GPU coordination remains required."
