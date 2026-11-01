#Requires -Version 5.1
<#
Thin Windows launcher for Resume-CleanupAudit.py.
The Python entry point can also be invoked directly to avoid PowerShell policy restrictions.
No application code is modified by either entry point.
#>
[CmdletBinding()]
param(
  [switch]$DryRun,
  [switch]$Once,
  [switch]$RetryFailed,
  [ValidateSet('manifest', 'all')][string]$Scope = 'all',
  [ValidateRange(1, 5)][int]$BatchSize = 5,
  [ValidateRange(1, 1000000)][int]$MaxWorkItems = 100,
  [ValidateRange(10, 86400)][int]$TimeoutSeconds = 300,
  [ValidateRange(1024, 100000000)][int]$MaxSourceBytes = 262144,
  [string]$LocalProvider = $env:VIBESETUP_AUDIT_LOCAL_PROVIDER,
  [string]$Model = $env:VIBESETUP_AUDIT_MODEL
)
$ErrorActionPreference = 'Stop'
$controller = Join-Path $PSScriptRoot 'Resume-CleanupAudit.py'
if (!(Test-Path -LiteralPath $controller)) { throw "Missing Python controller: $controller" }
if (Get-Command py -ErrorAction SilentlyContinue) { $python = 'py' }
elseif (Get-Command python -ErrorAction SilentlyContinue) { $python = 'python' }
else { throw 'Python 3 not found. Try py --version or python --version.' }
$argv = @('-B', $controller, '--project-root', (Split-Path -Parent $PSScriptRoot),
          '--scope', $Scope, '--batch-size', [string]$BatchSize,
          '--max-work-items', [string]$MaxWorkItems, '--timeout-seconds', [string]$TimeoutSeconds,
          '--max-source-bytes', [string]$MaxSourceBytes)
if ($DryRun) { $argv += '--dry-run' }
if ($Once) { $argv += '--once' }
if ($RetryFailed) { $argv += '--retry-failed' }
if ($LocalProvider) { $argv += @('--local-provider', $LocalProvider) }
if ($Model) { $argv += @('--model', $Model) }
& $python @argv
exit $LASTEXITCODE
