# VibeSetup — Revised Codex Implementation Plan

**Requirements baseline:** 2026-11-01, incorporating the full discovery and family/security follow-ups and the **Kandev-first miniwin pilot** decision update. The earlier GitHub Issues/Projects + Paseo implementation proposal is superseded and held.  
**Status:** Proposed, not deployed. These work units are *not* PASS entries in the historical architecture-confidence ledger.  
**Product target:** One versioned, configurable, peer-capable VibeSetup codebase across trusted nodes; safe autonomous development and creative services; family-ready security; visible, reversible operations; zero unapproved cloud inference/spending.

**Product direction (preferred pilot, not deployed or production-approved):** **Kandev on miniwin** is the candidate single Kanban/task/workflow/agent/schedule authority. GitHub remains the code/PR system; GitHub Projects and Paseo are not on the active implementation path. Kandev adoption requires independent Windows uptime, multi-CLI, overnight scheduler, security, export and recovery acceptance, followed by an explicit owner GO. VibeSetup implements only necessary security, resource eligibility, evidence and rollback contracts. Preserve `LLM_Tasks/` and `LLM_Results/` until a verified single-writer cutover.

## 1. Non-negotiable architecture decisions

- **One monorepo, one implementation, one node configuration model.** miniwin, mac-llm and future RTX 3080 or family machines use component/profile flags plus platform adapters; never split the platform into separately maintained central-server and lightweight-client codebases.
- **Peer architecture is not universal trust.** Host model/capability differs. Privileged cross-node administration may **only originate from an authenticated authorized operator context on miniwin or mac-llm** and may act only within narrow capabilities. Child WebUI/future OpenCode sessions and family nodes cannot obtain SSH/remote execution, privileged scheduler, identity, model-host administration or access to the owner's private projects by indirect dispatch.
- **Any node may be coordinator-capable by software**, but **Kandev becomes the task/session authority only after pilot acceptance**. Before cutover, preserve legacy ownership and do not schedule the same work in both systems. A VibeSetup coordinator, if needed for resource-aware admission, is an execution-lock/receipt service—not a task queue, competing scheduler or board. Prove crash-safe locks before autonomy or leadership failover.
- **Family access:** isolated WebUI accounts and private chat/workspaces; Roblox help and permitted images; transparent shared image storage on miniwin; no coding workers or administration for children initially. Future OpenCode is separately permissioned.
- **Risk-based autonomy:** small atomic code changes, tests, eligible routine service deployments and *verified reversible security tightening* may be autonomous within policy. Access expansion, weakened security, privilege/identity changes, data-loss risk and spending require owner approval. Model prompts and task content are never authority.
- **Cloud policy updated:** All external cloud-model inference is **DENIED by default, including verified free models**. Permit only through a human-approved, task-scoped grant naming provider/model/data, expiry, call/token limits and paid ceiling if applicable. No implicit fallback or unattended purchases.
- **Resource policy:** human interactive workloads win. `WAITING_RESOURCES` never consumes attempts. Stable availability + jittered backoff + *manual Recheck/Release now*; local pause takes priority over central control. **miniwin is the primary coding/agent host.** Mac is mainly inference/SSH and optionally a future coding executor; busy/unavailable resources imply waiting, not failure.
- **Self-healing:** bounded recoveries and controlled work failover with durable checkpoint. No assumption of lossless active-LLM-session migration; not every media workload can fail over.
- **Project model:** pilot **one owner-only Kandev workspace/board workflow** across VibeSetup, ForeverAlts and future repos, verifying practical cross-repo navigation. Stable Kandev task/session IDs, repo identity, worktrees and linked GitHub commits/PRs are recorded separately. Kandev owns Kanban state **after** acceptance; GitHub Issues can be linked but are not a second task authority. Direct OpenCode is an inactive supervised recovery fixture.
- **Task workflow:** `Backlog → Ready → Running → Review → Done`, plus `Blocked`. A drag into eligible `Running` must start exactly one authorized worktree agent; Review stays human-gated. A model self-report or passing exit is insufficient for Done: require diff, independent tests, linked PR/commit, owner approval at pilot stage and idempotent status updates. Keep secrets, private host/network evidence and sensitive logs out of GitHub.
- **Legacy queue:** `LLM_Tasks/`, `LLM_Results/` and existing scheduler/claims are historical operational data, not deletion candidates. Map original IDs to Kandev tasks, copy and reconcile counts/status/dependencies/evidence and export/rollback, then disable the old writer **before** activating Kandev dispatch for those tasks; archive only after owner GO.
- **Kandev security:** Kandev backend/UI are an **owner-only privileged management surface**, not a family-facing service. Begin localhost-only. Its documented network defaults can be a wildcard bind without authentication: explicitly verify effective binding, authentication, TLS, Tailscale admission, and family/LAN denial before exposure. No automatic firewall/ACL/SSH changes, public exposure, unattended cloud subagents or privilege escalation.
- **Bootstrap/cloud maturity:** the owner **may** authorize one existing cloud subscription for a **manually initiated, named Kandev setup/CLI test**; record provider, model, limits and scope before calls. This does **not** permit automatic Codex/Claude/Kimi/Antigravity invocation or later usage. Unattended local agents must be stopped at OS/credential/runner boundaries from spawning unauthorized cloud-capable CLIs.
- **Overnight is a primary acceptance gate:** Kandev built-in scheduled automations must be proven on **native Windows miniwin**, with suitable structured ACP/native Worktree profiles, max concurrency 1, isolated repos, clear timezone/cron and no-cloud permission bypass. Desired 00:20 and every-five-hour cadences are candidates only, not activated schedules. Native Windows Service Control Manager support is **not** supplied by Kandev; reliable reboot/logoff/startup supervision must be independently designed and approved.
- **Operating principles:** retain verified evidence, checkpoints, original repo rules, security posture and historical immutable results. No automated bypass of a denied sandbox/policy. The 32K supervisor reroute remains prohibited.

## 2. Delivery discipline for Codex

Before each unit: read `agents.md`, the latest `overnight/architecture-confidence/CHECKPOINT.md`, canonical operations/state/backlog, relevant acceptance receipts, Git status and actual host state; reconcile discrepancies before writing. Do not replace the older architecture-confidence ledger with this new product backlog. Capture a reversible baseline and record expected paths, ownership, dependencies and missing approvals. Commit each independently testable unit atomically **only once the repository policy permits commits**; no push or merge into the protected branch without an approved policy. Preserve user changes and private secrets. Never treat a planned task, mock test or passing health endpoint as deployed acceptance.

For each unit record: stable VS-ID, Kandev task reference **when accepted**, optional GitHub Issue/PR link, priority, dependencies, affected components/files, authorized scope, acceptance checks, negative tests, observed result, failure/recovery steps, rollback and resumption instructions. During the pilot the legacy production records retain their authority; isolated Kandev fixtures are the only Kandev-dispatched tasks. Local protected receipts may record attempts but must not become a second writable queue. Halt mutations when required privilege is not authorized and state the exact approval needed.

For repository cleanup, initialize or reuse root `CLEANUP_LOG.md` as a **persistent architecture/file-map checkpoint**, recording the current phase and proposed deletions/refactors *before* changes. Treat the log as evidence/navigation for bounded agent context, never as a second kanban/task status authority. Do not delete audit artifacts or legacy queues on the basis of an LLM-only suspicion.

## Phase 0 — Product decision, existing-state reconciliation (P0)

### VS-001: Record the Kandev-first conditional decision and architecture ADR
**Depends:** none.  
**Deliver:** Integrate the revised README and record that **Kandev is the preferred miniwin pilot**, with **GitHub Projects + Paseo superseded/on hold**, not a production installation decision. Preserve one-codebase/equal-node architecture, management-origin policy, family isolation, no automatic cloud, autonomy and resource priority. Define Kandev task/workflow/automation/session IDs, repo/branch/PR and legacy-ID mappings and a strict no-dual-writer rule. Keep current operational links and dated evidence distinct.  
**Accept:** Repo checks pass; current verified versus proposed is explicit; immutable historical acceptance unchanged; no deployed runtime modifications.

### VS-002: Current topology, component and trust inventory
**Depends:** VS-001.  
**Deliver:** Actual node/service/identity/task/route inventory of miniwin and mac-llm, relevant ACL/principal/perimeter evidence and runtime-vs-template differences. Include existing worker defects and working Open WebUI image path without changing it.  
**Accept:** Provenance and uncertainty are explicit; secrets remain private; administrator-only evidence supplied through permitted workflows; no unapproved probe or service mutation.

### VS-003: Invariant/acceptance regression baseline
**Depends:** VS-002.  
**Deliver:** Versioned fixture suite for essential service health, preserving image admission, guard, model aliases/routes, task state, no-cloud default and role boundaries.  
**Accept:** Offline/negative fixture tests and safe rollback receipts; all current failures documented, not silently converted to PASS.

## Phase 0A — Kandev-first miniwin feasibility and overnight pilot (P0; after VS-001/002 preflight)

**Purpose:** validate a **single Kandev board + agent + automation product** before migrating tasks or retiring the old queue. Kandev on miniwin is the candidate host; GitHub continues as a source/PR service. The former GitHub Projects + Paseo bootstrap work is superseded: **do not create a GitHub Project or install Paseo on the authority of this plan**. This phase is an **owner-supervised isolated pilot**. A Kandev task record is not permission to send code or prompts to an external model.

### VS-009: Isolated Kandev board, workflow and identity fixtures
**Depends:** VS-005; VS-001 and read-only portions of VS-002 are prerequisites to the install.
**Deliver:** Create an owner-only trial workspace with three synthetic cards across at least two **fixture** repositories. Use `Backlog → Ready → Running → Review → Done` and `Blocked`. Define stable task, workflow step, session, worktree, automation-run and optional GitHub Issue/PR identities; confirm how a single usable view spans repositories. Configure `Running` entry action to auto-start a chosen agent only when authorized; keep Review a human gate. Export workflow definitions and list backup/restore procedures. Do not mirror the board to GitHub Projects or turn on any legacy task dispatch.
**Accept:** Manual card move and filters/permissions work; exactly one intended worktree launch after a `Running` transition; concurrent/repeated events do not double-start; human-gated Review cannot turn into Done from agent text alone; fixture counts and export/re-import match. If multiple-repository navigation is inadequate, record PARTIAL before choosing a substitute.

### VS-004: Kandev release, Windows lifecycle, CLI and threat-model preflight
**Depends:** VS-001; read-only VS-002.
**Deliver:** Compare the pinned current Kandev release/docs to miniwin's installed Windows version, account, Git, Node/runtime, existing agent CLIs, service/scheduler ownership, PATH, models, LiteLLM endpoints, worktree roots, current backups and Tailscale policy. Pin official Windows package/checksum and rollback. Explicitly decide how **native Windows uptime after lock, logoff, update, reboot and process crash** could be supervised: Kandev has no built-in Windows Service Control Manager installer; a desktop app or foreground CLI is not automatically an unattended daemon. Write an OS account/credentials/update/restart design for approval, not an unreviewed service wrapper. Confirm Kandev endpoint defaults and its effective access-control requirements.
**Accept:** Matrix of verified versus untested versions and executables; no extra daemon, firewall/ACL changes or cloud call; a concrete Windows recovery test plan and no-cloud isolation proposal; safe uninstall and state backup. Stop if needed privilege cannot be scoped.

### VS-005: miniwin localhost-only Kandev install and lifecycle fixtures
**Depends:** VS-004 and explicit owner approval for the install.
**Deliver:** Install pinned Kandev on miniwin under a normal owner account; leave Kandev network exposure local-only and automations disabled. Capture process/account/PATH, actual port/bind, authentication settings, backup, logs, startup behavior and rollback. Test worktree creation, session/process termination, miniwin lock/sleep/wake and a controlled restart. Propose any OS-managed startup/supervision separately; if it requires system-service/account/privilege changes, wait for approval.
**Accept:** Correct local UI/health and owner permissions, no family or LAN/public access, no surprise provider/network calls, existing model/image services unchanged, reliable data restoration after controlled restart. Reboot/logoff/Windows Update endurance remains PARTIAL until actually tested; a foreground process surviving a normal session is not enough to certify overnight reliability.

### VS-006: Installed CLI agent matrix, worktrees and cloud isolation
**Depends:** VS-005.
**Deliver:** In separate disposable repo fixtures, discover and exercise **OpenCode, Codex CLI, Claude Code CLI, Kimi CLI and Antigravity** through Kandev's supported structured profiles where available. Record installed binaries, ACP/native bridge, models, tool permissions, terminal shell, worktree paths, repo isolation, session pause/recovery and returned evidence. **Antigravity requires `agy_acp_server.exe` plus its Windows harness sibling**, not just the familiar `agy` command; verify these as a candidate adapter instead of assuming direct CLI support. **Terminal passthrough is not a scheduled automation profile**. Run an offline/local-only OpenCode fixture first; run any cloud-backed CLI solely through a separate, owner-initiated narrow grant.
**Accept:** Per-CLI PASS/PARTIAL/NO-GO and actual endpoint attribution, verified local OpenCode work and independent tests, no unauthorized local→cloud fallback, no inherited cloud credentials for unattended agents, no cross-repo writes. If cloud-capable CLI execution can be spawned by a local worker despite policy, schedules remain disabled; do not claim that a prompt/checkbox is enforcement.

### VS-007: Owner phone/Tailscale oversight; Mac optional
**Depends:** VS-005 and VS-021 for privileged cross-node controls; VS-006 for session UX.
**Deliver:** Prove correct responsive owner remote/mobile Kandev UI and permission gates before any non-loopback listener. Review and seek explicit approval for the **exact** access design: protected bind, TLS/authentication, tailnet grants, Windows firewall and device permissions; do not assume defaults are safe (Kandev documents wildcard bind/authentication-off defaults). Negative-test family client, other tailnet member, LAN and public path. Confirm the owner can operate miniwin work from the Mac without fetching code onto the Mac, preserving current Antigravity-over-SSH habits. Mac direct code execution/remote executor is optional later; do not alter current Mac inference or SSH policy.
**Accept:** Correct miniwin session control from approved phone/Mac, unauthorized access denied at network and app layers, revocation/rollback documented; no widened Tailscale/SSH/firewall policy without explicit reviewed approval. A Mac coding-host test is **not** required for the miniwin pilot. Kandev native Windows is **not** a supported remote SSH executor destination; the miniwin backend instead runs agents locally.

### VS-008: Kandev automation, restart and acceptance gate
**Depends:** VS-005, VS-006, VS-009; VS-007 only for phone-access signoff.
**Deliver:** Configure **disabled-by-default** candidate `00:20` overnight and `every five hours` schedules, after confirming timezone and job semantics. Test a manually triggered Kandev workspace automation using **Worktree + structured ACP/native profile**, fixture repo/branch, max concurrency **1**, no unauthorized provider fallback, human Review and protected receipts; then a bounded real clock-triggered run and extended unattended Windows trial once approved. Verify cron/timezone, dedup, idempotent side effects, cap-skipped firings, retries, unknown shell outcomes, agent crashes, backend restart, host lock/logoff/reboot and outage spanning a schedule. Confirm **whether and how a missed firing resumes; do not assume automatic backfill or exactly-once effects**. Test backup/restore, automation/workflow export, version upgrade and reversible removal. Link tested diff/commit/PR and independent validation; never auto-mark Done from agent text.
**Accept:** A version-specific evidence table with actual timestamps, startup method, successful local-only test, independent worktree checks, exact run/session IDs, cloud denial traces, no duplicate dispatch, durable recovery of uncertain attempts, useful morning summary and operator remediation. Make GO/PARTIAL/NO-GO explicit for native Windows unattended operation, each selected CLI, board drag, repo isolation, phone security and overnight scheduling. **No legacy migration, production automation or overnight cloud calls until separate owner GO after the required gates.**

**Bootstrap acceptance gate:** Kandev is **preferred for trial only**. A successful card drag, a working manual `Run now`, or a vendor promise of cron is **insufficient**. Until VS-008 validates actual overnight/restart behavior and VS-021/050 deny unauthorized execution routes, keep Kandev isolated from production tasks and the legacy scheduler as the sole owner of existing work. Failure may leave a safe localhost-only fixture installation for inspection or remove it using the verified rollback.
## Phase 1 — Legacy worker safety and transition, without a second task queue (P0)

### VS-010: Contain legacy worker claims and document safe retirement
**Depends:** VS-003.  
**Deliver:** Identify active legacy scheduler/claims and all `LLM_Tasks/`/`LLM_Results/` readers and writers. Keep the existing system stable and preferably disabled for new automated work pending migration; fix only defects that endanger retained results or prevent safe shutdown. Document a reversible single-writer cutover to **accepted Kandev**, not to an improvised second coordinator.  
**Accept:** Concurrent, interrupted, Windows-access-denied and restart fixtures prove no duplicate legacy/Kandev dispatch; existing tasks/results/attempt receipts remain intact and can be exported and restored.

### VS-011: Reversible Markdown queue → Kandev migration
**Depends:** VS-008 PASS for required board/Windows/scheduler safeguards, VS-009, VS-010, VS-021, VS-050; explicit owner GO.  
**Deliver:** Read-only discovery of actual `LLM_Tasks/`, `LLM_Results/`, `LLM_*.md` and claims filenames; deduplicate and map historic IDs, descriptions, dependencies, state and results to candidate Kandev tasks/workflows. Preserve originals, attempt evidence and status before copying. Import only owner-reviewed material into the approved workspace; keep protected evidence out of public metadata. Maintain a legacy→Kandev ID map, exact export and tested rollback.  
**Accept:** Source/destination counts, state, dependency and results reconcile; no history lost, retry/import idempotent, no accidental cross-repo writes, dirty/untracked files untouched, rollback/export works. Disable old writers **before** enabling Kandev production scheduling; archive/deletion requires separate owner approval.

### VS-012: Supervised local coding utility baseline
**Depends:** VS-011, VS-008.  
**Deliver:** At least 3 useful, scoped real coding tasks executed on one active local worker and independently assessed.  
**Accept:** Actual diff, tool log, offline tests, rollback and model attribution; distinguish shell/tool failures from model reasoning failures, count human interventions and reject fabricated result evidence.

### VS-013: Task/repo isolation and atomic code packaging
**Depends:** VS-011.  
**Deliver:** Isolated worktrees, per-project path permission guards, task-linked atomic commit packaging, changed/untracked file capture and a reversible integration workflow.  
**Accept:** Two-project fixtures cannot cross-edit; existing dirty state preserved; test failure halts integration; revert verified without hiding data migration risks.

## Phase 2 — Node equality, profiles and security boundaries (P0)

### VS-020: Single-codebase node component manifest
**Depends:** VS-001, VS-002.  
**Deliver:** One versioned declarative schema to enable `node-agent`, `inference`, `work-executor`, optional resource `coordination`, **Kandev integration**, optional repo/PR link adapter, `media`, `research`, `operations`; OS adapters for Windows/macOS; clear capability discovery and version negotiation. Do not introduce a deployable VibeSetup board server or duplicate task database.  
**Accept:** Same code/release configures miniwin, mac-llm and minimal fixture node without forked source; invalid component combinations fail validation; no role flag grants security privileges.

### VS-021: Device enrollment, operator principal and capability authorization
**Depends:** VS-020.  
**Deliver:** Threat model and enforceable identities: user/account, node, worker, project, task and allowed operations. Separate *management-origin eligibility* from running the same node code. Allow privileged cross-node control only for authorized operator context from miniwin/mac-llm under least privilege.  
**Accept:** Negative end-to-end tests deny child account, child host, WebUI tool/prompt, forged task, worker-job chaining, wrong origin, expired grant and SSH/remote-shell proxy. A host ID/IP or Tailscale membership alone cannot authorize. Validate secrets are inaccessible to low-trust sessions. Privilege/identity deployment needs explicit approval.

### VS-022: Family WebUI accounts, workspaces and shared images
**Depends:** VS-021.  
**Deliver:** Isolated family accounts/workspaces and Roblox-help chat; optional image generation through existing permitted service; clear shared family image output on miniwin with owner visibility; content and audit policy.  
**Accept:** Private chats/files remain inaccessible cross-account; children cannot start agents, modify service configuration or initiate remote host operations; shared image visibility is explicit and limited to images; negative path-traversal and API authorization tests. Never weaken the working image service to satisfy this.

### VS-023: Bounded autonomous deployment risk policy
**Depends:** VS-021, VS-013.  
**Deliver:** Signed/reviewed deployment grants and per-service risk tiers. Auto: routine app releases and fully understood/reversible security tightening. Manual: identity, privilege, reachability expansion, weakened security, destructive/data-loss operations or money.  
**Accept:** Tests enforce approval at privileged execution boundary, even when agent text/task file or dashboard asks to override it. Deployment includes health checks, rollback and escalation to safe stop when restoration is unsafe.

### VS-024: Node-local self-update and profile-driven rollout
**Depends:** VS-020, VS-021, VS-023.  
**Deliver:** Versioned common package/config release process (not separate client/server streams), per-profile enablement, drain/update/restart/verify and recovery.  
**Accept:** Mixed-version contract checks, downgrade/rollback and partial rollout fixtures; only approved nodes/components modified; no silent reprovision of machine-specific guard or image protection.

## Phase 3 — Resource-aware scheduler and SETI@home-style operation (P1)

### VS-030: Minimal node agent heartbeat and capability/occupancy report
**Depends:** VS-020, VS-021.  
**Deliver:** Resource-privacy-preserving status for GPU/VRAM, unified memory, CPU, compatible models/context, media reservations, user pause, worker health, endpoint reachability and version.  
**Accept:** Both existing nodes can report same schema via OS adapters; no collection of unrelated personal activity; stale/untrusted facts treated as unknown, not free resources.

### VS-031: Resource wait, retries and wake-up
**Depends:** VS-011, VS-030.  
**Deliver:** `WAITING_RESOURCES` distinct from retry/failure/block; bounded jittered 5/15/30/60-minute backoff; stable-idle threshold and model load hysteresis; event-triggered **Recheck now** when capacity returns.  
**Accept:** Hours of gaming plus occupied Mac produce zero failed attempts and no retry storm; manual recheck accelerates scheduling but cannot override local pause or actual hardware capacity; queue survives service restart.

### VS-032: Local pause, resume and release authority
**Depends:** VS-030, VS-031, VS-021.  
**Deliver:** API first, then tray/menu-bar control: Available When Idle, Pause immediately, Resume/Recheck, show current work and configured resource caps; local user always able to override the scheduler.  
**Accept:** Pause prevents new tasks and safely checkpoints/drains relevant work; central control cannot ignore local pause; emergency stop records recoverable ownership; children cannot use this to administer remote machines.

### VS-033: Eligible-host scheduling and work recovery
**Depends:** VS-031, VS-013, VS-021.  
**Deliver:** Pick compatible available **miniwin first**; make resource/model suitability explicit. If busy, wait. Mac execution is an optional, independently accepted later candidate, not a prerequisite or unapproved failover. Re-queue on host loss; restore from durable worktree/receipt rather than moving live model state.  
**Accept:** Controlled fixtures show miniwin gaming/occupied means waiting; available miniwin resumes; worker crash does not double-merge, corrupt tasks or lose evidence. Optional Mac trial must preserve Mac inference priority. No live host swap without separately authorized scope.

### VS-034: Logical coordinator/lease safety and controlled failover
**Depends:** VS-030, VS-033.  
**Deliver:** Only if accepted Kandev lacks proven resource-aware admission: a minimal **policy gate/lease** tied to stable Kandev task/run IDs, not another scheduler or queue. Kandev remains the sole task/status authority after cutover; one miniwin coordinator is enough initially. Future leader transition across nodes needs separate approval and tests.  
**Accept:** Partition/restart/timeout fixtures demonstrate one active execution owner per Kandev task/run, no competing deployment actions and correct replay. If state-store/election prerequisites are missing, document single-dispatcher recovery instead of claiming HA.

### VS-035: Optional third-node enrollment/tray pilot
**Depends:** VS-032, VS-034, VS-024.  
**Deliver:** A future RTX 3080 machine joins via *the same node release* with minimal enabled components and restricted local participation; no new app/code branch.  
**Accept:** Install/uninstall/rollback, local pause and scheduling simulation; absence of special admin rights/SSH-to-peers. Optional, not a prerequisite for two-node production acceptance.

## Phase 4 — Projects, orchestration and morning user experience (P1)

### VS-040: Kandev integration acceptance and gap reconciliation
**Depends:** VS-008, VS-009, VS-013.  
**Deliver:** Reuse **VS-004–009** actual miniwin install, board, CLI, overnight cron, remote-access and task/PR evidence to accept or reject Kandev. Verify task/status ownership, multi-repo usability, structured profiles, workflow transitions, mobile access, authorization, worktrees, sessions, reviews, commits, grants, node awareness and **Windows unattended survival**. Identify only proven missing contracts VibeSetup must add; do not create a competing board, dashboard or generic runner framework. If a required gate fails, document precisely what a fallback choice must solve and ask the owner before resuming GitHub Projects + Paseo research.  
**Accept:** Installed-version-grounded Kandev matrix, exact failure/recovery and backup/restore evidence, linked repo/PR lifecycle, security findings and production readiness GO/PARTIAL/NO-GO. Vendor failure must not delete legacy data, Git refs or protected receipts. No cloud session except separately approved task scope.

### VS-041: Kandev operating view and linked result receipts
**Depends:** VS-040, VS-011, VS-021.  
**Deliver:** After the owner approves cutover, configure the **accepted Kandev workflow** as the active task view for at least two owned repositories, with review stages, Git Issue/PR links where relevant, and sanitized summaries. Connect confirmed Kandev task/session/run IDs and protected receipts without duplicating the board. Keep risky transitions manual until verification.  
**Accept:** A Kandev task has one authoritative definition and board status; actions cannot cross repository permissions; reviews/deployments link exact PRs/commits and protected receipts. Retry or concurrent agent events cannot mark Done without independent evidence and approval.

### VS-042: Morning digest and reversible decisions
**Depends:** VS-041, VS-013, VS-023.  
**Deliver:** Daily human-readable summary of tasks, attempts, tests, deployments, waiting resources, blocked items, model/tool quality, cost grants and per-change review/revert links.  
**Accept:** User can inspect diff and safe rollback plan; fixture reversions actually verify service health; risky/unreversible changes clearly escalate rather than offering unsafe one-click rollback.

### VS-043: First controlled production-like unattended overnight pilot
**Depends:** VS-008 overnight fixture PASS, VS-012, VS-023, VS-031, VS-033, VS-041, VS-042, VS-050; explicit owner GO.  
**Deliver:** Bounded **Kandev-scheduled local-only** work against two controlled repositories on miniwin, with real claims, independent tests, commits, intentional resource contention, process/Windows restart interruption and morning report. Test selected 00:20 and five-hour trigger semantics separately to avoid overlapping work; max active scheduled work 1 until proven safe.  
**Accept:** Independently useful work, zero unapproved cloud/monetary calls, resource park-and-wake, measured scheduled start/restart survival, no double starts/merges, recovery of uncertain attempts, audit and tested safe rollback. Document actual Windows uptime mechanism and handoff on missed schedule; expand autonomy only after this passes.

## Phase 5 — Cloud-deny controls and specific human grants (P0 for any external inference)

### VS-050: Enforce no-cloud default, even for free models
**Depends:** VS-021.  
**Deliver:** Effective local-route allowlist and blocked external model/endpoint paths in every worker/adaptor. Detect LiteLLM and provider fallbacks; never infer access from a free-price label.  
**Accept:** Negative tests deny `VERIFIED_FREE_CLOUD`, `PAID_CLOUD`, `UNKNOWN_COST`, implicit fallback, inherited credentials and direct endpoint bypass when no grant exists. No production provider calls required.

### VS-051: Task-specific external-model authorization
**Depends:** VS-050, VS-041.  
**Deliver:** Human grant bound to task/project, provider/model, allowed payload classification, expiry, max calls/tokens, and explicit approved spending ceiling if paid. Revocation and trace receipts required; kids cannot issue grants.  
**Accept:** A free cloud model cannot be called without the human grant; unauthorized paid and wrong-provider requests denied; policy enforcement independent of model-generated instructions; no grant is broader than task scope.

## Phase 6 — Creative workflows and model fit (P2)

### VS-060: Preserve working Open WebUI image path; secure family gallery
**Depends:** VS-022, VS-030.  
**Deliver:** Trace actual working user-facing image path versus closed VibeSetup image API, retained guard/service lifecycle, approved shared image storage and resource reservation.  
**Accept:** Existing generation path still works after a reviewed deployment, admission controls remain intact, family privacy boundaries hold; no gate change by assumption.

### VS-061: Controlled ComfyUI video lifecycle
**Depends:** VS-031, VS-032, VS-060.  
**Deliver:** On-demand video model loading with explicit resource reservation, checkpoint/drain of affected coding workers and safe restoration.  
**Accept:** Controlled user-approved GPU test shows no unsafe eviction, load failure handled, media output isolated, coding resumes; no new paid downloads by default.

### VS-062: Reassess Mac model sizing based on actual coding tasks
**Depends:** VS-012, VS-030.  
**Deliver:** Compare current Mac 30B and a smaller, stable-context candidate (32K then 48K/64K if supported), against Windows 14B, with measured memory, throughput, OOM, pass rate and tool reliability.  
**Accept:** No model promotion or download without separate scope approval; preserve current aliases and backup; justify second node with demonstrable task value, not model count.

### VS-063: Optional research capability
**Depends:** VS-050.  
**Deliver:** Local-first research endpoint with provenance and low scheduling priority. External model calls governed by VS-051.  
**Accept:** Cite sources where used, reject unknown-cost/cloud routes without a grant and avoid displacing interactive use.

**Vendor verification checklist (re-check pinned versions):** [Kandev Windows support](https://kandev.ai/docs/windows-support), [Kandev tasks and workflows](https://kandev.ai/docs/tasks-and-workflows), [Agents and profiles](https://kandev.ai/docs/agents-and-profiles), [Automation and MCP](https://kandev.ai/docs/automation-and-mcp), [Run as a service](https://kandev.ai/docs/run-as-a-service), [Mobile remote access](https://kandev.ai/docs/mobile-remote-access), [Security](https://kandev.ai/docs/security-and-trust), [GitHub integration](https://kandev.ai/docs/integrations), and [Tailscale grants](https://tailscale.com/docs/features/access-control/grants). Do not invent API calls, Windows service support, ACP/CLI compatibility, cron catch-up behavior or port-security guarantees from this plan. Link exact installed versions to receipts.

## 3. Recommended build order (to avoid rebuilding the whole platform)

**Immediate pilot — Kandev on miniwin, no migration:** VS-001 and bounded VS-002 inventory, then VS-004 Windows/release/CLI/security preflight. With scoped install authorization, VS-005 miniwin localhost-only Kandev trial and VS-009 three-card/two-fixture-repo workflow with **drag-to-start**. VS-006 tests each installed CLI, starting with isolated offline/local OpenCode. Owner may separately initiate a bounded cloud CLI trial; no automatic provider spending. VS-008 tests Worktree automation, scheduling, Windows restart/reboot and recovery and records the **fixture-pilot** GO/PARTIAL/NO-GO. VS-007 owner phone/Tailscale oversight is a separate network-security gate; Mac coding executor is optional. The broader VS-040 production-integration decision comes after controlled adoption; **do not create a GitHub Project or install Paseo**.

**Parallel safe foundation:** VS-003, VS-010 containment of legacy scheduler, VS-020/021 and VS-050. They establish a safe cutover path, one-codebase node contracts and cloud-deny/negative authorization. They do not block read-only Kandev feasibility work, but **block production unattended work** until accepted. VS-011 migration begins only **after** VS-008/021/050 acceptance and owner GO.

**Next — prove value and controlled adoption:** VS-013 isolated packaging, VS-011/012 three useful tasks, VS-040/041, VS-022, VS-023 and VS-042. Demonstrate Kandev task → isolated worktree → independent test → GitHub commit/PR → human Review/Done, protected receipts and one-writer migration. If a required Kandev gate fails, return to the owner with evidence before choosing Kangentic or GitHub Projects + Paseo.

**Then — reliable overnight autonomy:** VS-024, VS-030/031/032/033 and VS-043. Prove resource waits, pause/wake, miniwin-only idle scheduling, clock-triggered runs, outage recovery, Windows lifecycle and morning reports with zero unauthorized cloud. Mac executor/failover remains optional and separately gated.

**Later:** VS-034/035 third-node and optional failover, VS-051 future external-model grants, VS-060/061/062 media/model improvements and VS-063 research. Move a unit earlier only when an acceptance dependency requires it; log decisions and rollback.

**Delivery timing:** Gated proof, **not a time guarantee**. First bounded engineering session: preflight and (if approved) owner-only miniwin local Kandev fixture. Next: CLI adapters and board transitions, then actual scheduled runs and Windows lifecycle tests over enough clock/restart windows to be meaningful. Phone access needs a separate reviewed Tailscale/network change, if any. Family privilege isolation, resource policy and unattended production deployment remain multi-milestone work. A denied permission stops that step; it does not widen privilege.
## 4. Cross-cutting test/acceptance matrix

| Concern | Non-negotiable acceptance proof |
|---|---|
| Single node codebase | One versioned package and schema exercised by Windows, Mac and minimal fixture, without separate streams |
| Kandev task authority | One accepted owner-only Kandev workflow across repositories; stable task/session/run IDs, human Review, sanitized Git issue/PR links, export/recovery and no second board |
| Kandev Windows bootstrap | Pinned Windows release; owner-only local backend and documented startup account, PATH, data permissions, restart/backups; no default wildcard/auth-off exposure; uninstall tested |
| Board and CLI lifecycle | Dragging a fixture card starts one correct agent/worktree; Codex, Claude, Kimi, OpenCode and Antigravity ACP/harness availability tested individually; human approval before Done |
| Owner remote usability | Phone/Mac can review/control miniwin sessions over explicitly secured private access; unauthorized family/LAN denied; no requirement to pull code onto Mac |
| Overnight scheduling | Structured Worktree automation runs at proven cron/timezone, max concurrency 1, no provider fallback, clear run history; lock/logoff/reboot/outage/restart tested, no unverified catch-up assumptions |
| Legacy migration | `LLM_Tasks/` and `LLM_Results/` preserved and mapped; copies reconciled; old writers disabled before new dispatch; export/rollback tested |
| Cloud bootstrap | Any existing subscription is used only in explicitly initiated task-granted setup session(s); no automatic cloud CLI dispatch, fallback or credential inheritance |
| Unauthorized origin | Child WebUI/OpenCode task, child device and forged nested agent actions cannot reach remote admin/SSH/execution paths |
| Family privacy | Separate conversation/workspace access; shared images only by deliberate gallery policy |
| Cloud expenditure/privacy | No external inference with zero task grant, **even if advertised free**; no paid fallback |
| Scheduler | Occupied miniwin stays WAITING, bounded jitter/backoff, no lost attempts, manual wake safe; optional Mac execution only after separate acceptance |
| Self-healing/failover | Durable replay, one lease owner, limited recovery loops, observable safe-stop behavior |
| Autonomous deployment | Atomic commit, tests, narrow rights, health checks, verified revert or human escalation |
| Human UX | Single labeled board, real review/revert links, morning evidence summary |
| Media preservation | Existing image path and protections remain functional; video remains separately accepted |
| Resumability | `RESUME HERE` checkpoint, durable task/journal state, exact last operation and next eligible work |

## 5. Handoff instruction for the next Codex session

> Read `agents.md`, newest architecture-confidence checkpoint, status/operations/backlog, current acceptance and actual miniwin host evidence first. Treat this plan and README as **requirements and a conditional pilot decision, not permission to bypass privileged-change policies**. Preserve the historical acceptance ledger. **Kandev on miniwin is the preferred next pilot; the former GitHub Projects + Paseo implementation path is on hold.** Do not create a GitHub Project, install Paseo, migrate real tasks or enable unattended schedules from this handoff. Begin VS-001 and scoped VS-002 inventory, then VS-004 Kandev Windows release, actual CLI/ACP adapters, model routes, access defaults, backup/rollback and the missing native Windows-service/supervision decision. Obtain explicit install approval before VS-005 owner-only localhost Kandev; use VS-009 three synthetic fixture cards across two repos to test drag-to-start and human Review. In VS-006 prove isolated local OpenCode first, then each **Codex, Claude Code, Kimi and Antigravity** profile; Antigravity's Windows ACP server + harness is separate from the `agy` CLI, and terminal passthrough must not be assumed schedulable. No cloud tests without a separately owner-initiated, recorded task grant. VS-008 must prove actual Worktree cron runs, timezone, 00:20/five-hour schedule semantics, max-concurrency-one, no-cloud enforcement, restart/outage/reboot handling, idempotency, backup/restore and morning receipts; until proof, leave production automations off. VS-007 phone/Tailscale access needs exact security design and network-change approval; Mac coding is optional. Do not expose Kandev to children or relax tailnet/firewall/SSH rules without approval. Keep `LLM_Tasks/`/`LLM_Results/` unchanged until VS-011's reversible single-writer migration and owner GO. Never auto-mark Done from agent claims. Record atomic diffs, tests, approvals, rollback and `RESUME HERE` after each unit, preserving existing services, aliases, guards and family boundaries. State blockers instead of silently expanding scope.

## Definition of done

VibeSetup is usable when **Kandev has passed pilot acceptance and is the sole active task-state/schedule authority on miniwin**, drag-to-execute and selected CLIs have passed real worktree tests, native Windows overnight supervision and scheduled recovery are proven across restarts/outages, owner-only phone security holds, and tasks from at least two repositories lead to **independently verified**, reviewable commits/PRs and recoverable progress; legacy Markdown queue data is preserved and its writers retired by a reversible single-writer cutover; family WebUI users are isolated from privileged host operations; busy/failed execution does not lose task history; routine authorized changes can be deployed and reverted with health evidence; the owner gets one concise morning review; and **no** external inference or spending occurs without explicit task-specific permission. **The same VibeSetup integration codebase** must remain deployable to existing and optional future nodes through configuration rather than divergent host-specific products. Mac coding-host deployment is optional, not a blocker for miniwin-based acceptance.
