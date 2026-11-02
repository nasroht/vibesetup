# VibeSetup — Autonomous Overnight Mission

**Mission:** Decide, using reproducible evidence, whether `vibe-fast` and `vibe-deep` deserve continued maintenance as local coding tools; fix verified infrastructure faults and, where justified, compare replacement models. Do not spend the night polishing infrastructure without measuring coding value.

**Operator context:** One user, no other expected users for approximately the next 10 hours. Temporary service interruption, model unloading/reloading, and supervised-by-automation restarts are permitted during this window. The operator is asleep: **do not wait for interactive replies**. Work within the bounds below, record anything requiring approval, and continue independent tasks. Codex permissions/sandbox restrictions remain authoritative; never bypass a denied permission.

**Inputs:** Read `AGENTS.md` (or `agents.md`), the latest `CODEX_REPORT.md`, the current repository state, model inventory, dispatcher, LiteLLM routing, evaluation harness, and relevant startup scripts. The latest external handoff, *Phase 3A final deployment readiness* (2026-10-28), reports a prepared but **not deployed** image API binding fix, 25 passing offline security tests, and remaining SYSTEM/ACL risks. Confirm actual local repository state before relying on that handoff. Existing uncommitted changes belong to the user; preserve them.

## Success criteria and decision framework

By the end, deliver evidence-backed verdicts for **each** alias:

- **KEEP — agent-capable:** stable coding/tool workflow with acceptable accuracy and latency, compared with cloud baseline if one is already available at no incremental cost.
- **KEEP — narrow utility:** worthwhile for autocomplete, simple edits, summaries, or other bounded tasks, but not autonomous coding.
- **REPLACE CANDIDATE:** another locally runnable model materially outperforms the incumbent on the same tests without unacceptable operational cost.
- **RETIRE FROM CODING:** capability/reliability/maintenance cost does not justify routine use.
- **INCONCLUSIVE:** missing evidence; specify the smallest next test.

Report task success rate, tool-call success, complete-response rate, p50/p95 latency where sample size permits, first-token latency if measurable, tokens/sec if available, startup/swap time, GPU/RAM pressure, and failure categories. Do not present small-sample results as statistically definitive. Separately report **model quality**, **serving/routing reliability**, and **agent integration**. Count cloud fallbacks as contamination, not local successes.

## Autonomy boundaries

**Authorized during the overnight window:** read-only inspection; repository edits in scope; offline tests; bounded local inference; temporary local model unload/load/swap; restart/recover VibeSetup inference, gateway, dispatcher, image and WebUI processes when needed; temporarily interrupt GPU/media workloads; controlled service diagnostics; creation of local diagnostic fixtures and reports. Prefer reversible changes, snapshot relevant configuration first, and restore normal service operation before finishing. A service restart is not permission to reconfigure firewall, Tailscale, identities, ACLs, scheduled-task principals, or remote access.

**Not authorized without fresh explicit approval:** bypassing Codex sandbox or privilege prompts; firewall/Tailscale/SSH changes; changing service identities or permissions; enabling unauthenticated remote command actions; exposing a new listener to LAN/internet; deleting user data/models; force-reset/clean of Git; rewriting unrelated files; unattended paid cloud/API use; changing subscriptions; uploading source, prompts or secrets externally; installing untrusted software; model downloads outside the authorized limits below; production security deployment unless separately and explicitly approved in this chat/session. The Phase 3A report's *GO* is an engineering readiness verdict, **not** user approval to deploy.

**Safety stop:** If a task requires approval, put it in `APPROVALS_TOMORROW.md` with exact proposed action, rationale, risk, rollback, and expected benefit. Continue another safe task. If a service fails to recover after two bounded attempts, stop changing that service, document diagnostics, and move on. Preserve SSH/Tailscale access. Never disable safety controls to make a benchmark pass. Do not silently restore the old wildcard-bound image API if security remediation is later approved and fails.

**Model download authorization — explicitly approved by operator (2026-10-28):** The operator has unmetered 1000 Mbit fiber and ample SSD capacity on the M2 machines. You **may autonomously download and benchmark replacement local model weights overnight**, without asking again, subject to these safeguards:

1. First measure the incumbents and check installed/cached alternatives; downloads must answer a specific capability or reliability hypothesis, not become model collecting.
2. Select at most **three new model variants total** across both hosts for this run. Record exact repository, immutable revision when available, quantization, license, approximate transfer/disk footprint, expected RAM/VRAM/context fit, and reason for selection **before downloading**. Prefer reputable original publishers and established model registries; verify integrity via published hashes or the serving tool's verified cache mechanism where available.
3. Choose models that plausibly fit **Windows RTX 5080 16 GB VRAM** or **Mac M2 Pro 32 GB unified memory**, allowing headroom for the OS, KV cache and inference runtime. Avoid variants requiring substantial CPU offload or swap unless explicitly testing that tradeoff. Don't use untrusted install scripts or execute model-repository code (`trust_remote_code`) without separate approval. Model weights only; package/runtime installations remain subject to existing boundaries.
4. **No metered cloud inference, paid API use, source-code upload or telemetry opt-in.** Public model-weight downloads are authorized network traffic; do not upload user prompts, repository files, keys or logs. Honor licenses and gated-model access requirements; if login/acceptance is required, queue it for tomorrow rather than bypassing it.
5. Download **one candidate at a time**, with bounded retries and a free-space check. Keep at least **100 GB free per destination volume** after projected downloads (or 20% free if greater). Do not delete existing models to make room. Cap aggregate *new* weight downloads at **100 GB** overnight; list any additional candidates for approval tomorrow. No arbitrary model-download timeouts if progress is healthy, but abort repeated failures.
6. Compare candidates with the same objective coding/tool tests as the incumbents; record load time, token throughput, completion rate, tool behavior, memory pressure and stability. A candidate does not replace the default alias solely because it downloads successfully. Keep production aliases unchanged unless a separate reversible, validated configuration change is explicitly within the plan.
7. If the remaining Codex session budget is short, prioritize completed A/B results over downloading the full shortlist. Document partial downloads and cache paths without deleting unrelated data.

This authorization supersedes earlier "no new model downloads" language in this plan, **but does not authorize unrelated software installation, destructive cleanup, privileged security changes or production security deployment**.

**Time and compute budget:** Aim for a useful result in **up to six hours of active work**, leaving time to recover services and write reports. Limit initial live testing to ~30 minutes per alias, then extend only when results identify a concrete question. Prefer 3–5 repetitions per representative task first; expand selectively. Cap each individual inference request (e.g. 120 seconds fast / 300 seconds deep, or a documented safer budget); prevent infinite retry loops. Use local-only routing; disable/verify absence of cloud fallback before every benchmark. Avoid running high-VRAM image/video jobs concurrently with model comparisons. If the Codex session or usage limit stops work, preserve checkpoint artifacts so the next session can resume.

## Crash-safe checkpoint and resume protocol (mandatory)

Codex usage limits may end the session abruptly. **Do not rely on conversation memory or a background timer.** At startup, inspect `overnight/CHECKPOINT.md` and `overnight/results/` before executing any stage. If a checkpoint exists, verify its claimed state against actual files/services and **resume the first incomplete step**, rather than restarting the audit. If no checkpoint exists, initialize it before Stage 0.

**Checkpoint after every meaningful unit of work** (completed benchmark batch, model download, configuration change, test run, service restart), and at least before any long-running operation. Write `overnight/CHECKPOINT.md` atomically where practical (write temporary file then rename), keeping it short and self-contained:

- Last updated timestamp, current stage, completed step IDs, next exact action and command, and any blockers.
- Git branch, HEAD and dirty files; list files Codex itself changed separately from pre-existing user edits. Never reset the working tree to resume.
- Host/service state: models loaded, endpoints/ports, intentional outages, temporary configuration, and how to restore safe operation.
- Download state: model IDs/revisions, cache paths, bytes/size, completed/partial status; do not redownload complete verified weights.
- Results paths and counts, fixture versions, backend identity, and what tests remain. Append immutable per-run results; never overwrite prior evidence or treat partial runs as passes.
- Approval queue links and explicit authorization boundaries still in effect.
- **Recovery-first instruction** if the next session starts with an unhealthy service or a maintenance gate present.

Use a separate `overnight/WORK_LOG.md` for append-only detailed commands/results if needed. Mark a stage COMPLETE only when its acceptance checks have passed; otherwise mark PARTIAL or BLOCKED. Before modifying a live service, save enough configuration and state to undo the change without assuming a Codex session survives. Do not launch unsupervised long-running work that would be unsafe if Codex stopped immediately.

**Resume command for a new Codex session:** read `AGENTS.md`, `PLAN.md`, `overnight/CHECKPOINT.md`, `overnight/RESULTS.md` if present, and `APPROVALS_TOMORROW.md`; inspect current runtime state; reconcile interrupted operations; resume the next incomplete authorized task. Do not ask the operator to restate the plan. If the original maintenance window has expired, do not assume disruptive operations are still authorized: restrict work to safe inspection/offline tests and queue further downtime for approval. Stop when the mission is complete or when the remaining tasks require approval.

**Usage-limit contingency:** If Codex displays a remaining-budget warning or approaches a known cutoff, immediately stop launching new benchmarks/downloads, finish the current safe operation, checkpoint, perform bounded service recovery, and write a provisional `overnight/RESULTS.md`. If the limit arrives without warning, the next session uses the checkpoint and reconciles reality. **No automatic restart is guaranteed**; the operator must start/resume Codex when the plan's usage allowance becomes available again.

## Execution order — do not turn this into an endless audit

### Stage 0 — Baseline and checkpoint (target: 15–25 minutes)

1. Inspect `git status`, working-tree changes, current services, model identifiers, quantization, context, GPU/RAM availability, endpoint bindings, gateway/dispatcher routes and versions. Do not overwrite unrelated changes.
2. Record a redacted baseline in `overnight/baseline.md`, including process identity, active model, known service URLs (no credentials), and any existing benchmark traces.
3. Create `overnight/progress.md`, `overnight/CHECKPOINT.md`, and `APPROVALS_TOMORROW.md` immediately. Update progress at each stage so work survives interruption.
4. Ensure no unattended tests use paid/cloud fallback. If local-only routing cannot be established reliably, test direct backends and mark gateway comparisons blocked rather than contaminating results.

### Stage 1 — Measure what is broken (target: 45–75 minutes)

Build or improve a small **opt-in, local-only** evaluation harness; reuse existing `eval/` work where sound. Include a fast offline fixture suite. Do not spend hours designing a generalized framework.

For both aliases, run identical representative tasks: (a) short Lua edit, (b) small Go function with tests, (c) multi-file reasoning/editing, (d) JSON/structured-output compliance, (e) native tool-call round trip if supported, (f) bounded agent-style tool/edit/test loop in a disposable copy. Add one user-representative coding failure if existing logs/fixtures contain it; never invent a historical failure.

Compare as available: direct model endpoint -> Mac dispatcher (deep) -> LiteLLM alias -> actual coding client/agent. Record backend attribution, request parameters, streamed terminal marker, finish reason, token counts, error type, wall-clock time and test results. Ensure completion/attribution before scoring. Distinguish model refusal, wrong code, missing tool calls, routing failure, timeout, truncated stream and infrastructure restart. Save machine-readable results under `overnight/results/`.

### Stage 2 — Fix only verified high-impact causes (target: 60–90 minutes)

Prioritize defects that demonstrably affect results:

- Dispatcher swap lock released before inference completion / concurrent model unload.
- Context configuration drift (24,576 vs 32,768), actual loaded context and output reserve.
- GPU guard readiness / model residency and lifecycle after restart.
- LiteLLM routing/fallback identity and standby route mismatch.
- Client renderer dropping OpenCode limits, MCP tool/history mismatch, or streaming/timeout incompatibility.

For each fix: reproduce a failing test first, implement the smallest reversible repository change, run offline tests, then repeat the relevant live test. Do not broadly refactor or deploy unrelated components. You may restart/reload local inference/gateway services during the window to validate approved-in-scope changes. **Any deployment/sync that would alter security perimeter, privileges, firewall, Tailscale or unrelated production services goes to tomorrow's approval queue.** If a code change cannot be safely applied to the live runtime without such a deployment, evaluate in an isolated test process and mark live validation pending.

### Stage 3 — Re-benchmark and compare alternatives, including approved downloads (target: 60–120 minutes)

Run the same tests after fixes, with comparable prompt, temperature, context, output budget, and concurrency. Repeat a subset to detect flakiness. If a suitable alternative model is **already installed or newly downloaded under the authorized gate**, test it against the incumbent on the same tasks, noting quantization, memory use, load time and serving compatibility. Do not assume a newer/larger model is better or that a published benchmark transfers to this machine.

For replacements not installed, shortlist at most three new variants across both hosts, then download and test the strongest justified candidates within the authorization limits above. Record exact model/version/quantization, hardware fit, tool-calling support, license, download size and test commands. Do not spend the entire remaining session downloading weights; prioritize finished comparative results. If no candidate is clearly viable, say so.

### Stage 4 — Recovery and handoff (reserve: 30–45 minutes)

1. Stop temporary benchmark clients and clean up only disposable test processes/files.
2. Return the intended services to their documented baseline configuration, unless a validated, reversible improvement is safe to retain. Do not roll back the user's unrelated changes.
3. Check basic health of Windows/Mac inference endpoints, LiteLLM, dispatcher, Tailscale SSH and image/WebUI endpoints as applicable. Note any intentionally stopped service.
4. Write `overnight/RESULTS.md` with a compact before/after comparison table and **one verdict per alias**. Include what was changed, tests passed/failed, resource impact, confidence and limitations.
5. Write `APPROVALS_TOMORROW.md` ordered by **impact on coding utility**, with checkboxes and exact scope/commands, risks, downtime and rollback. Include the prepared Phase 3A image API deployment as a **separate security item** if still pending; do not let it displace the model decision.
6. Update `CODEX_REPORT.md` **once**, as a concise, self-contained handoff (~1,000–1,500 words) based on already collected evidence. Avoid long Windows command-line writes; use a file patch or a short script/streaming write. No rescans solely for reporting.
7. End with a short terminal summary pointing to the three files and a clear recommendation for tomorrow. **Do not ask the sleeping operator a question; stop.**

## Decision priorities

Spend at least **70% of effort** on model usefulness, routing reliability, agent tool execution and comparative testing. Spend at most **30%** on supporting infrastructure. A model that works for tiny Lua edits but fails agent loops should be classified as narrow utility, not general coding. If both models remain poor after bounded, evidence-backed fixes, explicitly recommend removing them from the default coding path while keeping local media/research components if useful.

## Output files

- `overnight/CHECKPOINT.md` — authoritative resume state and next action.
- `overnight/progress.md` — chronological progress and blocked items.
- `overnight/baseline.md` — redacted current-state snapshot.
- `overnight/results/` — reproducible commands, fixtures, traces, machine-readable metrics.
- `overnight/RESULTS.md` — final evidence and keep/replace/retire decisions.
- `APPROVALS_TOMORROW.md` — actionable, prioritized requests for operator approval.
- `CODEX_REPORT.md` — concise latest handoff; overwrite once at completion.

**Start now. Work autonomously within these bounds, checkpoint frequently, and favor a defensible model decision over a perfect infrastructure.**
