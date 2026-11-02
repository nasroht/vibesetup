# Compatibility entry point; all lifecycle decisions live in gpu-guard.ps1.
# Legacy vram-guard-win-aux retired in favor of canonical gpu-guard.
$ErrorActionPreference = "Stop"
& "$PSScriptRoot/gpu-guard.ps1"
