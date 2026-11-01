# LLM_WORKER.md — Local LLM Task Worker Guide

**For use by an OpenCode session running `vibe-fast` or `vibe-deep` on the local LiteLLM gateway.**

### Windows shell requirements

OpenCode may expose Windows PowerShell 5.1 as its command shell even when launched from PowerShell 7. Use PowerShell-compatible syntax in every command. Do not use `&&`, `||`, Unix utilities or shell syntax. Run one command at a time, inspect its exit code or output, then run the next command. For scripts that require PowerShell 7, invoke `pwsh.exe -NoProfile -File <script.ps1>` explicitly. Launching OpenCode from PowerShell 7 does not guarantee that OpenCode's own command tool uses PowerShell 7.

This file is self-contained. You do not need access to any Antigravity conversation history.

---

## 0. Before You Start

Read these two files **first**, before doing anything else:

1. `AGENTS.md` — repository-wide agent rules and safety boundaries.
2. This file (`LLM_WORKER.md`).

You are a **bounded local worker**. Your authority is limited to the files explicitly listed in each task's "Permitted files" section. Everything else is off-limits.

---

## 1. System Overview

```
LLM_Tasks/          ← task descriptions (one .md per task)
LLM_Tasks/claims/   ← atomic claim tokens (one .claim.json per active worker)
LLM_Results/        ← result files (one .md per task, matching basename)
scripts/llm_worker_helper.py  ← CLI helper for claiming, releasing, and reporting
```

Tasks may share files and are not necessarily safe to run concurrently. Check the permitted-file lists for every active task; use one worker at a time whenever scopes overlap. Task instructions can be stale or unsafe: inspect referenced code and verify commands before running them.

---

## 2. Step-by-Step Worker Workflow

### Step 1 — Check for interrupted work from a prior session

```powershell
python scripts/llm_worker_helper.py check-interrupted
```

Treat `check-interrupted` as a hint only. Claims created by the CLI record the short-lived helper process PID, not the OpenCode session, and Windows process inspection may fail. Never infer that work is abandoned from a dead PID alone. Inspect the result and claim; only the original worker may resume or release its claim. If ownership cannot be established, stop and report the task ID to the user. Do not overwrite a result just to clear a claim. The helper currently has no safe stale-claim takeover command.
  ```powershell
  python scripts/llm_worker_helper.py release <task-id>
  ```

### Step 2 — Discover available tasks

```powershell
# All pending unclaimed tasks
python scripts/llm_worker_helper.py list

# Filtered by model
python scripts/llm_worker_helper.py list vibe-fast
python scripts/llm_worker_helper.py list vibe-deep
```

Choose the lowest-numbered eligible task matching your configured model. Before claiming, ensure its permitted files do not overlap another active worker's task. A task is eligible only when its result is absent or PENDING and all required dependencies are COMPLETED_UNVERIFIED or VERIFIED. FAILED and BLOCKED tasks require human review; do not retry them automatically.

### Step 3 — Claim the task (atomic)

```powershell
python scripts/llm_worker_helper.py claim <task-id>
```

- If it prints `Claimed <task-id>: {...}` — proceed.
- If it prints `ERROR: Task … already claimed by worker …` — choose a different task and go back to Step 2.
- If it prints `ERROR: Task file not found` — the task ID is wrong. Verify with `list`.

**Do not proceed without a successful claim.** The helper does not enforce result status, attempt limits, or dependency readiness; verify these yourself before claiming. Never claim a task whose result is already COMPLETED_UNVERIFIED or VERIFIED.

### Step 4 — Read the task file

```powershell
Get-Content LLM_Tasks/<task-id>.md
```

The task file contains:

- Objective and rationale
- Recommended model
- Exact permitted files (you may ONLY modify these)
- Forbidden files (do NOT touch)
- Dependencies (check that prerequisite tasks are COMPLETED_UNVERIFIED or VERIFIED first)
- Step-by-step implementation instructions
- Acceptance criteria
- Offline test commands (run these verbatim)
- Stop conditions
- Maximum attempts (always 2)

### Step 5 — Check dependencies

For each task listed under "Dependencies":

```powershell
python scripts/llm_worker_helper.py status <dependency-id>
```

If any required dependency is PENDING, IN_PROGRESS, FAILED, or BLOCKED, stop. First write a BLOCKED result with the dependency and reason, then release your claim:

```powershell
python scripts/llm_worker_helper.py release <task-id>
```

Then write BLOCKED into `LLM_Results/<task-id>.md` manually or update the status line.

### Step 6 — Mark IN_PROGRESS (optional but recommended for long tasks)

Update the status line in `LLM_Results/<task-id>.md`:

```
- **Status:** IN_PROGRESS
```

### Step 7 — Execute the implementation

Follow the task's instructions exactly. Stay within permitted files.

Before touching any file, inspect `git status --short` and `git diff -- <permitted-file>`. Record the existing state. This repository may already contain user changes. Preserve them. Modify only permitted files and undo only changes you made during this task; never use `git checkout --`, `git restore`, reset, or broad cleanup to revert work.

After each significant change, verify the file is syntactically valid:

```powershell
python -m py_compile scripts/foo.py
if ($LASTEXITCODE -ne 0) { throw "Python syntax check failed with exit code $LASTEXITCODE" }
```

### Step 8 — Run the offline tests verbatim

The task file specifies exact test commands. Run them exactly as written. Record exit codes.

If tests fail:
- Do not mark COMPLETED_UNVERIFIED.
- Fix the issue if it is within the task scope and you have not exceeded attempt 1.
- If you cannot fix it within scope, mark FAILED and document what failed.

### Step 9 — Inspect the diff for unintended changes

```powershell
git diff --stat
git diff
```

If you discover a change outside your permitted list, stop. If you can identify your exact edit without disturbing pre-existing content, remove only that edit; otherwise leave the file untouched and report it. Git diff does not show untracked files, so inspect files you created as well.

Do not commit or push. Git changes are recorded but not submitted.

### Step 10 — Write the result file

Using the Python helper (recommended):

```python
import sys; sys.path.insert(0, 'scripts')
import llm_worker_helper as h

h.write_result("LLM-001", "COMPLETED_UNVERIFIED", {
    "model": "vibe-fast",
    "attempt": 1,
    "start_time": "2026-10-31T14:00:00+00:00",
    "end_time": "2026-10-31T14:45:00+00:00",
    "files_modified": ["scripts/codex_mission_worker.py"],
    "summary": "Added docstrings to all 12 public functions.",
    "commands": [
        "python -m unittest tests/test_codex_scheduler.py -v",
    ],
    "test_results": ["Ran 18 tests in 0.12s — OK"],
    "failures": [],
    "remaining_work": [],
    "requires_review": True,
})
```

The result file and claim file are explicit workflow metadata exceptions to the task permitted-file list. Read other repository files as needed for context, but do not modify them unless listed as writable. Or edit `LLM_Results/<task-id>.md` directly following the template below. Write result data before releasing the claim. Do not run two workers that can write the same result.

Valid statuses:
- `COMPLETED_UNVERIFIED` — implementation done, tests pass, Antigravity review required
- `FAILED` — could not complete; document what went wrong
- `BLOCKED` — dependency not met; do not retry until dependency resolves

**Never set status to VERIFIED yourself.** Only Antigravity promotes to VERIFIED.

### Step 11 — Release the claim

```powershell
python scripts/llm_worker_helper.py release <task-id>
```

### Step 12 — Stop

Do not modify architecture-confidence files, production services, or anything outside your scope.
Report your result clearly. Stop.

---

## 3. Interruption Recovery

If your session crashed after claiming but before completing:

1. Run `check-interrupted` to find your stale claim.
2. Check `LLM_Results/<task-id>.md` status.
3. If status is PENDING or IN_PROGRESS: you may **resume** from where you left off (this counts as attempt 1 continuing, not attempt 2).
4. If status is COMPLETED_UNVERIFIED or later: the task is done — release the stale claim without re-executing.
5. After resuming and writing results, release the claim normally.

Interruption recovery counts as part of the same attempt. Only a deliberate restart after marking FAILED counts as attempt 2.

---

## 4. Safety Boundaries

You must NOT:

- Change firewall, Tailscale, SSH, authentication, credentials, or identity settings.
- Modify production model aliases or deployments (`litellm-config.yaml`, `opencode.json` on live hosts).
- Start, stop, install, or reconfigure any service or scheduled task.
- Modify `overnight/architecture-confidence/` — that directory is owned by the Codex scheduler.
- Touch `scripts/codex_mission_worker.py` unless the task file explicitly permits it.
- Delete files outside your permitted list.
- Commit or push to Git.
- Call paid cloud APIs or enable cloud fallback.
- Mark any architecture-confidence acceptance unit PASS.
- Retry a blocked experiment (e.g., 32k context test).
- Enable live compaction globally.
- Open image-generation admission.
- Promote your own work to VERIFIED.

If a step in your task instructions would require any of these actions: **stop**, mark the task BLOCKED, explain the exact blockage in your result file, and release the claim.

---

## 5. Model Guidance

| Model | Best for | Context window |
|-------|----------|----------------|
| `vibe-fast` | Easy/medium tasks, single-file edits, tests, linting, short scripts | 24 576 tokens |
| `vibe-deep` | Complex multi-file work, architecture analysis, large refactors | 24 576 tokens (primary) |

OpenCode command (Windows):

```powershell
# From the repository root. OpenCode's internal shell may still be PowerShell 5.1.
opencode --model litellm/vibe-fast "Read LLM_WORKER.md and AGENTS.md. Use Windows PowerShell-compatible commands only. Do not use &&, ||, or Unix shell syntax. Run one command at a time and check its result. Then claim and execute one eligible PENDING task matching vibe-fast."
```

Or for `vibe-deep`:

```powershell
opencode --model litellm/vibe-deep "Read LLM_WORKER.md and AGENTS.md. Use Windows PowerShell-compatible commands only. Do not use &&, ||, or Unix shell syntax. Run one command at a time and check its result. Then claim and execute one eligible PENDING task matching vibe-deep."
```

Do not change production model configs. Use only the models specified by each task's "Recommended model" field.

---

## 6. Result File Template

If the Python helper is unavailable, write `LLM_Results/<task-id>.md` manually:

```markdown
# Result: LLM-XXX

- **Status:** COMPLETED_UNVERIFIED
- **Task:** LLM_Tasks/LLM-XXX.md
- **Model:** vibe-fast
- **Attempt:** 1
- **Start:** 2026-10-31T14:00:00+00:00
- **End:** 2026-10-31T14:45:00+00:00

## Files Modified

  - scripts/example.py

## Implementation Summary

Brief description of what was done and why.

## Commands Executed

  - `python -m unittest tests/test_example.py -v`

## Test Results

  - Ran 8 tests in 0.05s — OK

## Failures / Uncertainty

  (none)

## Remaining Work

  (none)

## Requires Independent Antigravity Review?

Yes — do not promote to VERIFIED without Antigravity sign-off

---
*A local model may set status to COMPLETED_UNVERIFIED but must not independently promote to VERIFIED.*
```

---

## 7. Antigravity Review Workflow

After completing one or more tasks:

1. Tell the user which tasks are COMPLETED_UNVERIFIED.
2. The user will re-open Antigravity and say: **"Review LLM task results in LLM_Results/"**
3. Antigravity will read each result file, inspect the diffs, run tests, and promote to VERIFIED or request fixes.
4. Do not block on Antigravity review — you may continue other PENDING tasks.

---

## 8. Quick Reference

```powershell
# List all pending tasks
python scripts/llm_worker_helper.py list

# Claim a task
python scripts/llm_worker_helper.py claim LLM-003

# Check task status
python scripts/llm_worker_helper.py status LLM-003

# Release a claim (after completion or on abandonment)
python scripts/llm_worker_helper.py release LLM-003

# Find interrupted claims from crashed sessions
python scripts/llm_worker_helper.py check-interrupted
```
