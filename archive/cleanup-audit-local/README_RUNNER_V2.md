# VibeSetup cleanup audit runner v2

This is an **audit-only** controller. It does not edit, delete, stage, commit or
push application files. Keep the original `CLEANUP_MANIFEST.json`, historical
`findings/` and `CLEANUP_LOG.md` exactly where they are. The runner creates
separate `AUDIT_PROGRESS_V2.json` and report/checkpoint files.

## Install on miniwin

Unpack the controller package into your VibeSetup repository:

```text
vibesetup/
  .opencode/
    agents/
      cleanup-batch-classifier.md        (new dedicated no-tools agent)
  cleanup-audit-local/
    Resume-CleanupAudit.py
    Resume-CleanupAudit.ps1
    CLEANUP_MANIFEST.json             (existing; do not replace)
    CLEANUP_LOG.md                   (existing; do not replace)
    findings/                        (existing; do not replace)
    tests/
      test_controller_contract.py
```

Python 3.10+ and Git are required. For live model inference, install Codex CLI
and run a local Ollama or LM Studio model directly. **Do not use**
`litellm/vibe-fast` here: that is a proxy alias and its fallback behavior cannot
be proven local-only **on the Codex direct-local backend**. Supply the actual
model identifier exposed by your chosen local provider. Codex must support its
`--oss --local-provider` options. Alternatively select the OpenCode backend
below to use an explicitly approved LiteLLM alias.
The controller's `codex exec` command is compatible with the observed
Codex CLI 0.166.0 syntax: it uses an explicit read-only sandbox, and it does
not send the unsupported `--ask-for-approval` option. Codex's noninteractive
exec mode applies the no-approval policy itself. This was checked against the
upstream CLI implementation; confirm with a single live run on Windows.

## Verify first (no model required)

From the VibeSetup repository root:

```powershell
py -B -m unittest discover -s .\cleanup-audit-local\tests -p test_controller_contract.py -v
py -B .\cleanup-audit-local\Resume-CleanupAudit.py --scope all --dry-run
```

The dry run inventories the frozen 84-file audit and the current tracked and
nonignored untracked files. It writes nothing. Inspect the output counts and
whether files were deferred as oversized. Files in `.gitignore` are not scanned
automatically; nested Git repositories and binary assets are inventory
boundaries, never implicit deletion candidates.

### Evaluation-output triage (based on the 1,946-path `overnight/` inventory)

The runner explicitly inventories files under these two exact prefixes **without
sending their contents to an LLM**:

- `overnight/architecture-confidence/` (974 paths in the operator's snapshot)
- `overnight/final-evaluation/` (879 paths in that snapshot)

Each existing file retains its SHA-256, path, and `EXCLUDED_EVIDENCE` status in
the separate checkpoint. This classification only avoids repetitively analyzing
historical evaluation material as application source. **It does not establish
that each file is generated, unused, or safe to delete.** If either tree
contains executable helpers or fixtures that require source review, audit those
separately before considering a cleanup proposal complete. The 32 files under
`overnight/architecture_acceptance/` and 32 under `overnight/results/` are NOT
automatically given that status; neither are `overnight/*.py` tools and tests.

Nested repository directories (for example `overnight/client-deep-windows/`)
are marked `EXCLUDED_DIRECTORY`, not falsely reported as missing. They are
preserved without recursive traversal; audit the nested repository separately
if desired. A genuinely absent path is still reported as `MISSING`.

The final synthesis receives a small grouped count plus up to three sample
paths for each protected category, rather than thousands of paths. Complete
inventory details are still available on disk. **No excluded path may be
promoted to a deletion candidate without a separate evidence-backed review.**

## First live test: one fresh Codex process

For LM Studio, use a model ID actually loaded into LM Studio:

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py `
  --scope all --local-provider lmstudio --model "YOUR-LOCAL-MODEL-ID" `
  --batch-size 1 --once
```

Or replace `lmstudio` with `ollama` and use an Ollama model ID. The controller
forces `codex exec --oss --local-provider ... --sandbox read-only` and ignores
user cloud-provider configuration. It never intentionally fails over to a
remote model; a local provider must be running and Codex must support it.

Review `cleanup-audit-local/AUDIT_PROGRESS_V2.json` and the matching response
under `cleanup-audit-local/raw/` if the first model attempt fails. The model
returns `{line, part}` references to numbered source units. Python checks the
current source hash and assigned chunk, then extracts exact source text. That
text proves only what appears at that location; it never proves deletion safety
or that a file has no consumers.

## Recommended OpenCode / LiteLLM route: vibe-fast

This path uses the existing OpenCode installation and `litellm/vibe-fast` alias.
It is a *different backend*, not a fallback inside Codex. The new
`.opencode/agents/cleanup-batch-classifier.md` is intentionally separate from
the existing `cleanup-auditor.md`, which is not modified. Its OpenCode V2
`permissions` list denies every tool, including shell, edits and subagents;
the runner verifies that the installed policy is byte-for-byte equivalent to
the reviewed template before starting.

The LiteLLM router may send source excerpts to a configured remote provider.
The controller cannot prove those routes are free, private or local. Check the
actual LiteLLM fallback rules and comply with the owner's data-sharing policy
before explicitly opting in with `--allow-configured-fallback`. This flag
does **not** alter LiteLLM's routing configuration or authorize paid usage.

To resume the failed Codex file with a single OpenCode model call:

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py `
  --scope all --backend opencode --model "litellm/vibe-fast" `
  --allow-configured-fallback --retry-failed --batch-size 1 --once
```

On `FILE BATCH: OK`, continue with small batches:

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py `
  --scope all --backend opencode --model "litellm/vibe-fast" `
  --allow-configured-fallback --batch-size 3 --max-work-items 100
```

Every call uses a new `opencode run --agent cleanup-batch-classifier` invocation
with `--model` and no `--continue`, `--auto`, or `--attach`. OpenCode stdout is
stored beside each raw response; its JSON must pass the same hash, source-line
and schema checks as Codex. The README describes an integration tested with
simulated CLI responses, **not yet live-tested with OpenCode 2.1.4**.

## Continue unattended

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py `
  --scope all --local-provider lmstudio --model "YOUR-LOCAL-MODEL-ID" `
  --batch-size 5 --max-work-items 100
```

Each new process starts without old conversational context. The disk state is
the only continuation memory. Increase `--max-work-items` if you want a longer
session; the script safely stops after that many model invocations. It does not
use `/new` or `/reset` commands. Re-running the same command resumes.

### Evidence validation and saved-response recovery

The validator accepts source-code findings when at least 80% of their evidence
references resolve inside the assigned, current-hash chunk. Markdown and
plain-text decision/task documents instead require at least 50% and references
to at least two distinct source lines (or one for a one-line/empty file).
Python extracts each exact source unit and records it as verified source
evidence; the model's purpose, confidence and classifications remain separately
grouped under `model_interpretation`. Existing quote-based raw responses remain
recoverable: Python verifies their quotes against source, then stores extracted
source text. Wrong path, hash, chunk index, line/part, source changes, or weak
evidence still fail. Source references establish location only, never deletion
safety.

For documentation, the model is instructed to provide **exactly two references
to different numbered source lines**. It does not need to reproduce Unicode,
punctuation or whitespace. If an attempt fails, the controller preserves that
chunk's validation error in its next fresh OpenCode/Codex request. The evidence
transport changed; source-hash and acceptance checks remain in place.

If you have a previous `REJECTED` response such as the `.gitignore` JSON that
contained only two blank evidence entries and one escaped-dot quote, first try:

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py --scope all --recover-last
```

This does **not** contact Codex, OpenCode or LiteLLM. It validates the latest
saved `raw/source-*.json` against the current source and atomically checkpoints
the recovered finding. Older checkpoints without `last_source_output` use the
most recently modified raw source response. An older checkpoint whose last
pointer was recorded before an interrupted model call also falls back to the
newest existing response. New model calls track the in-flight path separately
and update `last_source_output` only after an actual response file is saved.
A replay does not retry models or
silently bypass hash/evidence checks; a failure leaves progress unresolved.

After a successful recovery, continue the OpenCode batch run without
`--retry-failed` unless other files are in `FAILED` status.

For multiple failed responses, recover an **explicit** saved response filename
from `cleanup-audit-local/raw/` one at a time. Do not pass a path, only a
`source-*.json` basename:

```powershell
py -B .\cleanup-audit-local\Resume-CleanupAudit.py `
  --scope all --recover-raw "source-4f99df6d93e7-2026-11-01T19-58-49.741178+00-00.json"
```

Each replay verifies the recorded path, chunk index, current file hash and
literal source lines. It never needs an OpenCode model or cloud routing flag.
The `recovered_chunks` counter counts accepted **chunks**, not files. A file
becomes `VERIFIED` only after every one of its chunks is verified. For example,
`APPROVALS_TOMORROW.md` may remain `FAILED` after recovering chunk 1 if chunk
2 is still pending. Inspect `AUDIT_PROGRESS_V2.json` for per-chunk status.

If large newly discovered source files are deferred, run a dry-run with a
larger limit and then continue using e.g. `--max-source-bytes 1048576`. Each
large text file is processed in numbered, bounded excerpts. Binary assets are
inventoried separately for reference review.

After reviewing a `FAILED` item and its raw output, use `--retry-failed` for an
explicit new retry allowance. The controller now keeps already `VERIFIED`
chunks and retries **only** unresolved chunks from that file; it does not throw
away a recovered chunk. No automatic infinite retries are performed.

For newly discovered tracked/untracked files, `New file discovered; no previous
finding` indicates their first inventory. It does not mean someone edited a
previously audited file. `Content changed; old finding is historical only`
is reserved for a file with an actual prior hash or finding.

PowerShell wrapper (optional, if your execution policy permits):

```powershell
pwsh -NoProfile -File .\cleanup-audit-local\Resume-CleanupAudit.ps1 -DryRun
```

The direct Python commands above avoid the PowerShell script-execution-policy
issue entirely.

## Outputs and interpretation

- `CLEANUP_LOG.md`: original historical prose preserved; only a marked,
  machine-maintained checkpoint block is updated.
- `AUDIT_PROGRESS_V2.json`: current inventory, source SHA-256, chunk attempts,
  resume point and synthesis receipts. Does not modify `CLEANUP_MANIFEST.json`.
- `CLEANUP_REFERENCES.json`: positive literal full-path references. Missing
  matches **never prove** a file is unused.
- `findings/SYNTHESIS.md`: owner-reviewable structural cleanup proposal with
  API/regression risks and a recommended sequence. This is **not** permission
  to delete or refactor anything.
- `raw/`: original model responses and exit diagnostics, helpful for recovery.

Five-source synthesis groups are combined into bounded rollups before the final
repository-wide synthesis to keep context usage under control. Changed files or
findings invalidate the corresponding synthesis checkpoints, not the historical
evidence. Check the repository's current plan before treating a proposed task
board or agent runner as an architectural decision or deployed integration.

## Safety notes

No model process was executed while this package was developed. Regression
tests use a simulated model and temporary Git repositories. The PowerShell
wrapper has not been runtime-tested on Windows in this environment. Verify
your local model route and test a single batch before leaving the run unattended.
