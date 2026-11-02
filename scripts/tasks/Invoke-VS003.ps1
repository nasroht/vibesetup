<#
.SYNOPSIS
    VS-003: Kandev Preflight Verification, CLI Discovery & Invariant Baseline (Model: fast / miniwin).

.DESCRIPTION
    Discovers installed agent CLIs and runtimes on miniwin, runs the full Python invariant test suite,
    saves preflight evidence to docs/inventory/kandev-preflight-evidence.json, and uses model 'fast'
    with a 3-attempt validation loop to produce docs/inventory/kandev-preflight-matrix.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$evidencePath = Join-Path $invDir "kandev-preflight-evidence.json"
$matrixPath = Join-Path $invDir "kandev-preflight-matrix.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $invDir)) {
    New-Item -ItemType Directory -Force -Path $invDir | Out-Null
}

Write-Host "`n[VS-003] Discovering installed CLIs and running invariant regression baseline..." -ForegroundColor Cyan

$cliNames = @("git", "scoop", "node", "npm", "python", "pwsh", "opencode", "codex", "aichat", "mods", "kandev")
$cliMatrix = [ordered]@{}
foreach ($name in $cliNames) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) {
        $cliMatrix[$name] = [ordered]@{
            installed = $true
            source = $cmd.Source
        }
    } else {
        $cliMatrix[$name] = [ordered]@{
            installed = $false
            source = $null
        }
    }
}

# Run Python unit test baseline (unittest writes dots/OK to stderr; use cmd /c to avoid PS NativeCommandError)
Push-Location $repoRoot
try {
    $testOut = (& cmd.exe /c "python -m unittest discover -s tests -p `"test_*.py`" 2>&1") -join "`n"
    $testsPassed = ($LASTEXITCODE -eq 0 -and $testOut -match "OK")
    $testMatch = [regex]::Match($testOut, "Ran (\d+) tests")
    $testCount = if ($testMatch.Success) { [int]$testMatch.Groups[1].Value } else { 0 }
} finally {
    Pop-Location
}

if (-not $testsPassed) {
    Write-Error "[VS-003] Invariant unit test baseline failed! Output:`n$testOut"
    exit 1
}

$evidence = [ordered]@{
    timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
    unit_tests_passed = $testsPassed
    unit_test_count = $testCount
    cli_discovery = $cliMatrix
    kandev_install_plan = [ordered]@{
        method = "Scoop bucket https://github.com/kdlbs/scoop-kandev"
        config_path = "$env:USERPROFILE\.kandev\config.yaml"
        bind_host = "127.0.0.1"
        bind_port = 38429
        supervision_mode = "Interactive user session / Task Scheduler user-logon (no unreviewed Windows SCM service wrapper)"
    }
}

$evidence | ConvertTo-Json -Depth 6 | Set-Content -Path $evidencePath -Encoding UTF8
Write-Host "[VS-003] Saved preflight evidence ($testCount tests PASS) -> $evidencePath" -ForegroundColor Gray

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[VS-003] Attempt $attempt of $MaxAttempts (Model: fast / miniwin)..." -ForegroundColor Green

    $prompt = @"
Using the attached preflight evidence JSON, write a structured Markdown preflight report titled:
'# Kandev Windows Preflight, CLI Matrix & Invariant Baseline (VS-003)'

Include these exact sections:
1. ## Invariant Regression Baseline (Report the exact number of passing unit tests and confirm zero regressions)
2. ## Installed CLI & Runtime Discovery Matrix (Markdown table of discovered CLIs on miniwin and their paths)
3. ## Kandev Package & Lockdown Specification (Scoop bucket kdlbs/scoop-kandev, pre-launch config ~/.kandev/config.yaml with server.host=127.0.0.1 and server.port=38429)
4. ## Windows Supervision & Threat Model (Explain why Kandev runs under normal owner account on loopback 127.0.0.1 and why Windows SCM service wrappers are deferred until pilot acceptance)
5. ## Safe Rollback Procedure (Exact commands to stop Kandev, remove ~/.kandev, and uninstall via Scoop)
"@

    if ($lastError) {
        $prompt += "`n`nCORRECTION REQUIRED: $lastError"
    }

    try {
        & python $askScript -m fast -i $evidencePath -o $matrixPath --max-tokens 4096 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py exited with code $LASTEXITCODE"
        }

        if (-not (Test-Path $matrixPath)) {
            throw "Preflight matrix file was not created at $matrixPath"
        }

        $content = Get-Content $matrixPath -Raw -Encoding UTF8
        if ($content.Length -lt 600) {
            throw "Preflight matrix is too short ($($content.Length) chars)."
        }

        foreach ($req in @("127.0.0.1", "38429", "scoop", "$testCount")) {
            if ($content -notmatch [regex]::Escape($req)) {
                throw "Preflight matrix missing required reference: $req"
            }
        }

        Write-Host "[VS-003] SUCCESS: Validated $matrixPath ($($content.Length) chars)." -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-003] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-003] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
