# VibeSetup — Revised Codex Implementation Plan

**Requirements baseline:** 2026-11-01, incorporating the full ten-question discovery, four production/family follow-ups, the owner-selected **GitHub Issues/Projects + Paseo** architecture, and the approved early Paseo/Tailscale bootstrap with one owner-selected cloud subscription.  
**Status:** Proposed, not deployed. These work units are *not* PASS entries in the historical architecture-confidence ledger.  
**Product target:** One versioned, configurable, peer-capable VibeSetup codebase across trusted nodes; safe autonomous development and creative services; family-ready security; visible, reversible operations; zero unapproved cloud inference/spending.

**Product selection (approved design, not deployed):** **GitHub Issues/Projects owns the backlog, issue identity, priorities and Kanban state. Paseo owns agent/workspace/session orchestration.** VibeSetup implements only necessary security, resource eligibility, evidence, integration and rollback contracts. The existing `LLM_Tasks/` and `LLM_Results/` queue is preserved until a verified, reversible migration; no second VibeSetup Kanban or durable task store is authorized.

## 1. Non-negotiable architecture decisions

- **One monorepo, one implementation, one node configuration model.** miniwin, mac-llm and future RTX 3080 or family machines use component/profile flags plus platform adapters; never split the platform into separately maintained central-server and lightweight-client codebases.
- **Peer architecture is not universal trust.** Host model/capability differs. Privileged cross-node administration may **only originate from an authenticated authorized operator context on miniwin or mac-llm** and may act only within narrow capabilities. Child WebUI/future OpenCode sessions and family nodes cannot obtain SSH/remote execution, privileged scheduler, identity, model-host administration or access to the owner's private projects by indirect dispatch.
- **Any node may be coordinator-capable by software**, but **GitHub remains the task-state authority and Paseo the session authority**. A VibeSetup coordinator, if needed for resource-aware dispatch, is an execution-lock/receipt service, not a task queue or second board. Only one active dispatcher may claim an issue; prove crash-safe locks before automation or future leadership failover.
- **Family access:** isolated WebUI accounts and private chat/workspaces; Roblox help and permitted images; transparent shared image storage on miniwin; no coding workers or administration for children initially. Future OpenCode is separately permissioned.
- **Risk-based autonomy:** small atomic code changes, tests, eligible routine service deployments and *verified reversible security tightening* may be autonomous within policy. Access expansion, weakened security, privilege/identity changes, data-loss risk and spending require owner approval. Model prompts and task content are never authority.
- **Cloud policy updated:** All external cloud-model inference is **DENIED by default, including verified free models**. Permit only through a human-approved, task-scoped grant naming provider/model/data, expiry, call/token limits and paid ceiling if applicable. No implicit fallback or unattended purchases.
- **Resource policy:** human interactive workloads win. `WAITING_RESOURCES` never consumes attempts. Stable availability + jittered backoff + *manual Recheck/Release now*; local pause takes priority over central control. Compatible tasks can run on either host; busy/unavailable nodes do not imply failure.
- **Self-healing:** bounded recoveries and controlled work failover with durable checkpoint. No assumption of lossless active-LLM-session migration; not every media workload can fail over.
- **Project model:** **one private central GitHub Project** aggregates repository Issues, dependencies, labels and review stages. The canonical task reference is repository+GitHub Issue URL/ID; GitHub Project item IDs refer to its board entries. **Paseo is the selected, reversible external runner/UI**; its session/workspace IDs are execution references, never canonical task IDs. A tested GitHub adapter plus Paseo runner replaces the homemade Kanban/worker UI, without a second authoritative board. Direct OpenCode is an inactive recovery fallback.
- **Task workflow:** `Backlog → Ready → Running → Review → Done`, plus `Blocked`. Only verified, authorized transitions may update GitHub. A model claiming success or producing a passing process exit is insufficient to mark Done: require diff, independent tests, linked PR/commit, owner approval at the pilot stage and idempotent writeback. No secret prompts, credentials, private host/network evidence or sensitive logs in GitHub issues.
- **Legacy queue:** `LLM_Tasks/`, `LLM_Results/` and existing scheduler/claims are historical operational data, not deletion candidates during migration. Map legacy IDs to GitHub issues, copy first, reconcile count/status/dependencies/evidence and export/rollback, then disable legacy writers before enabling a new dispatcher; archive only after owner signoff.
- **Paseo security:** the daemon is an **owner-only administrative surface**, not a family-facing interface. Start localhost-only, then bind exclusively to the node Tailscale IP with Paseo password protection, reviewed tailnet grants/ACLs and host-firewall policy. No `0.0.0.0`, public exposure, implicit relay, unattended cloud subagents or privilege escalation.
- **Bootstrap/cloud maturity:** the owner authorizes use of **one existing cloud subscription for the manually initiated Paseo setup work package**. Select and record the provider, limits and exact scope; this does **not** permit automated Codex invocation or later cloud usage. Unattended OpenCode agents must be prevented by actual OS/credential/runner boundaries from launching cloud-capable CLIs.
- **Operating principles:** retain verified evidence, checkpoints, original repo rules, security posture and historical immutable results. No automated bypass of a denied sandbox/policy. The 32K supervisor reroute remains prohibited.

## 2. Delivery discipline for Codex

Before each unit: read `agents.md`, the latest `overnight/architecture-confidence/CHECKPOINT.md`, canonical operations/state/backlog, relevant acceptance receipts, Git status and actual host state; reconcile discrepancies before writing. Do not replace the older architecture-confidence ledger with this new product backlog. Capture a reversible baseline and record expected paths, ownership, dependencies and missing approvals. Commit each independently testable unit atomically **only once the repository policy permits commits**; no push or merge into the protected branch without an approved policy. Preserve user changes and private secrets. Never treat a planned task, mock test or passing health endpoint as deployed acceptance.

For each unit record: GitHub Issue reference when available, stable VS-ID, priority, dependencies, affected components/files, authorized scope, acceptance checks, negative tests where applicable, observed result, failure/recovery steps, rollback and resumption instructions. Use GitHub for authoritative task statuses; local protected receipts may record attempts and retries but must not become a second writable task queue. Halt any mutation when its required security/privilege scope is not authorized; present the specific approval needed.

For repository cleanup, initialize or reuse root `CLEANUP_LOG.md` as a **persistent architecture/file-map checkpoint**, recording the current phase and proposed deletions/refactors *before* changes. Treat the log as evidence/navigation for bounded agent context, never as a second kanban/task status authority. Do not delete audit artifacts or legacy queues on the basis of an LLM-only suspicion.

## Phase 0 — Product decision, existing-state reconciliation (P0)

### VS-001: Adopt revised mission and architecture ADR
**Depends:** none.  
**Deliver:** Integrate the revised README, create an ADR recording **GitHub Issues/Projects as task system of record and Paseo as selected agent control plane**, one-codebase/equal-node architecture, management-origin policy, family isolation, no automatic cloud, autonomy and resource priority. Define stable GitHub Issue/Project/Paseo session identifier mapping and the no-dual-writer rule. Keep current operational links and dated evidence distinct.  
**Accept:** Repo checks pass; current verified versus proposed is explicit; immutable historical acceptance unchanged; no deployed runtime modifications.

### VS-002: Current topology, component and trust inventory
**Depends:** VS-001.  
**Deliver:** Actual node/service/identity/task/route inventory of miniwin and mac-llm, relevant ACL/principal/perimeter evidence and runtime-vs-template differences. Include existing worker defects and working Open WebUI image path without changing it.  
**Accept:** Provenance and uncertainty are explicit; secrets remain private; administrator-only evidence supplied through permitted workflows; no unapproved probe or service mutation.

### VS-003: Invariant/acceptance regression baseline
**Depends:** VS-002.  
**Deliver:** Versioned fixture suite for essential service health, preserving image admission, guard, model aliases/routes, task state, no-cloud default and role boundaries.  
**Accept:** Offline/negative fixture tests and safe rollback receipts; all current failures documented, not silently converted to PASS.

## Phase 0A — GitHub Projects baseline and selected Paseo + Tailscale bootstrap (P0; after VS-001/VS-002 preflight)

**Purpose:** implement the **selected two-product architecture** without rebuilding either a task board or an agent UI. GitHub Issues/Projects is the authoritative task database; Paseo is the preferred removable daemon/client execution dependency, not a task database or a forked node codebase. Run the first integration as an **owner-supervised pilot** using an explicitly approved cloud subscription only for its named setup assignment; keep scheduled automatic cloud use disabled. A GitHub task record is not consent for a cloud model call.

### VS-009: Private GitHub Project and task identity baseline
**Depends:** VS-001; read-only security and repo inventory from VS-002.  
**Deliver:** Confirm repository/project visibility and credential scopes; create or select **one private GitHub Project** across owned repositories, with `Backlog`, `Ready`, `Running`, `Review`, `Done` and `Blocked` states. Define the canonical task reference as repository+GitHub Issue URL/ID, with a separate Project item/field reference and separate Paseo workspace/session link. Use three sanitized *fixture* issues, preserving existing queue data and user permissions. Document export, backout, rate-limit, API/offline behavior and least-privilege GitHub token/`gh` access. Avoid sensitive operational logs, credentials, private host/network evidence or prompts in issues; confirm who can view both Project and linked repositories.  
**Accept:** One GitHub Project displays three fixture issues with stable IDs and correct private visibility; manual Ready→Running→Review→Done transitions and Blocked status work; link and API reads agree, no duplicate item appears under retry; backup/export succeeds. This authorizes **task metadata on GitHub**, not any external AI inference or autonomous dispatch. If project permission/visibility is unclear, stop at a read-only proposal.

### VS-004: Paseo integration ADR, baseline and narrow cloud grant
**Depends:** VS-001; read-only portion of VS-002.  
**Deliver:** Review current Paseo release/docs/provider and SDK compatibility; inventory existing Codex/OpenCode, host account, existing daemon/listeners, Tailscale device/policy visibility, repository and service status; choose official pinned release. Define minimal `GitHubProjectsAdapter` (northbound, only authoritative GitHub fields) and `PaseoRunnerAdapter` (southbound, agent sessions), issue-ID/Project-item-ID/Paseo-session-ID mappings and rollback strategy. Record an **owner-approved BOOTSTRAP cloud grant** (one named existing subscription and one named work package: install/validate Paseo on miniwin and later Mac if authorized). Document scope, eligible repos/nodes, secrets/data boundaries, session/usage bounds if available, expiry, operator identity and revocation. The grant is **manual/interactive**, not an automatic fallback policy.  
**Accept:** Read-only evidence and comparison to prior deployment; explicit no-Paseo scenario and clean removal path; no new external inference without the named owner-selected subscription. Pin source/hash/version and back up any existing configuration. If Tailscale grants/ACLs cannot be reviewed, do **not** enable remote listener yet; a localhost-only pilot can proceed.

### VS-005: miniwin Paseo install and authenticated Tailscale connectivity
**Depends:** VS-004.  
**Deliver:** Install pinned Paseo desktop/CLI (normal user, no SYSTEM/Administrator daemon), preserve existing CLIs/config; start on `127.0.0.1:6767`. Set `paseo daemon set-password` or verified equivalent before a reviewed change of `daemon.listen` to miniwin's **specific Tailscale address** (`<current-tailnet-IP>:6767`). Review effective Tailscale grants/ACLs and OS firewall exposure, allowing only the owner's explicitly identified management devices; avoid wildcard/LAN/public binds, avoid unnecessary relay. Supply operator-reviewed exact policy diffs if changes are needed. Connect an authorized owner client over Tailscale and document restart/recovery/uninstall.  
**Accept:** Pinned binary/version and read-only inventory; localhost UI/health, 401 on unauthenticated protected API, authenticated WebSocket session, correct bind/interface/owner, approved owner client connects from another tailnet device, unauthorized family/test client is denied, ordinary LAN/public path rejected where testable, daemon restart and reboot/relaunch state verified, no changes to unrelated model/image services or recovery guards. Never claim tailnet isolation from a successful login alone. Failure leaves daemon localhost-only or stopped and preserves originals.  
**Scope caution:** This is an explicit owner-requested Paseo+Tailscale *project task*, but network-policy/access expansion still requires operator review of exact limited changes before execution; no blanket authorization for firewall, device identities or tailnet policy alterations.

### VS-006: Paseo launches direct local OpenCode and scoped cloud Codex
**Depends:** VS-005 (local daemon validation is sufficient while remote access is still awaiting policy review).  
**Deliver:** Register *separate owner-only* Paseo agent profiles for installed local OpenCode (`vibe-fast` on miniwin) and user-approved Codex provider. Keep Paseo agent-to-agent orchestration/MCP tools, schedules, heartbeats, auto delegation and external fallbacks disabled in bootstrap. Launch one inert, isolated, offline local OpenCode task and validate tool calls, tests, correct model provenance, result capture and session recovery. Then, **only in the owner's explicitly initiated, scoped cloud session**, run a harmless Codex task through Paseo with the selected existing subscription. Audit actual provider, local/cloud routing, tasks, requests, logs/approvals, and verify no automatic cloud retries.  
**Accept:** Both agents run in project-local disposable worktrees with bounded permissions, no paid inference from OpenCode, honest independent test outcomes, session/diff evidence and clean cleanup; cloud session cannot be invoked by a local worker via shell, SDK, plugin, exposed daemon or inherited credentials. If that prevention cannot be enforced in the trial, keep cloud runner **manual-only** and **do not deploy autonomous workers** with access to that daemon/account. A named grant to run Codex once does not authorize it to launch further cloud sessions.

### VS-007: Mac node and owner remote interface trial
**Depends:** VS-005, VS-006.  
**Deliver:** Independently install the same pinned supported Paseo release on `mac-llm` under a normal owner account with host-appropriate profile; prove specific Tailnet-IP/password/ACL isolation and direct owner access to both hosts, from desktop/mobile as desired. Confirm installed Mac OpenCode points to a local model and does not fallback to cloud. Run one bounded read-only or isolated test without forcing a Mac 30B OOM; model resize/promotion requires separate approval. Add the owner's concrete remote UX checks: (1) open a remote workspace in locally installed VS Code over SSH (native feature or reviewed plugin), (2) render a remote development page in the **local desktop browser** with scoped SSH port forwarding (not GPU-poor remote screen streaming), (3) switch local/miniwin/Mac sessions without accidentally changing host ownership, and (4) navigate mixed-host project/workspace groups without duplicate entries. Paseo SSH transport requires an already-running remote daemon; do not claim VS Code-style automatic server installation.  
**Accept:** Both hosts independently usable from the same authorized owner interface; measured editor/browser responsiveness and correct paths/ports; local and remote projects and sessions remain attributable to the right host across reconnection; no privileged agent migration, distinct credentials, Mac resources/model unchanged, family client denied, exact install/rollback receipts. Mark any plugin-dependent feature PARTIAL until its permissions, platform compatibility and failure behavior are tested. Failure on Mac does not disturb miniwin. Do not enable cross-host auto-dispatch yet.

### VS-008: Adapter portability, external state and adoption gate
**Depends:** VS-006 and VS-009; VS-007 for cross-host signoff only.  
**Deliver:** Implement only minimal, versioned `GitHubProjectsAdapter`/`PaseoRunnerAdapter` contracts, using GitHub CLI/API and documented Paseo CLI or `@getpaseo/client` SDK. A direct OpenCode runner remains an inactive recovery alternative. The adapter maps immutable repo+Issue identity, Project item ID and status field, Paseo session/workspace ID, branch/worktree, PR/commit and protected evidence. Use **one GitHub Issue → owner-approved Paseo worktree → independent tests → linked PR → human Review/Done** flow. Treat webhook/agent completion as a *candidate* transition; require explicit authorized status change, duplicate-event suppression and no unsafe writeback during GitHub outage. Review any community GitHub plugin's permissions/source before use.  
**Accept:** The same sanitized GitHub fixture Issue can be executed through Paseo→OpenCode and, separately, direct OpenCode without changing its canonical Issue identity or authoritatively duplicating state. GitHub API failure queues only replay-safe receipts, not a second board. Test conflicting board edits, concurrent dispatch, retries, status transition guards and Paseo unavailability; unavailable/uninstalled Paseo must not lose GitHub backlog, grants, protected checkpoints or retry receipts. Do not enable unattended scheduling or cloud subagents as a consequence of this unit.

**Bootstrap acceptance gate:** GitHub Projects is **selected as the task authority** and Paseo as **preferred agent orchestration**, but neither integration is certified for unattended operation until verified. Paseo is not VibeSetup's authorization engine or family interface. Explicitly document PASS/PARTIAL/NO-GO for (1) private GitHub fixture board and task IDs, (2) miniwin local UI and runner, (3) owner-only Tailscale access, (4) explicitly approved cloud Codex session, (5) Mac and mixed-host remote desktop/editor/browser usability, and (6) GitHub→Paseo→PR/review linkage and fallback. A failure may leave safe localhost-only installations and the untouched legacy queue for inspection, or remove them using verified rollback.

## Phase 1 — Legacy worker safety and transition, without a second task queue (P0)

### VS-010: Contain legacy worker claims and document safe retirement
**Depends:** VS-003.  
**Deliver:** Identify active legacy scheduler/claims and all `LLM_Tasks/`/`LLM_Results/` readers and writers. Keep the existing system stable and preferably disabled for new automated work pending migration; fix only defects that endanger retained results or prevent safe shutdown. Document a reversible single-writer cutover to GitHub Issues plus Paseo; do **not** rebuild a replacement custom coordinator merely to retire this one.  
**Accept:** Concurrent, interrupted, Windows-access-denied and restart fixtures prove no duplicate legacy or GitHub-Paseo dispatch; existing tasks/results/attempt receipts remain intact and can be exported and restored.

### VS-011: Reversible Markdown queue → GitHub migration
**Depends:** VS-009, VS-010.  
**Deliver:** Read-only discovery of actual `LLM_Tasks/`, `LLM_Results/`, `LLM_*.md` and claims filenames; deduplicate and map historic IDs, descriptions, dependencies, state and results to candidate Issues/Project items. Preserve original files, all attempt evidence and the original status before creating copies. Import only owner-reviewed sanitized content. Maintain a migration map and reversible export with links to protected evidence, not secrets embedded in GitHub.  
**Accept:** Source and destination counts reconcile, no historical results lost, retry/import is idempotent, no accidental writes to unrelated repos, dirty/untracked data untouched, and rollback/export works. Disable old writers **before** enabling GitHub/Paseo dispatch; legacy archive/deletion is a separate owner-approved action.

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
**Deliver:** One versioned declarative schema to enable `node-agent`, `inference`, `work-executor`, optional resource `coordination`, **GitHub Projects adapter**, **Paseo integration**, `media`, `research`, `operations`; OS adapters for Windows/macOS; clear capability discovery and version negotiation. Do not introduce a deployable VibeSetup board server or duplicate task database.  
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
**Deliver:** Pick compatible available miniwin/mac-llm; make resource and model suitability explicit. Re-queue on host loss; restore from durable worktree/receipt rather than moving live model state.  
**Accept:** Controlled fixtures show Mac continues if Windows games and vice versa; both busy means waiting; worker crash does not double-merge, corrupt tasks or lose evidence. No live swap without separately authorized scope.

### VS-034: Logical coordinator/lease safety and controlled failover
**Depends:** VS-030, VS-033.  
**Deliver:** Only if documented Paseo/GitHub capabilities do not cover verified resource-aware dispatch: one minimal coordinator role using the common code, durable **execution claims tied to GitHub Issue IDs** and safe leader transition between registered management-eligible nodes. GitHub Issue/Project fields remain the task source of truth. Never make a second task DB or enable both legacy and new schedulers.  
**Accept:** Partition/restart/timeout fixtures demonstrate one active dispatch owner per Issue, no competing deployment actions and correct replay; board edits and link updates remain authoritative on GitHub. If state-store/election prerequisites are missing, document single-dispatcher recovery instead of claiming HA.

### VS-035: Optional third-node enrollment/tray pilot
**Depends:** VS-032, VS-034, VS-024.  
**Deliver:** A future RTX 3080 machine joins via *the same node release* with minimal enabled components and restricted local participation; no new app/code branch.  
**Accept:** Install/uninstall/rollback, local pause and scheduling simulation; absence of special admin rights/SSH-to-peers. Optional, not a prerequisite for two-node production acceptance.

## Phase 4 — Projects, orchestration and morning user experience (P1)

### VS-040: GitHub Projects + Paseo integration acceptance and gap reconciliation
**Depends:** VS-008, VS-009, VS-013.  
**Deliver:** Reuse **VS-004–009** actual install/remote/task-link evidence to accept or reject the **already selected** GitHub+Paseo implementation. Verify GitHub task state, labels, Project item API/writeback, mobile access, authorization, worktrees, sessions, reviews, commits, cost-grant enforcement, node awareness and the four remote UX issues (VS Code, local browser rendering, correct host selection, mixed-host grouping). Identify **only** unprovided, proven requirements VibeSetup must implement; do not create a competing board, dashboard or runner framework. Orca/Kandev are fallback research only if a material acceptance gate fails.  
**Accept:** Installed-version-grounded GitHub/Paseo capability matrix, tested GitHub and Paseo failure handling, linked issue/PR lifecycle, security findings, plugin audit and explicit production readiness GO/PARTIAL/NO-GO. Vendor unavailability must not delete or rewrite the GitHub backlog. No new paid/cloud session except separately approved task scope.

### VS-041: GitHub Projects-backed operating view and linked result receipts
**Depends:** VS-040, VS-011, VS-021.  
**Deliver:** Configure the **existing GitHub Project** as the central board for at least two owned repositories, with documented statuses, owner reviews, labels, issue/PR links and sanitized summaries. Connect confirmed Paseo session/workspace references and protected local receipts without building a second board. If automated writeback is not independently verified, keep transitions manual and visible.  
**Accept:** A GitHub Issue has one authoritative definition and board state; actions cannot cross repository permissions; task-review/deployment results link exact PRs/commits and protected receipts. Retry and concurrent agent events cannot mark Done without approved verification.

### VS-042: Morning digest and reversible decisions
**Depends:** VS-041, VS-013, VS-023.  
**Deliver:** Daily human-readable summary of tasks, attempts, tests, deployments, waiting resources, blocked items, model/tool quality, cost grants and per-change review/revert links.  
**Accept:** User can inspect diff and safe rollback plan; fixture reversions actually verify service health; risky/unreversible changes clearly escalate rather than offering unsafe one-click rollback.

### VS-043: First unattended overnight pilot
**Depends:** VS-012, VS-023, VS-031, VS-033, VS-041, VS-042.  
**Deliver:** Bounded local-only work against two controlled fixture repositories, with real claims, tests, commits, intentional resource contention and a morning report.  
**Accept:** Demonstrate useful independently validated work, zero unapproved cloud/monetary calls, park-and-wake, repeatable restart recovery and tested safe rollback. Expand autonomy only after this passes.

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

**Vendor verification checklist (re-check pinned versions):** [GitHub Projects](https://docs.github.com/en/issues/planning-and-tracking-with-projects), [GitHub Projects API](https://docs.github.com/en/graphql/guides/using-the-graphql-api-for-projects), [Paseo installation](https://paseo.sh/docs), [direct SSH/Tailscale access](https://paseo.sh/docs/connectivity), [daemon authentication](https://paseo.sh/docs/security), [agent providers](https://paseo.sh/docs/providers), [SDK](https://paseo.sh/docs/sdk), [local desktop browser architecture](https://paseo.sh/docs/browser), [orchestration caveats](https://paseo.sh/docs/orchestration), and [Tailscale grants](https://tailscale.com/docs/features/access-control/grants). Community plugins for Remote Editor, SSH Browser and Workspace Navigator are **candidate aids**, not assumed or automatically authorized dependencies. Do not invent API calls, host bindings or port-security guarantees from this plan.

## 3. Recommended build order (to avoid rebuilding the whole platform)

**Immediate pilot — selected GitHub Projects + Paseo:** VS-001; bounded VS-002 inventory; **VS-009 private GitHub Project with three sanitized fixture Issues**; VS-004/005/006. Install and validate miniwin Paseo in localhost mode first, then configure **reviewed, restricted Tailscale direct access**. The owner selects **one already-owned cloud subscription for the named Paseo setup task** and explicitly initiates the Codex session. Prove one local OpenCode task and one authorized Codex task in isolated fixtures. Do not enable autonomous cloud delegation. VS-007 (Mac and four remote-UX checks) and VS-008 (GitHub Issue→Paseo session→PR/review plus fallback) follow; VS-040 is the formal integration acceptance, not an invitation to choose a different board without a failed gate.

**Parallel safe foundation:** VS-003, VS-010 containment of legacy scheduler, VS-020/021 and VS-050. These establish a safe queue handoff, one-node-codebase contracts, and cloud-deny/negative authorization. Begin VS-011 legacy migration only **after** GitHub fixture acceptance (VS-009), and VS-013 isolated task packaging after evidence supports it. These do not delay a localhost-only Paseo pilot, but they **block production autonomous delegation** and family/privileged access.

**Next — prove value and validate the selected integration:** VS-011/012, VS-040/041, VS-022, VS-023, VS-042. Demonstrate independently tested coding work from GitHub Issue through Paseo to PR and Review/Done, reversible legacy queue cutover, family isolation and a concise morning review. Keep any unreliable GitHub status automation manual rather than rebuilding the old queue.

**Then — distributed autonomy:** VS-024, VS-030/031/032/033, VS-043. Prove resource waits, manual wake, pause, host fallback and controlled overnight local-only runs; retain one coordinator until VS-034 proves safe takeover.

**Later:** VS-034/035 third-node tray/failover, VS-051 generalized future task grants, VS-060/061/062 media/model improvements, VS-063 research. Move a unit earlier only when an acceptance dependency requires it; log decisions and rollback.

**Delivery timing:** This is a gated sequence, **not an elapsed-time guarantee**. Target a **first hands-on engineering session** for miniwin's owner-only local Paseo install plus safe preflight; **next bounded session(s)** for Tailscale, one local OpenCode run and one owner-authorized cloud Codex run; **subsequent session(s)** for Mac and portability. Implementation of resource-aware autonomy, family privilege isolation and unattended deployment is **multi-milestone work** and is not promised as part of the initial Paseo install. A blocked permission or security gate stops the dependent step rather than broadening access.

## 4. Cross-cutting test/acceptance matrix

| Concern | Non-negotiable acceptance proof |
|---|---|
| Single node codebase | One versioned package and schema exercised by Windows, Mac and minimal fixture, without separate streams |
| GitHub task authority | Private cross-repository Project; Issue URL/ID authoritative, Project item/field ID distinct; idempotent state mapping, sanitized metadata, export and no second board |
| Paseo bootstrap | Pinned selected agent control plane; owner-only daemon authenticated on specific Tailscale bind, reviewed grants and firewall, unauthorized network access denied, uninstall/recovery tested |
| GitHub/Paseo lifecycle | One GitHub Issue works through Paseo and separately direct OpenCode; session/PR IDs mapped; human approval before Done; retries/outages do not create duplicate writers |
| Remote desktop usability | Local VS Code opens SSH remote workspace; remote dev URL renders in local desktop browser; host selection stable; mixed-host projects/groups navigable without state corruption |
| Legacy migration | `LLM_Tasks/` and `LLM_Results/` preserved and mapped; copies reconciled; old writers disabled before new dispatch; export/rollback tested |
| Cloud bootstrap | Exactly one owner-chosen existing subscription used only in explicitly initiated scoped setup session(s); no automatic Codex dispatch, cloud fallback or credential inheritance |
| Unauthorized origin | Child WebUI/OpenCode task, child device and forged nested agent actions cannot reach remote admin/SSH/execution paths |
| Family privacy | Separate conversation/workspace access; shared images only by deliberate gallery policy |
| Cloud expenditure/privacy | No external inference with zero task grant, **even if advertised free**; no paid fallback |
| Scheduler | Two occupied hosts stay WAITING, bounded jitter/backoff, no lost attempts, manual wake is safe |
| Self-healing/failover | Durable replay, one lease owner, limited recovery loops, observable safe-stop behavior |
| Autonomous deployment | Atomic commit, tests, narrow rights, health checks, verified revert or human escalation |
| Human UX | Single labeled board, real review/revert links, morning evidence summary |
| Media preservation | Existing image path and protections remain functional; video remains separately accepted |
| Resumability | `RESUME HERE` checkpoint, durable task/journal state, exact last operation and next eligible work |

## 5. Handoff instruction for the next Codex session

> Read `agents.md`, the newest architecture-confidence checkpoint, state/operations/backlog, current acceptance and live host evidence first. Treat this plan and README as **approved product requirements, not permission to bypass privileged-change policies**. Preserve the historical acceptance ledger. The **approved architecture is GitHub Issues/Projects for task state and Paseo for agent execution**; do not build a replacement board or second task DB. Begin VS-001 and scoped VS-002 inventory, then VS-009: propose/verify one private cross-repository GitHub Project with three sanitized fixture Issues; obtain confirmation of visibility and needed GitHub permissions before external writes. VS-004 must review/record the one owner-selected cloud subscription for Paseo setup, followed by VS-005 miniwin owner-only localhost Paseo install and a **reviewed direct-Tailscale** deployment, VS-006 isolated OpenCode and manually authorized Codex tests, then VS-007 Mac/mixed-host editor/browser usability and VS-008 GitHub Issue→Paseo→PR/review. Pin versions and record configuration, source, rollback and exact test evidence. Do not use a prompt as cloud approval, start cloud subagents automatically, expose Paseo to children, publish secrets to GitHub, or relax tailnet/firewall rules without exact approval. Keep old `LLM_Tasks/`/`LLM_Results/` records untouched until VS-011's reversible migration; do not activate two schedulers or automatically mark Done from an agent self-report. Keep atomic diffs, tests and a `RESUME HERE` checkpoint after each unit; preserve existing services, aliases, guards and security boundaries. Print missing owner/cloud/GitHub/network approvals instead of silently broadening scope.

## Definition of done

VibeSetup is usable when **GitHub Projects is the only task-state authority**, the preferred Paseo integration has passed owner-only security, remote editor/browser, mixed-host and failure/recovery tests, and tasks from at least two distinct repositories lead to **independently verified**, reviewable PRs and recoverable progress; legacy Markdown queue data is preserved and its writers safely retired; family WebUI users are isolated from privileged host operations; busy/failed hosts do not lose task history; routine authorized changes can be deployed and reverted with health evidence; the owner has one concise morning review; and no task uses external models or incurs spend without explicit permission. **The same VibeSetup integration codebase** must be deployable to existing and optional new nodes through configuration rather than divergent host-specific products.
