<#
.SYNOPSIS
    VS-001: Author ADR-0001 (Kandev-First Conditional Decision & Architecture) using vibe-deep (mac-llm).

.DESCRIPTION
    Executes up to 3 attempts using model 'deep' (Qwen3-14B-MLX 32k on mac-llm) to draft
    docs/adr/0001-kandev-orchestration-pilot.md based on README.md and CODEX_WORK_PLAN.md.
    Validates required sections and architectural invariants before succeeding.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$adrDir = Join-Path $repoRoot "docs\adr"
$adrPath = Join-Path $adrDir "0001-kandev-orchestration-pilot.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $adrDir)) {
    New-Item -ItemType Directory -Force -Path $adrDir | Out-Null
}

$requiredHeadings = @(
    "ADR-0001",
    "Status",
    "Context",
    "Decision",
    "Consequences",
    "Security",
    "Rollback"
)

$lastError = ""

for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[VS-001] Attempt $attempt of $MaxAttempts (Model: deep / mac-llm)..." -ForegroundColor Cyan

    $prompt = @"
Write Architectural Decision Record ADR-0001 in Markdown for VibeSetup.
Output ONLY valid Markdown starting with '# ADR-0001: Kandev-First Local Orchestration Pilot on miniwin'.

Include the following exact sections:
1. ## Status (Proposed / Conditional Pilot on miniwin; supersedes GitHub Projects + Paseo which is placed on hold)
2. ## Context (Summarize VibeSetup's one-codebase equal-node architecture across miniwin RTX 5080 and mac-llm M2 Pro, the retirement of the legacy Markdown queue LLM_Tasks/LLM_Results to eliminate dual-writer risk, and why a local-first Git worktree Kanban orchestrator is needed)
3. ## Decision (Pilot Kandev on miniwin bound strictly to 127.0.0.1:38429; board workflow Backlog -> Ready -> Running -> Review -> Done with Blocked gate; Single-Writer Rule; Model routing aliases fast/deep/research/flash/argon; local OpenCode default with zero unattended cloud calls)
4. ## Security & Isolation Boundaries (Loopback bind 127.0.0.1, family WebUI isolation, owner-only administration, no automatic cloud fallback for scheduled runs)
5. ## Consequences (Positive outcomes, risks around Windows non-SCM service lifecycle across logoff/reboot, and required acceptance gates VS-001 through VS-008)
6. ## Rollback Plan (Exact steps to stop Kandev, remove ~/.kandev/config.yaml, and uninstall via Scoop without impacting LiteLLM, LM Studio, or GPU guards)
"@

    if ($lastError) {
        $prompt += "`n`nIMPORTANT CORRECTION FROM PREVIOUS ATTEMPT: $lastError"
    }

    try {
        & python $askScript -m deep -o $adrPath --max-tokens 4096 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py exited with code $LASTEXITCODE"
        }

        if (-not (Test-Path $adrPath)) {
            throw "ADR file was not created at $adrPath"
        }

        $content = Get-Content $adrPath -Raw -Encoding UTF8
        if ($content.Length -lt 800) {
            throw "ADR content is too short ($($content.Length) chars); expected comprehensive ADR (>= 800 chars)."
        }

        $missing = @()
        foreach ($h in $requiredHeadings) {
            if ($content -notmatch [regex]::Escape($h)) {
                $missing += $h
            }
        }

        if ($missing.Count -gt 0) {
            throw "ADR is missing required terms/sections: $($missing -join ', ')"
        }

        Write-Host "[VS-001] SUCCESS: Validated $adrPath ($($content.Length) chars)." -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-001] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-001] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
