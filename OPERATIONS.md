# VibeSetup operations

## Image clients — repository safety gate, NOT deployed

`templates/apps/vibe-img.ps1` and `templates/apps/vibe-image.ps1` (with shims in `adapters/os-windows/`) now remove all-model eviction/shared-server stops. Their first live admission call throws until guard/image ownership coordination is validated. `-DryRun` returns a plan before notifications, GPU queries or output/archive writes. No automatic failover or timed model restoration is promised. This deliberately suspends live generation in the prepared sources; it is not functional image acceptance or deployment readiness.

The deployed `C:/Scripts` copies are unchanged and still contain the legacy unsafe lifecycle. Do not invoke them as tests. No live generation or service/guard modification occurred. Unit001 and its new AST/extracted-function regression passed; do not rerun completed checks just to resume. Unit002 now provides12 synthetic contract tests, including20 cooperative interleavings. Its reference model has no real Windows lock, durable filesystem journal or process-identity adapter; supplied ExitProof objects are synthetic evidence. A nonparticipating loader intentionally bypasses the model. Unit003 finalized the offline safety package and records unresolved production load-path/adapter coverage. The separate image-live-admission item is BLOCKED; image gates remain closed and no image deployment is accepted. Source backups/result are under `archive/overnight/architecture-confidence/evidence/originals/image-lifecycle-001/` and `archive/overnight/architecture-confidence/results/image-lifecycle-ownership-review-001.json`.

## Codex scheduler — ACTIVE, waiting for the next anchored slot

Task `VibeSetup-Codex-ArchitectureConfidence` is enabled/Ready as the existing user, **Interactive/Limited**, no password or elevation. Original anchor2026-10-29T23:20:00Z (Oct30 00:20 Oslo) is unchanged; indefinite PT5H has no daily reset. The original00:20 occurrence was missed while installation remained disabled. First allowed active slot: **2026-10-30 05:20 Europe/Oslo**. Next six: Oct30 05:20,10:20,15:20,20:20; Oct31 01:20,06:20 CET. Native exported trigger has an explicit equivalent00:20+01:00 offset and no repetition duration or end boundary.

`activation_not_before_utc` in `archive/overnight/architecture-confidence/scheduler/config.json` prevents a missed-trigger catch-up from starting a mission during installation. The timer phase never resets at midnight, login, reboot or DST; wall-clock offsets can shift at DST while elapsed intervals stay five hours. StartWhenAvailable plus a user-login catch-up checks only the latest due slot; recorded slots are not replayed. Login is required; logged-out/pre-login execution is not provided. Windows can delay catch-up (normally around10minutes); this is not exact-time execution while asleep/offline.

The task runs PowerShell7 `scripts/run_codex_worker.ps1`, which launches existing Python and `scripts/codex_mission_worker.py`. The actual model command is:

```text
codex exec --sandbox workspace-write --json --color never -c forced_login_method="chatgpt" -c approval_policy="never" -m gpt-6.1-sol -C <owned-workspace> --output-schema <schema> --output-last-message <final.json> -
```

Prompt arrives on stdin. Saved ChatGPT subscription auth is required; API-key/billing environment overrides are removed from children only. No interactive resume, --last, provider switch, global auth/security change or OpenCode scheduler is used. Fresh exec resumes mission state from snapshot inputs, not conversation memory.

Low-credit bound: **continuous eligible implementation work per run**, up to10minutes per Codex child and15minutes total worker budget; reserve at least60seconds before starting another unit. Authorized source edits occur in the real repository. Parent worker owns atomic root checkpoint/ledger/operation updates and independent test commands. PASS requires implementation and validation. Honor mission-write.lock and active resource owners; arbitrary uncooperative editors are not technically constrained by advisory locks. Kernel singleton, Task Scheduler IgnoreNew and owned PID+creation/terminal-event reconciliation prevent duplicate scheduled work without inspecting interactive Codex activity. Unknown leftover turns fail closed and require reconciliation; never clear a marker merely because a PID disappeared. Only the worker's exact child handle can be terminated on timeout; no process-tree/shared-server kill.

Ledger-v2 selection obeys NOT_STARTED, P0/P1/P2 order and canonical PASS prerequisites, skips owned/completed/failed/blocked tasks, and moves to independent work on resource conflict. Per-resource leases and pre/post input hashes protect staged work. Root instruction files are read but never copied as AGENTS.md; staged instruction text uses .instructions.txt. Root checkpoint/ledger stay authoritative, with per-run snapshots, completion index and checkpoints linked from the resume header.

Evidence under `archive/overnight/architecture-confidence/scheduler/`: `continuous-acceptance.json` (24 prior offline tests plus new policy/continuation checks), `continuous-native-dryrun.json`, `continuous-activation-verification.json`, schedule/DST evidence, native overlap/final dryrun, saved actual subscription/read-only isolation smoke, `acceptance.json`, `task-active.xml`, `activation-verification.json`, and `final-validation.json`. Persistent registration was independently read through Task Scheduler COM; physical reboot was NOT tested because interactive Codex must be preserved. No real mission was launched during installation; first permitted launch waits for its slot.

Status: `Get-ScheduledTask -TaskName VibeSetup-Codex-ArchitectureConfidence`; details: `Get-ScheduledTaskInfo -TaskName VibeSetup-Codex-ArchitectureConfidence`. Manual start: `Start-ScheduledTask -TaskName VibeSetup-Codex-ArchitectureConfidence` (still respects future-slot and already-recorded-slot guards). Disable: `Disable-ScheduledTask -TaskName VibeSetup-Codex-ArchitectureConfidence` (does not interrupt a running review). Do not replay registration or activation scripts on the owned live task.

Logs/checkpoints: `scheduler/runs/<run-id>/summary.json`, `CHECKPOINT.json`, and per-unit `checkpoint.json`, `events.jsonl`, `stderr.log`, `final.json`. `scheduler/completions/<unit-id>.json` records staged outcomes; inspect these before repeating a review. Real repository workspace-write is authorized. Only declared work-unit resources may change; protected instructions and historical evidence are forbidden. No statement of global external-client locking or actual reboot acceptance is implied.

Rollback: verify exact task/SID/action against receipt/XML, disable only this owned task, and restore the saved DryRun action if needed. Keep the conservative not-before gate and original anchor. Leave guard, models, private profiles and interactive sessions untouched. Source/doc originals are under `archive/overnight/architecture-confidence/scheduler/activation-originals/`; do not reset Git or clean evidence.

## Windows recovery-only guard — deployed and active

The canonical guard bundle is deployed to `C:/Scripts`: `gpu-guard.ps1`, `guard-lifecycle.ps1`, `guard.miniwin.json` and the compatibility `vram-guard.ps1`. Source and runtime hashes match. It keeps the original Qwen3-14B Q4_K_M at24576 context/parallel1; aliases and Mac30B remain unchanged. No broad setup/deploy script was run.

**Task:** `VibeSetup-RecoveryOnly-Guard`, existing `miniwin\nasroht` identity, Interactive logon type, Limited privileges, no stored password. Triggers: current-user login plus an indefinitely repeating five-minute timer; IgnoreNew prevents duplicate instances, execution time has no limit. The actual task process owner SID was verified. This is unattended **after login**, including a locked interactive session; it does not provide pre-login boot recovery. It waits for the existing LM Studio loopback API and never starts/rebinds/stops the server. Scheduling across logout/reboot was not exercised.

The observer keeps running during ordinary inference, workload deferral and low-memory deferral. It loads only the configured incumbent when no models are resident, enough VRAM is available and no detected competing workload exists. It never unloads any model, stops a server, touches unrelated Python processes or enables fallback. Existing models are not adopted as owned. Snapshot checks are not a universal cross-client atomic scheduler; other/manual image launchers still require separate lifecycle review.

Success requires exact key/identifier/quantization/context/parallelism and idle/unqueued state, a direct loopback32-output-token/20-second inference canary with matching model, READY content and completed finish reason, then metadata revalidation. CLI and output waits are bounded. Before loading, a flushed atomic `<log_file>.recovery-pending.json` records the operation. Failed/late loads retain the marker; later launches refuse recovery until actual state is reconciled. Never clear it based on elapsed time alone. No automatic rollback deletes models.

**Live evidence:** initial001 failed strictly because the model returned `READY.`. Diagnostic002 retained that response. Clarifying the prompt, without relaxing output validation, produced passing source003 and deployed004 checks. Observation005 proved the running task survived an ordinary inference. Controlled named-incumbent recovery006 proved the task restored the same14B/24k/parallel1, verified inference and cleared the marker. Both gateway aliases also passed bounded streaming canaries with expected local backend attribution. No9B or32k experiment ran.

Read-only checks: `Get-ScheduledTask -TaskName VibeSetup-RecoveryOnly-Guard`, `Get-ScheduledTaskInfo -TaskName VibeSetup-RecoveryOnly-Guard`, `lms ps --json`, and `Get-Content C:\Scripts\gpu-guard.log -Tail 10`. Task result267009 denotes currently running, not a failure. `pwsh -NoProfile -File C:\Scripts\gpu-guard.ps1 -Once` is a bounded existing-incumbent acceptance check that cannot load an absent model; do not launch it alongside the observer merely for status, because the singleton may exit without another canary.

**Rollback:** first verify the task name, action, user SID and owned process against `archive/overnight/architecture-confidence/evidence/guard-task-activation-001.json` and the active XML under the mission directory. Stop/disable/unregister only this newly created task when rollback is intended; never blanket-kill PowerShell or Python. If a load is pending, reconcile actual residency and its marker before further mutations. The scoped file originals and before/after hashes are in `archive/overnight/architecture-confidence/evidence/guard-bundle-deploy-001.json`. Restore those exact files only while the task is inactive, and do not execute restored legacy code containing unload-all/server-stop logic. A newly added shared module may be removed only if unchanged and no longer referenced. Keep incumbent/server/aliases intact.

The first registration verifier rejected Task Scheduler's short username; the task was disabled, the account resolved to its intended SID, and full intent verified before enabling. The original error and correction remain in evidence. A narrow registration helper is retained under the mission directory; it refuses replay if its receipt exists and is not a broad installer.

Deployment reconciliation: `archive/overnight/architecture-confidence/results/deployment-reconciliation.json` lists every nonignored Git delta, mapped source/destination hashes and classifications; `archive/overnight/architecture-confidence/results/deployment-activation-plans.json` lists exact pending dependencies/effects/rollback/acceptance. Paths are under `archive/overnight/architecture-confidence/`. Non-elevated Windows enumeration cannot establish all hidden SYSTEM tasks/services; a privileged read-only inventory is still needed to close that visibility gap. Mac private profiles were preserved; line-ending-only differences did not trigger redeployment.

Do not activate ComfyUI wildcard/CORS listeners, image security changes, standby gateways, experimental profiles or the blocked32k supervisor as part of this guard rollout. Cheat sheets still advertise incorrect cloud-fallback/context claims; do not deploy them unchanged. No private config, firewall, Tailscale, SSH, package, model weight or security control changed.

## Execution-policy block and verified recovery state

The active mission is blocked at a rejected supervisor launch, not awaiting a repeat user approval. Read [the checkpoint](archive/overnight/architecture-confidence/CHECKPOINT.md), state/operations/changes/baseline JSON and `archive/overnight/architecture-confidence/evidence/execution-policy-block.json`. Do not use another runner to evade that rejection. No003 model journal exists and no runtime operation is active.

Both original models and normal client/gateway configuration are restored; final baseline inference passed. Completed candidate windows001/002 must never be replayed. Window003 is prepared only. The current user instruction forbids retrying that launch or using another executor; no further policy diagnosis without new evidence. Successful mocks and source preparation are not live acceptance.

Timeout cleanup must call `opencode api session.interrupt --param sessionID=<exact-owned-ID>` before stopping an owned CLI; CLI termination alone leaves shared-server work running. Never interrupt another session or blanket-kill processes. Restore only the original model/client/gateway recorded in the operation journal, with a maximum of two failed recovery attempts. Credential-bearing originals stay in private host state directories; do not copy them into this repository.

The deployed `C:/Scripts/vram-guard.ps1` now delegates to the repaired recovery-only guard. Its pre-deployment backup contained the conditional `run-admin.ps1` bootstrap; never execute that historical backup. No image/WebUI command action was invoked. Use the new task and current recovery journal, not historical startup procedures.

## Current architecture-confidence recovery

The active mission resumes from [architecture-confidence/CHECKPOINT.md](archive/overnight/architecture-confidence/CHECKPOINT.md), `state.json`, `operations.json` and `changes.json` in that directory. Reconcile actual hosts and any active owner/journal before inference or changes. Existing service downtime/restarts and cached-model swaps are authorized by this new mission; the historical maintenance limits below describe a completed evaluation. Preserve both `vibe-fast`/`vibe-deep` and all AGENTS files.

A finite coding batch may be active: inspect `archive/overnight/architecture-confidence/evidence/incumbent-coding-batch.json`, the owned process and each current case `artifacts/progress.json`/`result.json`. Skip completed IDs. Windows context controllers restore the original14B at24576 in `finally`; inspect their unique journals and actual residency rather than replaying them. Recovery stops after two unsuccessful attempts. The candidate9B controller is prepared, not automatically approved evidence of a completed run; its journal will identify actual execution.

Security/network/SSH/identity changes, image remediation, downloads/packages and paid inference remain outside authorization. Private Mac rollback files stay on the Mac; never copy credential-bearing backups into Git.

## Inspect before acting

Read [agent rules](agents.md), [status](docs/status.md) and the [checkpoint](archive/overnight/CHECKPOINT.md). Inspect Git and preserve dirty work. Never run bootstrap, deployment, hooks or mesh synchronization merely to inspect or produce a report.

Read-only examples: `lms ps --json`, `git status --short`, `ssh mac 'hostname'`. Use PowerShell7 for Windows automation. Never print environment secrets or raw credential-bearing configuration.

## Approved evaluation lifecycle

The authorized comparison has concluded: all20attempts are recorded and both hosts restored. The scripts now refuse a21st attempt. Do not reopen a model window merely to resume the finished batch; inspect the checkpoint and request a new scoped decision for further inference. Existing journals remain recovery evidence, not deployment scripts.

The historical approval covered [the pinned final plan](docs/archive/2026-10-29-final-evaluation/FINAL_EVALUATION_PLAN.md), its downloads and temporary model/dispatcher maintenance. It is not continuing permission for inference or service changes during repository housekeeping. Full preparation and recovery requirements remain in that plan and its journals; do not replay completed controllers.

Baseline restoration targets (reverify against journal):

- Windows: `lms load qwen/qwen3-14b --identifier qwen3-14b --gpu max --context-length 24576 --parallel 1 -y`; verify Q4_K_M and health.
- Mac: `~/.lmstudio/bin/lms load qwen3-coder-30b-a3b-instruct-mlx --identifier qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 24576 --parallel 1 -y`; verify MLX4bit and embeddings. Restore dispatcher registration from its captured plist only if originally registered.

These are recovery instructions, not commands to run blindly. Unload only owned candidate IDs after requests drain. Never unload unknown models or kill processes by name. After two failed bounded recovery attempts, stop mutations on that host, checkpoint and report. Preserve SSH access throughout.

## Resume after interruption

Read stable [PLAN](docs/archive/2026-10-28-overnight-evaluation/PLAN.md), [final plan](docs/archive/2026-10-29-final-evaluation/FINAL_EVALUATION_PLAN.md), [checkpoint](archive/overnight/CHECKPOINT.md), [results](archive/overnight/RESULTS.md) and approval queue. Reconcile actual state. Recover an open host window first. Continue partial owned downloads after checking identity/hash/progress; never redownload verified weights or rerun completed scored case IDs. All AGENTS paths/content remain immutable, including fixture copies from earlier work.

The final evaluation checkpoint is COMPLETE. Historical progress/baseline documents are dated evidence, not the current task queue. Current work belongs in docs/status.md; completed model records stay unchanged.

## Separate security remediation

[Reviewed Phase3A procedure](archive/overnight/phase3a-readiness.md) stays at its active path. It is NOT approved for deployment in this mission. Failure recovery must retain secure code and gate the image service; never automatically restore an unauthenticated wildcard server. SYSTEM identities, writable service paths and broad Python firewall exceptions remain separate decisions.

## Startup and synchronization

Existing bootstrap/setup and sync scripts can deploy configurations, register tasks and refresh processes. Their existence is not authorization to execute them. Consult the explicit approval queue before running them. Historical full usage material is preserved in the manifested [README archive](docs/archive/2026-10-29-pre-final-evaluation/README.md).

Final recovery evidence is `archive/overnight/final-evaluation/restoration-health.json`; exact model/job snapshots and rollback commands are in `archive/overnight/final-evaluation/windows-journal.json` and `archive/overnight/final-evaluation/mac-journal*.json`. The Mac-local supervisor restores on coordinator EOF/deadline, unloads only owned candidate IDs after draining, checks the original plist hash, and globally caps recovery at two attempts. Native token counting reuses an existing Mac environment; no SDK/runtime package was installed. Never substitute a byte/4 estimate for the registered token allowance.

## Offline repository validation

Run from the repository root with Python and PowerShell7 already installed:

```pwsh
python -B scripts/check_repository.py --output docs/housekeeping/local-inventory.json
python -B -m unittest discover -s tests/security -p test_image_perimeter.py
pwsh -NoProfile -File tests/security/Test-ImageLauncher.ps1
python -B -m unittest discover -s archive/overnight -p test_renderer_limits.py
python -B -m unittest discover -s archive/overnight -p test_resume_results.py
```

These selected fixtures avoid production inference/deployment; the image launcher test mocks process/task effects. Do not replace them with recursive discovery over `archive/overnight/final-evaluation/`: that tree contains intentionally failed model output and preserved fixtures. Python AST checks do not import source or create bytecode. PowerShell parser and optional `bash -n` checks parse scripts without running them. YAML schema validation requires an already installed parser; do not install dependencies merely for housekeeping.

Generated cache and offline-control copies are ignored, not deleted. Housekeeping adds no ignore rules for scored runs, oracle evidence, manifests, journals or protected AGENTS files; the pre-existing `archive/eval/runs/*.jsonl` rule is unchanged. Hook source copies are intentional: the installer prefers templates and retains scripts as a fallback. Manual task-repair scripts and the archived-node guard retain their paths because external usage is unverified. Classification details are in `docs/housekeeping/2026-10-29/classification.json`.


Scheduler write activation2026-10-30: native disposable create/read/modify/assert/delete PASS (acceptance002); existing task enabled, same anchor/user/auth. First acceptance failed only on unnecessary nested pwsh alias; no policy bypass. Root writes use cooperative mission-write.lock and operation ownership; all participating agents must honor these. Scheduled children edit declared source/test resources, parent persists journals and runs registered validation. No deployments, AGENTS edits, security changes, downloads, paid API inference, model eviction or blocked32k retry. Current Stage1 MCP protocol implementation is eligible; Stage2 dispatcher cancellation follows.


Four-stage deployment2026-10-30: code/UI9assets deployed, actual dispatcher rollback/restore exercised. Mac backups: dispatcher .four-stage-20261030.bak and .four-stage-accepted-current.bak; MCP .four-stage-20261030.bak;3UI .four-stage20261030-ui.bak. Windows originals: `archive/overnight/architecture-confidence/evidence/four-stage-originals/`. Consult operation hashes before restore, preserve later changes. No guard/model reset. Exact denied unattended capabilities and proposed narrow grants are `archive/overnight/architecture-confidence/scheduler/narrow-access-proposal.json`; do not enable experimental proxy or network flags without explicit scoped permission/enforcement acceptance. Native client004/005, MCP006 and dispatcher007 evidence do not imply compaction/image/swap acceptance.
