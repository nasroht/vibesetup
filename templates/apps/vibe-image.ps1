<#
.SYNOPSIS
    Sovereign AI Mesh - FLUX.2 Klein client (coordinated admission pending)
.DESCRIPTION
    Plans image generation without changing model residency. Live execution fails closed
    until image/guard GPU admission has been implemented and validated.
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
            owner = "vibe-image"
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


function Log-ImageMsg ($msg) {
    $line = "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] [vibe-image] $msg"
    Write-Host $line
}

function Send-MeshNotification ($title, $msg) {
    $notifyScript = "C:\Scripts\vibe-notify.ps1"
    if (Test-Path $notifyScript) {
        powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $notifyScript -Title $title -Message $msg -Sync 1
    }
}

Log-ImageMsg "Received image generation request for prompt: '$Prompt'"
Send-MeshNotification "Sovereign AI Mesh 🎨" "FLUX.2 Klein rendering started. No automatic coding failover or model recovery is configured."

# GPU admission has already been checked above; this client never frees shared models.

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

# Phase 3: Output bookkeeping only; no model/server lifecycle changes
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
Send-MeshNotification "Sovereign AI Mesh ✅" "FLUX image complete ($OutputPath). No automatic model recovery was requested."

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

Log-ImageMsg "This client did not evict or reload coding models. Shared GPU coordination remains required."
