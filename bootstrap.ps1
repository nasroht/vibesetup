<#
.SYNOPSIS
    Top-level declarative bootstrap entrypoint for Windows AI Nodes (miniwin / win-aux).
.DESCRIPTION
    Renders inventory templates and executes iac/windows/setup.ps1.
.PARAMETER Node
    Target node identifier from inventory (e.g. miniwin, win-aux). Defaults to miniwin.
.PARAMETER DryRun
    When specified, renders templates without applying system changes.
.EXAMPLE
    .\bootstrap.ps1 -Node miniwin
.EXAMPLE
    .\bootstrap.ps1 -Node win-aux -DryRun
#>

[CmdletBinding()]
param (
    [string]$Node = "miniwin",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "Sovereign AI Mesh Bootstrap - Node: $Node" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

$NodeFile = Join-Path $ScriptDir "inventory\$Node.yaml"
if (-not (Test-Path $NodeFile)) {
    Write-Error "Node manifest not found: $NodeFile. Check inventory/ directory."
    exit 1
}

# 1. Render all configurations from inventory
Write-Host "--> Generating mesh configs from inventory..." -ForegroundColor Yellow
if (Get-Command uv -ErrorAction SilentlyContinue) {
    & uv run --with pyyaml python "$ScriptDir\scripts\render_configs.py"
} elseif (Get-Command python -ErrorAction SilentlyContinue) {
    & python "$ScriptDir\scripts\render_configs.py"
} else {
    Write-Warning "Python / uv not yet detected. Applying base templates directly."
}

if ($DryRun) {
    Write-Host "DRY-RUN enabled. Configs rendered. Skipping system changes." -ForegroundColor Green
    exit 0
}

# 2. Run Windows provisioner
Write-Host "--> Executing Windows system provisioning..." -ForegroundColor Yellow
& "$ScriptDir\iac\windows\setup.ps1" -Node $Node

Write-Host "`nSUCCESS: Node $Node is bootstrapped and active on the mesh." -ForegroundColor Green
