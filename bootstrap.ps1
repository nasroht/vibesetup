<#
.SYNOPSIS
    Top-level declarative bootstrap delegation shim for Windows AI Nodes.
.DESCRIPTION
    Delegates execution to adapters/os-windows/bootstrap.ps1 while preserving root CLI ergonomics.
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

$target = Join-Path $PSScriptRoot "adapters\os-windows\bootstrap.ps1"
& $target @PSBoundParameters
