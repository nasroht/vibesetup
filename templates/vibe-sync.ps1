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
$repoRoot = if (Test-Path "$HOME\Documents\antigravity\vibesetup") {
    "$HOME\Documents\antigravity\vibesetup"
} elseif (Test-Path "$env:USERPROFILE\Documents\antigravity\vibesetup") {
    "$env:USERPROFILE\Documents\antigravity\vibesetup"
} else {
    $found = $null
    foreach ($u in @("nasroht", "tingh")) {
        if (Test-Path "C:\Users\$u\Documents\antigravity\vibesetup") {
            $found = "C:\Users\$u\Documents\antigravity\vibesetup"
            break
        }
    }
    $found
}

if (-not (Test-Path $repoRoot)) {
    Write-Error "Repository root not found at $repoRoot"
    exit 1
}

Write-Host "🔄 [vibe-sync] Synchronizing Sovereign AI Mesh from Windows..." -ForegroundColor Cyan
Set-Location $repoRoot

$python = "python"
if (-not (Get-Command $python -ErrorAction SilentlyContinue)) {
    $python = "python3"
}

if ($LocalOnly) {
    & $python "scripts/render_configs.py" --deploy
} else {
    & $python "scripts/render_configs.py" --deploy --sync-mesh
}

Write-Host "✨ [vibe-sync] Mesh is fully synchronized!" -ForegroundColor Green
