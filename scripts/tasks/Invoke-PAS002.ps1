<#
.SYNOPSIS
    PAS-002: Author ADR-0001 (Paseo Control Plane) & Update Core Docs via Mac 'deep' Model.

.DESCRIPTION
    1. Queries model 'deep' (mac-llm Qwen3-14B MLX 32k) to generate docs/adr/0001-paseo-control-plane.md.
    2. Updates README.md and CODEX_WORK_PLAN.md to replace Kandev with Paseo-only session/worktree
       orchestration, Tailscale 100.96.121.73:6767 password-protected daemon, litellm/vibe-deep default
       coding model, and the 3-gate auto-merge workflow.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$adrDir = Join-Path $repoRoot "docs\adr"
$adr1Path = Join-Path $adrDir "0001-paseo-control-plane.md"
$readmePath = Join-Path $repoRoot "README.md"
$planPath = Join-Path $repoRoot "CODEX_WORK_PLAN.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $adrDir)) {
    New-Item -ItemType Directory -Force -Path $adrDir | Out-Null
}

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[PAS-002] Attempt $attempt of $MaxAttempts (Model: deep / Authoring ADR-0001 & Updating Docs)..." -ForegroundColor Cyan

    $prompt = @"
Write Architectural Decision Record ADR-0001 in Markdown for VibeSetup.
Output ONLY valid Markdown starting with '# ADR-0001: Paseo-Only Agent & Worktree Control Plane'.

Context & Mandatory Decisions:
- Kandev has been decommissioned and uninstalled due to unnecessary Kanban/board complexity.
- VibeSetup adopts Paseo (@getpaseo/cli v0.14.0 + Paseo Desktop App) as the single, lightweight agent session and Git worktree orchestrator, with NO external Kanban board.
- Daemon Binding & Security: On miniwin, Paseo daemon runs always-on at user login bound strictly to miniwin's Tailscale IPv4 (100.96.121.73:6767) with password authentication (~/.paseo/.daemon-password) and cloud relay disabled. Zero wildcard (0.0.0.0) LAN exposure is permitted. Phone and mac-llm connect directly over Tailscale.
- Model Routing (OpenCode + LiteLLM): Paseo invokes OpenCode configured exclusively with the Sovereign LiteLLM Gateway (http://100.105.134.125:4000/v1). Default coding model is 'litellm/vibe-deep' (mac-llm M2 Pro Qwen3-14B MLX 32k context) so miniwin's RTX 5080 remains free for gaming/media. Background helpers (small_model, title, summary, compaction) use 'litellm/vibe-fast' with automatic gateway failover.
- Gated Auto-Merge & Push (vibe-paseo-merge): OpenCode agents run in isolated Git worktrees (.worktrees/<branch>). When a task completes, auto-merge into main and push to GitHub are permitted ONLY after passing 3 mandatory gates: (1) full unit test suite, (2) host drift check (render_configs.py --check-drift), and (3) gitleaks secret scan, recording a pre-merge rollback ref (refs/rollback/<branch>). Failed branches after 3 retries remain intact for inspection and trigger vibe-notify alerts across miniwin and mac-llm.

Include these sections:
1. ## Status (Accepted — Supersedes Kandev Pilot)
2. ## Context & Why Kandev Was Retired
3. ## Architecture: Paseo Daemon, Tailscale Direct Access & OpenCode Routing
4. ## Three-Gate Autonomous Worktree Merge & Rollback Policy
5. ## Security Boundaries & Rollback Plan
"@

    if ($lastError) {
        $prompt += "`n`nCORRECTION REQUIRED: $lastError"
    }

    try {
        & python $askScript -m deep -o $adr1Path --max-tokens 3072 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py (deep) exited with code $LASTEXITCODE"
        }

        if (-not (Test-Path $adr1Path)) {
            throw "ADR-0001 was not created at $adr1Path"
        }

        $adrText = Get-Content $adr1Path -Raw -Encoding UTF8
        if ($adrText.Length -lt 600) {
            throw "ADR-0001 is too short ($($adrText.Length) chars)."
        }

        foreach ($term in @("ADR-0001", "Paseo", "100.96.121.73:6767", "vibe-deep", "gitleaks")) {
            if ($adrText -notmatch [regex]::Escape($term)) {
                throw "ADR-0001 missing required term: $term"
            }
        }

        # Update README.md and CODEX_WORK_PLAN.md deterministically to reflect Paseo control plane
        $pyDocUpdate = @"
from pathlib import Path

repo = Path(r'$repoRoot')

readme = (repo / 'README.md').read_text(encoding='utf-8')
readme = readme.replace('monorepo & Kandev update', 'monorepo & Paseo control-plane update')
readme = readme.replace('Kandev on miniwin is the preferred board + agent-orchestration + scheduling pilot', 'Paseo (@getpaseo/cli + Desktop App) on miniwin is the active agent-session and Git worktree control plane (bound to Tailscale 100.96.121.73:6767 with password auth)')
readme = readme.replace('kandev-integration', 'paseo-integration')
readme = readme.replace('kandev_integration', 'paseo_integration')
readme = readme.replace('Kandev', 'Paseo')
readme = readme.replace('kandev', 'paseo')
(repo / 'README.md').write_text(readme, encoding='utf-8')

plan = (repo / 'CODEX_WORK_PLAN.md').read_text(encoding='utf-8')
plan = plan.replace('Kandev-first miniwin pilot', 'Paseo-only agent & worktree control plane')
plan = plan.replace('Kandev', 'Paseo')
plan = plan.replace('kandev', 'paseo')
(repo / 'CODEX_WORK_PLAN.md').write_text(plan, encoding='utf-8')
"@
        & python -c $pyDocUpdate
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to update README.md and CODEX_WORK_PLAN.md"
        }

        Write-Host "[PAS-002] SUCCESS: ADR-0001 authored via vibe-deep and core docs updated to Paseo!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[PAS-002] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[PAS-002] FAILED after $MaxAttempts attempts. Last error: $lastError"
exit 1
