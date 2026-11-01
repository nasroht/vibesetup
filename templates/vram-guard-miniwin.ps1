# Compatibility entry point; all lifecycle decisions live in gpu-guard.ps1.
# No legacy run-admin bootstrap, wildcard unload, server stop or independent loop.
$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gpu-guard.ps1"
