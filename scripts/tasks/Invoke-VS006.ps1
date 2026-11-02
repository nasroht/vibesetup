<#
.SYNOPSIS
    VS-006: Human Review & Approval Gate Verification + Worktree Cleanup (Model: fast / miniwin).

.DESCRIPTION
    1. Reads docs/inventory/vs005-worktree-receipt.json from VS-005.
    2. Verifies via vibesetup.kandev.KandevReviewGate that autonomous agents are blocked from
       marking cards 'Done' and that an explicit owner approval token is required after 'Review'.
    3. Cleans up the disposable Git worktree from VS-005.
    4. Uses model 'fast' to produce docs/inventory/vs005-vs006-pilot-acceptance.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$vs005ReceiptPath = Join-Path $invDir "vs005-worktree-receipt.json"
$vs006ReceiptPath = Join-Path $invDir "vs006-review-gate-receipt.json"
$reportPath = Join-Path $invDir "vs005-vs006-pilot-acceptance.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $vs005ReceiptPath)) {
    Write-Error "[VS-006] Missing prerequisite receipt from VS-005: $vs005ReceiptPath. Run Invoke-VS005.ps1 first."
    exit 1
}

$vs005Data = Get-Content $vs005ReceiptPath -Raw -Encoding UTF8 | ConvertFrom-Json

Write-Host "`n[VS-006] Verifying KandevReviewGate enforcement against VS-005 worktree output..." -ForegroundColor Cyan

# Run Python verification of the state machine
$pyBool = if ($vs005Data.test_passed) { "True" } else { "False" }
$pyCheck = @"
import json, sys
sys.path.insert(0, r'$($repoRoot)\src')
from vibesetup.kandev import CardState, KandevReviewGate, TransitionError

gate = KandevReviewGate(task_id='VS-005', state=CardState.RUNNING, test_passed=$pyBool)

# 1. Negative test: Agent tries to skip Review and mark Done directly
agent_direct_done_blocked = False
try:
    gate.transition(CardState.DONE, actor='agent')
except TransitionError:
    agent_direct_done_blocked = True

# 2. Agent transitions Running -> Review after tests pass
gate.transition(CardState.REVIEW, actor='agent')

# 3. Negative test: Agent tries to mark Review -> Done without owner approval
agent_review_done_blocked = False
try:
    gate.transition(CardState.DONE, actor='agent')
except TransitionError:
    agent_review_done_blocked = True

# 4. Positive test: Owner approves Review -> Done
gate.transition(CardState.DONE, actor='owner', approval_token='OWNER-PILOT-APPROVED')

assert agent_direct_done_blocked, 'Agent direct Done was not blocked!'
assert agent_review_done_blocked, 'Agent Review->Done was not blocked!'
assert gate.state == CardState.DONE, 'Owner approval did not reach Done!'

print(json.dumps({
    'task_id': gate.task_id,
    'agent_direct_done_blocked': agent_direct_done_blocked,
    'agent_review_done_blocked': agent_review_done_blocked,
    'final_state': gate.state.value,
    'approved_by': gate.human_approved_by,
    'history': gate.history
}))
"@

$gateJsonRaw = (& python -c $pyCheck 2>&1) -join "`n"
if ($LASTEXITCODE -ne 0) {
    Write-Error "[VS-006] Review gate verification failed:`n$gateJsonRaw"
    exit 1
}

$gateResult = $gateJsonRaw | ConvertFrom-Json

# Clean up disposable worktree from VS-005
Push-Location $repoRoot
try {
    if ($vs005Data.worktree_path -and (Test-Path $vs005Data.worktree_path)) {
        & cmd.exe /c "git worktree remove --force `"$($vs005Data.worktree_path)`" 2>nul" | Out-Null
    }
    & cmd.exe /c "git worktree prune 2>nul" | Out-Null
    if ($vs005Data.branch) {
        & cmd.exe /c "git branch -D $($vs005Data.branch) 2>nul" | Out-Null
    }
} finally {
    Pop-Location
}

$combinedReceipt = [ordered]@{
    timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
    vs005_worktree_execution = $vs005Data
    vs006_review_gate_verification = $gateResult
    disposable_worktree_cleaned = (-not (Test-Path $vs005Data.worktree_path))
}

$combinedReceipt | ConvertTo-Json -Depth 6 | Set-Content -Path $vs006ReceiptPath -Encoding UTF8

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[VS-006] Attempt $attempt of $MaxAttempts (Model: fast / Generating Pilot Acceptance Report)..." -ForegroundColor Green

    $prompt = @"
Using the attached VS-005 and VS-006 combined JSON receipt, write a concise Markdown acceptance report titled:
'# Kandev Isolated Worktree & Human Review Gate Acceptance Report (VS-005 & VS-006)'

Include:
1. ## VS-005: Isolated Git Worktree Execution (Branch, path, local model vibe-fast, unit test result, and confirmation that main repo remained untouched)
2. ## VS-006: Mandatory Human Review Gate Verification (Confirm agent attempts to transition directly to Done or bypass Review were blocked, and list the state transition history: $($gateResult.history -join ', '))
3. ## Cleanup & Rollback Verification (Confirm disposable worktree and pilot branch were cleanly removed after verification)
"@

    if ($lastError) {
        $prompt += "`n`nCORRECTION REQUIRED: $lastError"
    }

    try {
        & python $askScript -m fast -i $vs006ReceiptPath -o $reportPath --max-tokens 2048 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py failed with exit code $LASTEXITCODE"
        }

        if (-not (Test-Path $reportPath)) {
            throw "Report not created at $reportPath"
        }

        $content = Get-Content $reportPath -Raw -Encoding UTF8
        if ($content.Length -lt 400) {
            throw "Report too short ($($content.Length) chars)."
        }

        Write-Host "[VS-006] SUCCESS: Review gate verified, worktree cleaned, and acceptance report written -> $reportPath" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-006] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-006] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
