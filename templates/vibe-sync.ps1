#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Sovereign AI Mesh Synchronization Utility (Windows)
.DESCRIPTION
    Renders all templates, deploys configs and shims locally, and synchronizes
    with the macOS M2 Pro gateway over SSH.
#>
[CmdletBinding()]
param(
    [switch]$LocalOnly
)

$ErrorActionPreference = "Stop"

# Ensure scoop shims and scripts are in PATH
if (Test-Path "$HOME\scoop\shims") {
    if ($env:PATH -notmatch [regex]::Escape("$HOME\scoop\shims")) {
        $env:PATH = "$HOME\scoop\shims;C:\Scripts;" + $env:PATH
    }
}

# Locate repository root reliably
$candidates = @(
    $env:VIBESETUP_ROOT,
    (Split-Path -Parent $PSScriptRoot),
    "$HOME\Documents\Projects GH\vibesetup",
    "$env:USERPROFILE\Documents\Projects GH\vibesetup",
    "C:\Users\nasroht\Documents\Projects GH\vibesetup",
    "$HOME\Documents\antigravity\vibesetup"
)

$repoRoot = $null
foreach ($c in $candidates) {
    if ($c -and (Test-Path "$c\scripts\render_configs.py" -ErrorAction SilentlyContinue)) {
        try {
            $resolved = (Resolve-Path $c -ErrorAction SilentlyContinue).Path
            if ($resolved) {
                $repoRoot = $resolved
                break
            }
        } catch {}
    }
}

if (-not $repoRoot -or -not (Test-Path $repoRoot)) {
    Write-Error "Repository root containing 'scripts/render_configs.py' not found."
    exit 1
}

Write-Host "🔄 [vibe-sync] Synchronizing Sovereign AI Mesh from Windows ($repoRoot)..." -ForegroundColor Cyan
Set-Location $repoRoot

# Locate Python interpreter (prefer scoop/uv, fallback to system)
$pythonExe = if (Test-Path "$HOME\scoop\shims\python.exe") {
    "$HOME\scoop\shims\python.exe"
} elseif (Get-Command uv -ErrorAction SilentlyContinue) {
    "uv"
} elseif (Test-Path "D:\AI-Models\vibe-image-env\Scripts\python.exe") {
    "D:\AI-Models\vibe-image-env\Scripts\python.exe"
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    "python"
} else {
    "python3"
}

if ($pythonExe -eq "uv") {
    if ($LocalOnly) {
        uv run python "scripts/render_configs.py" --deploy
    } else {
        uv run python "scripts/render_configs.py" --deploy --sync-mesh
    }
} else {
    if ($LocalOnly) {
        & $pythonExe "scripts/render_configs.py" --deploy
    } else {
        & $pythonExe "scripts/render_configs.py" --deploy --sync-mesh
    }
}

Write-Host "✨ [vibe-sync] Mesh is fully synchronized!" -ForegroundColor Green
