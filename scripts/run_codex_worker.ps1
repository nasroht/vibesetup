param([switch]$DryRun)
$ErrorActionPreference='Stop'
$env:VIBE_SCHEDULER_USER_SID=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$env:VIBE_SCHEDULER_ADMIN=[string]([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$root=Split-Path -Parent $PSScriptRoot
$config=Get-Content -LiteralPath (Join-Path $root 'overnight/architecture-confidence/scheduler/config.json') -Raw | ConvertFrom-Json
$python=$config.python_executable
if(-not (Test-Path -LiteralPath $python)){throw 'Configured existing Python unavailable; no installation attempted'}
$arguments=@('-B',(Join-Path $PSScriptRoot 'codex_mission_worker.py'))
if($DryRun) {$arguments+='--dry-run'}
Push-Location -LiteralPath $root
try { & $python @arguments; $code=$LASTEXITCODE } finally {Pop-Location}
exit $code
