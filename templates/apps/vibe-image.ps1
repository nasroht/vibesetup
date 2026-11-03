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
    # A model name, idle snapshot or free-memory reading is not an ownership lease.
    # The active recovery guard can reload the incumbent after any snapshot.
    throw 'Image generation blocked: coordinated GPU admission with the recovery guard is not validated. No model or server was changed. Use -DryRun for a plan; no automatic eviction or recovery is available.'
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
Log-ImageMsg "This client did not evict or reload coding models. Shared GPU coordination remains required."
