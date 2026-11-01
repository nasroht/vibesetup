# Current authorization — final evaluation approved

The latest user explicitly approves FINAL_EVALUATION_PLAN.md, two pinned Qwen3.8 downloads/integrity checks, <=20 isolated scored runs, model swaps/restoration, Mac dispatcher pause/restoration and separate fresh Windows60min/Mac90min windows. Old overnight expiry and earlier pending-evaluation labels below are superseded. Approval is recorded with the plan hash in overnight/final-evaluation/authorization.json. It does NOT approve production aliases, firewall/Tailscale/SSH/identities/global security/runtime packages or the separate image remediation. All AGENTS paths/content are immutable. Documentation consolidation is approved with reversible manifests.

# Decisions after resumed overnight evaluation

Read overnight/RESULTS.md and CODEX_REPORT.md. Investigation complete; no operation awaits interactive approval. Original228scored cases and dependent continuation are preserved. Production defaults unchanged.

## Production architecture acceptance — NO-GO; new gate

See ARCHITECTURE_ACCEPTANCE.md and overnight/architecture_acceptance/summary.json. Guarded installed-client native routes work; the ordinary production architecture is NOT accepted. No live settings changed.

- [ ] Review scoped local-only routing/provenance changes. Production fast/deep permit local/cloud fallback; research pools both local and cloud under ONEgroup. Explicit per-request controls were tested, but normal requests are not guarded. Retain intentional cloud aliases; do not infer cloud refusal from client egress rules.
- [ ] Approve a targeted Mac client-state reconciliation only after confirming server ownership/idle sessions: observed shared PID30328 holds diagnostic provider config while disk points to LiteLLM. Add reviewed fast/deep24k/output4096 limits to disk; no global permission changes or blanket process kill. Revalidate PIDs/state before action. Actual fresh disk-profile canaries passed with safety guards; no daemon restart has occurred.
- [ ] Prepare/review a minimal dispatcher model lease spanning full inference, cancellation and OOM recovery. Deployed-code offline overlap reproduction unloads an active model. NO live disruptive concurrency test without separate explicit authorization.
- [ ] Review repository-only MCP attribution/nontext-response fix. Two regressions passed; installed bridges unchanged. They still do not forward conversation history/native tools. Prefer native coding-provider tools; a structured MCP conversation tool is a separate feature scope.
- [ ] Validate output caps for auxiliary title requests; observed requests omit them. Mac main requests use32000 output tokens against24k-loaded backends. Do not equate metadata or HTTP200 with enforced context accounting.
- [ ] Activate final model evaluation only after its approved downloads/window and actual isolation: direct pinned LMStudio endpoints, no shared client/MCP/productionrouter, quiet host, approved dispatcher pause, explicit limits and model-residency checks. Isolation is currently a recipe, not an established paused runtime state. Original overnight window ending08:42UTC is not fresh authorization for a multi-hour evaluation.

The separate image security deployment approval below is unchanged and still pending.

## Proposed final evaluation — awaiting explicit approval

- [ ] Approve FINAL_EVALUATION_PLAN.md before implementation or execution: two VibeSetup project tasks, at most20new scored runs, controlled BigBang post-unload fit check, restoration journal and model swaps, temporary Mac dispatcher pause/restoration, and two pinned Qwen3.8-27B variants (WindowsUD-IQ3_S GGUF/Mac4-bitMLX). Approximately28.12GB new transfer; no original228case repeats.
- Expected2–3hours, budget~3.5hours; reserve Windows inference window up to60minutes and Mac up to90minutes, sequentially. No runtime/package installation, guardrail overrides, persistent defaults or security changes. Exact scope, fit gates, recovery commands and KEEP/REPLACE/RETIRE criteria are in the plan.
- This planning request does NOT authorize running the evaluation. The image security deployment below remains an independent unchecked approval item.

## 1. Coding usefulness / defaults

- [x] User accepts the recommendation not to use either incumbent as an unattended coding default. Production defaults have not been changed. Current recommendation: explicitly selected small/supervised edits with mandatory tests. Deep remains stronger on original common suite, but new worker-agent attempts were0/3 at10turns; one completed after2additional validation turns. Fast1/3. No cloud replacement/default is selected or paid inference authorized.
- No production-client diff is prepared: the preferred trusted default workflow is a user decision. Prepare a concrete scoped diff before any later approval/deployment. Do not change gateways/aliases just because a candidate downloaded.
- [ ] If pursuing a deep replacement, choose a controlled fit/comparison task rather than more broad benchmarks. Existing MacBigBang estimate24k/21.88GiB reports guardrail rejection with incumbentresident. A later controlled unload/estimate/load/restore could answer fit, without overriding guardrails, but was NOT performed. After the original window expires approximately2026-10-29 08:42UTC, obtain new downtime approval. Never install a runtime/package or relax memory safeguards merely to load it. No further downloads are necessary to review current results.

## 2. Resolved diagnostic issue / repository review

- [x] Isolated Mac fixture permission symptom: fixed childPWD alignment in overnight/client_probe.py:47, policy rules unchanged. Macdeep30.39s/fast7.23sPASS with independent tests. No global permission change or client upgrade needed for these fixtures. Ordinary user config remains untested; DO NOT weaken it based on original harness failures.
- [ ] Review the earlier render_opencode_config limit correction at scripts/render_configs.py:410 before any scoped client rollout. It preserves inventorycontext/output4096. Actual V2 compatibility/default behavior still needs separate acceptance. No broad render_configs.py --deploy/bootstrap/sync shortcut. Offlinecheck: python -B -m unittest discover -s overnight -p test_renderer_limits.py -v.
- Keep agent budgets explicit. The saved two-turn continuation proves one validation cutoff, not a general reason to raise production limits. Existing scored results must not be rewritten. No installed-client global ten-turn limit was established.

## 3. Separate security approval — still undeployed

- [ ] Approve only the reviewed FOUR-FILE Phase3A image perimeter deployment/image-only interruption. Exact proposed elevated PowerShell7 commands and secure recovery: overnight/phase3a-readiness.md:49-123. Bundle vibe-server.py/run-vibe-server.ps1/start-vibe-server.ps1/gpu-guard.ps1 to C:/Scripts. Do not restart guard or execute broad setup/sync scripts.
- Acceptance: loopback success, MacTailscale success, MacLAN rejection, unrelated WebUI/Python health before/after. Prepared command python -B scripts/check_image_perimeter.py with exact allowed/blocked/control arguments in archived procedure. Image generation requires its own approved validation scope.
- Failure handling: secure code retained, maintenance gate set, only image task disabled. NEVER automatically restore the unauthenticated wildcard server. Preserve SSH/Tailscale/other processes.
- SYSTEM identities, writable service directories, broad Python firewall exceptions and tailnet policy require separate concrete scopes/approvals. Health checks are not new LAN/internet exposure tests. Complete tailnet policy remains unavailable.

No deployment, identity/firewall/Tailscale/SSH change or paid API is approved by this document.
