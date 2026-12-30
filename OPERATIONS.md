> **2026-11-27 local-only + Google AI Pro standardization:** `miniwin` serves a 100% local LiteLLM gateway (`vibe-local` / `vibe-fast` gpt-oss-20b, `vibe-research` Tavily + Gemma 4 26B-A4B, `vibe-embed` Nomic Embed v1.5). OpenRouter and ChatGPT Plus OAuth are retired; cloud coding and reasoning run natively via Google AI Pro inside Antigravity. Mac hosts are clients. Earlier multi-provider descriptions below are historical; see [2026-11-04 deployment evidence](docs/migrations/2026-11-04-miniwin-routing-deployment.md).

# VibeSetup operations

## Image clients — repository safety gate, NOT deployed

`templates/apps/vibe-img.ps1` and `templates/apps/vibe-image.ps1` (with shims in `adapters/os-windows/`) remove all-model eviction and shared-server stops. Their first live admission call throws until guard/image ownership coordination is validated. `-DryRun` returns a plan before notifications, GPU queries, or output writes. No automatic failover or timed model restoration is promised. This deliberately suspends live generation in the prepared sources; it is not functional image acceptance or deployment readiness.

The deployed `C:/Scripts` copies are unchanged and still contain the legacy unsafe lifecycle. Do not invoke them as tests. No live generation or service/guard modification occurred. The separate image-live-admission item is BLOCKED; image gates remain closed and no image deployment is accepted. Historical reviews and original proofs are preserved in `archive/`.

## Codex scheduler — retired

Task `VibeSetup-Codex-ArchitectureConfidence` has been unregistered and retired by owner decision to eliminate dual-writer risks during the Kandev pilot. No active scheduler task is registered in Task Scheduler. Historical run summaries, task records, and completion traces are preserved in `archive/`.

## Windows recovery-only guard — deployed and active

The canonical guard bundle is deployed to `C:/Scripts`: `gpu-guard.ps1`, `guard-lifecycle.ps1`, `guard.miniwin.json`, and the compatibility `vram-guard.ps1`. Source and runtime hashes match. It keeps the production gpt-oss-20b (MXFP4) at 24576 context/parallel 1 (the model behind `vibe-local`/`vibe-fast`); gateway aliases are unchanged. Since the busy-preemption update it also unloads only allowlisted owned LLMs (`evict_models`, when `evict_on_busy` is true) while a game or ComfyUI/FLUX job runs, and reloads the production model afterwards; it still never starts, stops or rebinds the LM Studio server.

**Task:** `VibeSetup-RecoveryOnly-Guard`, existing `miniwin\nasroht` identity, Interactive logon type, Limited privileges, no stored password. Triggers: current-user login plus an indefinitely repeating five-minute timer; IgnoreNew prevents duplicate instances, execution time has no limit. This is unattended **after login**, including a locked interactive session; it does not provide pre-login boot recovery. It waits for the existing LM Studio loopback API and never starts, rebinds, or stops the server.

The observer keeps running during ordinary inference, workload deferral, and low-memory deferral. It loads only the configured incumbent when no models are resident, enough VRAM is available, and no detected competing workload exists. It never unloads any model, stops a server, touches unrelated Python processes, or enables fallback. Existing models are not adopted as owned.

Success requires exact key/identifier/quantization/context/parallelism and idle/unqueued state, a direct loopback 32-output-token/20-second inference canary with matching model, READY content, and completed finish reason, then metadata revalidation. Before loading, a flushed atomic `<log_file>.recovery-pending.json` records the operation. Failed/late loads retain the marker; later launches refuse recovery until actual state is reconciled.

**Read-only checks:**
```pwsh
Get-ScheduledTask -TaskName VibeSetup-RecoveryOnly-Guard
Get-ScheduledTaskInfo -TaskName VibeSetup-RecoveryOnly-Guard
lms ps --json
Get-Content C:\Scripts\gpu-guard.log -Tail 10
```
Task result `267009` denotes currently running, not a failure. `pwsh -NoProfile -File C:\Scripts\gpu-guard.ps1 -Once` is a bounded existing-incumbent acceptance check that cannot load an absent model; do not launch it alongside the observer merely for status.

**Rollback:**
Stop, disable, or unregister only this task if rollback is intended; never blanket-kill PowerShell or Python processes. If a load is pending, reconcile actual residency and its marker before further mutations. Restore scoped file originals only while the task is inactive, and do not execute legacy code containing unload-all or server-stop logic. Keep incumbent, server, and gateway aliases intact.

## Historical evaluations & baseline restoration targets

Authorized model comparison batches and architecture-confidence investigations have concluded. Both hosts have been restored to their production baselines:

- **Windows:** `lms load openai/gpt-oss-20b --identifier gpt-oss-20b --gpu max --context-length 24576 --parallel 1 -y`; verify MXFP4 and health.
- **Mac:** `~/.lmstudio/bin/lms load qwen3-coder-30b-a3b-instruct-mlx --identifier qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 24576 --parallel 1 -y`; verify MLX 4bit and embeddings.

These are recovery targets, not commands to run blindly. Unload only owned candidate IDs after requests drain. Never unload unknown models or kill processes by name. Historical benchmark plans, trial controller scripts, and run journals are archived under `archive/` and `docs/archive/`.

## Inspect before acting

Read [agent rules](agents.md) and [status](docs/status.md). Inspect Git and preserve dirty work. Never run bootstrap, deployment, hooks, or mesh synchronization merely to inspect or produce a report.

Read-only examples: `lms ps --json`, `git status --short`, `ssh mac 'hostname'`. Use PowerShell 7 for Windows automation. Never print environment secrets or raw credential-bearing configuration.

## Repository validation

Run from the repository root with Python and PowerShell 7:

```pwsh
python -m unittest discover -s tests
pwsh -NoProfile -File tests/security/Test-ImageLauncher.ps1
```

These fixtures avoid production inference or intrusive host modifications; the image launcher test mocks process and task effects. Do not invoke historical or archived scripts during active validation.
