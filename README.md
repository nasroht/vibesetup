# VibeSetup

**A private, production-engineered, local-first AI workshop for coding, creativity, and autonomous work.**

> **Mission:** Turn human-directed ideas into useful, testable, reversible progress across multiple projects. Use the computing resources already available at home, respect the people using those computers, preserve security and privacy, and let the owner review results over morning coffee—not babysit individual agents.

**Document status (2026-11-01):** This README describes the **agreed target** alongside **historically verified functionality**. A feature listed as a goal is not a claim that it is deployed. Actual runtime state and acceptance evidence take precedence over this document.

## Product principles

1. **One codebase; configurable, peer-capable nodes.** VibeSetup is a single monorepo and software architecture across Windows, macOS, and potentially additional hosts. A node installs the components appropriate for its profile. There are no independently developed “server” and “client” codebases to maintain.
2. **Nodes are peers in implementation, not in privilege or hardware.** The same node software can expose model inference, execute work, host a control-plane capability, provide creative services, or simply report resources. Hardware capacity and authorized capabilities differ. Equality of node architecture must never imply unrestricted trust between hosts.
3. **Production-quality private operations.** Design and verify security, identity, isolation, observability, recovery, upgrades and rollback. VibeSetup is not intended for public hosting, but should be reliable enough for family use.
4. **Human activity has priority.** Coding work opportunistically uses idle resources. Gaming, interactive Mac use, image creation and video production take precedence over background workers. No available resource is a *wait*, not a failure.
5. **Autonomy with accountability.** Authorized agents can make small, atomic commits, run tests, deploy routine changes and recover or roll back safely. Preserve exact ownership, execution evidence, rollback procedures and a readable morning report.
6. **Human approval for external spending and information disclosure.** **No automatic cloud AI calls, including models advertised as free.** A task-specific human authorization may permit a particular cloud route and defined data, duration, call/token budget and spending ceiling. A model being free does not itself authorize sending information to it.
7. **Optional integrations, durable contracts.** Pilot Paseo **early**, but install it as a removable, pinned external component. VibeSetup owns task identity, scheduling, authorization, state, evidence, and rollback. Its board and agent-runner contracts must also work with direct OpenCode and future alternatives (for example Vibe Kanban). Do not make a vendor session ID the canonical task ID.
8. **Bootstrap before autonomy.** While building VibeSetup, the owner may explicitly authorize one existing cloud subscription for a bounded Codex/Paseo setup work package. That is **not** an ongoing cloud allowance or permission for agents to spawn paid subagents. No unattended cloud inference until the per-task authorization service is actually enforced.

## What success looks like

You create work with Codex or another capable planning tool inside the relevant project repository. The resulting tasks appear on **one central, labeled board**. OpenCode workers on eligible nodes work through tasks when resources are available, producing bounded changes, tests, receipts and reversible deployments within project policy. You wake to a concise summary of completed changes, pending decisions, failed attempts, resource waits, cost authorizations and safe **review / keep / revert** actions.

The platform also continues to provide enjoyable local **images** and, later, **on-demand video**. Research is optional and lower priority. A family member can use chat and image generation without acquiring infrastructure privileges.

Measure success in **independently accepted useful work**, not the number of services, configured models, or green health endpoints.

## Architecture: one product, many node profiles

**Single source tree:** shared contracts, task state machine, node lifecycle, security/authorization, telemetry, interfaces and test suites. Platform-specific code is an adapter within that same repository, not a second product. The desired packaging is one versioned release with components enabled or disabled by declarative configuration, in the spirit of an immutable/role-configured operating environment. Do not equate this goal with an obligation to use any particular OS or container runtime.

### Configurable components

| Component capability | Function | Example placement (not hardcoded) |
|---|---|---|
| `node-agent` | Identity, enrollment, heartbeat, resource status, local pause/resume, bounded work execution | Every enrolled worker node |
| `inference` | Load/serve configured local model, report available context and health | miniwin and/or mac-llm |
| `work-executor` | Run OpenCode or approved local work adapter inside an isolated project worktree | Any authorized suitable node |
| `coordination` | Durable queue, scheduling, leases, project mapping, recovery | Active on an eligible node, movable by policy |
| `board` | Cross-project view, review, labels, summaries and approvals; a vendor-neutral VibeSetup contract | Deployed where convenient; usable remotely with authorization |
| `agent-ui-adapter` (optional) | Connect a supported vendor interface such as Paseo to VibeSetup task/session/review events | Enabled through a per-node integration profile |
| `agent-runner-adapter` (optional) | Start/supervise approved Codex or OpenCode agents through a reviewed provider, or directly | On authorized execution nodes; separate from UI choice |
| `media` | Image/ComfyUI workflows, model lifecycle and GPU reservations | Node with compatible GPU/software |
| `research` | Optional local research service | Enabled where appropriate |
| `operations` | Health, updates, backup/restore, telemetry and recovery | According to profile and trust policy |

**Logical coordination is not a privileged species of node.** Distributed work needs one authoritative task owner and a consistent lease/claim mechanism at any moment. It is acceptable to have one *active coordinator* (and eventually failover) as a runtime role, as long as any eligible trusted node can run the same implementation. Do not build two concurrently writable queues and call that peer-to-peer resiliency. Single coordinator / controlled leadership is an initial design choice, not an assertion that high availability has been achieved.

### Example node configuration (illustrative; not an installed schema)

```yaml
node:
  id: miniwin
  profile: workstation
  components:
    node_agent: true
    inference: true
    work_executor: true
    coordination_candidate: true
    board: false
    media: true
  resource_policy:
    only_when_idle: true
    local_pause_wins: true
  management_origin_eligible: true
```

The same software and schema would configure `mac-llm` with a different inference backend and media profile. A future RTX 3080 PC could enable only `node_agent`, `inference` and `work_executor`; no forked lightweight-node codebase is allowed. Node identity, operator authorization and installed privileges are separate concepts—an `id` or boolean in an editable file must not grant administrative authority by itself.

### Northbound, east–west and southbound boundaries

| Direction | Interfaces and contracts |
|---|---|
| **Northbound** | WebUI chat, centralized project board, task submission, morning report, approval requests, operator controls, local tray/menu-bar status |
| **East–west** | Versioned identity/authz, task claim/lease, heartbeats, host capabilities, scheduler decisions, model request contracts, event/result receipts |
| **Southbound** | Paseo runner or direct OpenCode/Codex adapters, LM Studio/MLX/LiteLLM, Git/worktrees, test runners, Windows/macOS service adapters, GPU allocation, Open WebUI, ComfyUI |

Interfaces must be testable, auditable, versioned and restrictive by default. Prefer a module to a separately deployed microservice when network separation provides no tangible benefit. VibeSetup is a service-oriented architecture, not a competition to maximize the number of processes.

## Identity, security and family boundaries

### Trusted management origins

**Privileged cross-node commands may be initiated only by the owner's authenticated administrative context from the two designated management-capable nodes: `miniwin` and `mac-llm`.** This is a requirement for the authorization system, not proof that such enforcement exists today.

- Trust requires **both authenticated human/agent identity and a registered device identity** with the necessary capability and task scope. Hostnames, IP addresses, possession of a Tailscale address, WebUI access or a node's configurable profile are *not* sufficient authorization.
- An authorized, constrained worker may execute its **own assigned local task** on another registered node. It must not gain generic SSH, remote shell, arbitrary file access or machine-administration privileges on other nodes.
- Future family/user nodes default to **no remote administration** and least-privileged local execution only. A child using WebUI or eventually OpenCode must not be able to direct a privileged call to miniwin/mac-llm, alter their model deployment, reach their operating-system shells, or submit a task that indirectly does so.
- Local machine administration remains controlled by that machine's OS accounts and policies; VibeSetup should not impersonate an administrator for a family session. Prevent cross-tenant access in the API and job runner, not just by hiding buttons.
- Keep signed/auditable task-to-principal-to-node attribution, separate operator and worker credentials, limited secrets exposure, per-project filesystem allowlists, and negative authorization tests. Avoid high-privilege service identity unless required and justified.
- Routine service deployments and **understood, verified, reversible security tightening** may be autonomous within a predefined risk policy. Any expansion of reachability, weakening of controls, identity/privilege change, destructive/high-data-loss action or monetary action requires human review. Do not treat a prompted local model as a security authority.

### Family use

Children receive individual **Open WebUI accounts and private chat/workspaces** for everyday learning, including help with Roblox coding. They may create images using permitted shared image services, but initially get **no infrastructure administration, central agent-management, or remote-host operations**. OpenCode access is a possible future capability, not part of the initial family rollout.

Generated images can be stored in a **shared family image location on miniwin's RTX 5080 host**, with clear notice that the owner can view them; this shared output does **not** make private chat histories or files shared. Enforce user/workspace isolation, sensible age-appropriate safety settings, storage ownership, auditability and content boundaries. A chat prompt must not execute shell commands or change the model host. Child accounts should have no access to cloud or monetary approvals.

## Project model and one central board

Individual repos—VibeSetup, ForeverAlts and future projects—own code, coding standards, scope, tests, task requirements, deployment policy and allowed secrets. Codex/OpenCode is launched in the relevant project checkout/worktree. The platform may reuse worker capacity across projects, but **must never mix permissions, context or dirty changes**.

Use a **hybrid system**: durable task definitions belong to a project issue tracker or repo records; central operations track scheduling, claims, attempts, evidence, worker capacity and deployment receipts. One board aggregates all projects, with labels/filters and links back to originating source. Choose integrations based on a real Paseo evaluation; avoid creating a second competing task database.

An orchestrator can assign work to a worker according to *capability and resource policy*; do not create permanent agent personalities for every project. Codex is initially preferred for planning and difficult reviews, while local OpenCode workers execute bounded work. Do not assume `vibe-deep` can safely create work for `vibe-fast` until that capability is measured.

## Paseo-first bootstrap: optional, owner-operated integration

**Decision (2026-11-01):** Run an **early, reversible Paseo pilot** before implementing a custom agent/session dashboard. This does not make Paseo a required component of VibeSetup. Paseo is external software installed per participating node, with an integration adapter and configuration profile in the **same** VibeSetup codebase. The supported alternatives to test are a direct OpenCode runner and, later, another board such as Vibe Kanban. Vendor-specific conveniences may remain vendor-specific; canonical tasks, ownership, grants, approvals, attempt history, commits and rollback receipts do not.

### Two independent ports

- **Northbound board/operator port:** list/filter project tasks, display sessions/results, request review and show morning summaries. A Paseo view may be one presentation adapter, but its built-in agent UI is **not assumed to be** a durable cross-project Kanban or an authorization engine. Verify actual API coverage before claiming integration.
- **Southbound agent-runner port:** create approved session in an authorized repository/worktree; observe/interrupt; retrieve output, diffs, tests and provenance. Pilot `paseo` via documented CLI / `@getpaseo/client` SDK and a *direct OpenCode* fallback. Keep Paseo session IDs in external references, never in the canonical task key. If a capability (pause, resume, approval, logs, cross-host routing) is unsupported, report it instead of emulating success.

**Portability acceptance:** run the **same inert task specification** first through the Paseo→OpenCode adapter, then through direct OpenCode, without changing the project-owned task definition or VibeSetup's authorization/state schema. Removal of the Paseo adapter must preserve queued work, evidence, checkpoints and rollback records. Test vendor unavailability and clean rollback to a direct runner.

### Initial installation and Tailscale access (bootstrap mode)

1. **Inventory first:** compare installed OpenCode/Codex, node identities, existing Tailscale grants/ACLs, host firewall policy, ports, running services and dirty repositories. Pin an official Paseo release and record source/version, backup, integrity evidence and rollback. Do not run a second daemon accidentally on the same host.
2. **miniwin first:** install Paseo using its documented desktop installer or reviewed CLI package as the **normal owner account**, not SYSTEM/Administrator. Start bound to localhost for the first read-only health/UI checks. Do not enable schedules, auto-delegation, plugins or agent-to-agent orchestration tools yet.
3. **Tailscale direct path:** use the official documented `daemon.listen` setting bound to the **specific node's Tailscale IPv4** on port **6767**, **not `0.0.0.0`**. Set Paseo password authentication **before** permitting remote connections. Use encrypted tailnet transport; apply/review least-privilege Tailscale **grants/ACLs** and effective host firewall rules so only approved owner management devices can reach the endpoint. Tailscale membership by itself is not sufficient isolation. Any ACL/firewall/security-policy change needs the explicit reviewed change scope; do not silently broaden existing rules. The optional Paseo relay stays off for the initial direct-Tailscale trial.
4. **Prove both sides:** localhost health/UI, password-denied API/WebSocket access, owner Tailscale client connection and session control, family/unauthorized-device denial, and LAN/public-network refusal as designed. The public health endpoint may remain unauthenticated; treat it only as liveness, not proof of access control. Verify reboots/restarts and capture exact bind/owner/route evidence; never infer remote security from a successful UI login alone.
5. **One owner-approved cloud work package:** the owner may select **one existing cloud subscription** (for example, an existing Codex subscription) to have an **interactive Codex session** perform Paseo setup and bounded checks. Record the selected provider, task ID, covered hosts/repos, scope, permissions, usage cap if enforceable, expected calls, expiry and revocation; do **not** let local OpenCode workers inherit cloud credentials or `paseo` controls capable of starting cloud providers. In bootstrap mode, each **new paid/cloud assignment** still requires owner initiation/approval; do not assume the first approval permits later independent cloud calls. Owner-initiated Codex can use its ordinary subscription allowance; no claim of unlimited or free usage.
6. **OpenCode smoke test:** launch one harmless, independently verified local-only OpenCode task via Paseo, from an isolated fixture worktree; prove exact backend, no cloud fallback, shell compatibility, test result and saved session. **Then** try an owner-approved Codex session through Paseo only within its granted task scope.
7. **mac-llm second:** repeat only validated, host-appropriate install and direct-Tailscale checks; test remote agent/session access without disrupting Mac model residency. A Mac worker and Windows worker can have different local models; keep the common node/integration schema. Delay automatic cross-node assignment until authorization/leases/resource scheduling have passed.
8. **Adoption gate:** assess whether Paseo meets session supervision, remote/mobile access, worktrees and review needs, and what is **missing** for a canonical cross-project board, node resource scheduling and per-task cloud approval. Preserve the exact vendor/version/adapter evidence. Reject or replace Paseo with a provider-specific adapter swap if it fails; do not rebuild VibeSetup around an unverified Paseo feature.

**Operational boundary:** Paseo runs installed agents with the permissions and credentials available to its daemon account. A Paseo password is authentication to the daemon, **not** full role-based authorization. Therefore its daemon is an **owner-only management surface** during bootstrap: no child WebUI accounts or agent sessions may connect to it, directly or via generic SSH/API/CLI forwarding. Cloud-capable CLIs and credentials must be isolated from unattended local-worker execution by enforceable OS/process/credential boundaries, not just a prompt that says “do not use Codex.” Paseo's optional orchestration tools can be disabled, but a shell-capable worker with access to the Paseo CLI can still launch another provider; enforce denial at the process/credential and execution-gateway boundaries.

**Not installed by this README.** These are documented target steps and acceptance tests. Follow the current vendor instructions for the pinned release rather than treating illustrative paths/commands as a verified deployment script.

### Cloud bootstrap and eventual autonomy

| Mode | Cloud-capable Codex via Paseo | Local OpenCode | Automatic deployment |
|---|---|---|---|
| **Bootstrap (current target)** | Human launches/approves each bounded cloud assignment with an existing subscription; log usage and evidence | Owner-supervised, one isolated fixture/worktree at a time until reliable | No unreviewed privileged or risky production changes |
| **Controlled pilot** | Still human task-specific approval | Small local queue, bounded tests/recovery, independent acceptance | Only explicitly authorized reversible services |
| **Autonomous operation (future)** | Still requires an enforceable task-level grant before any external inference | Resource-aware scheduling, safe retry, checkpoints and verified scopes | Routine low-risk deployment by policy; human review for security expansion, identity, data risk and spending |

**Milestone ordering, not a calendar promise:** owner's Paseo+Tailscale miniwin pilot **now/first**; one local agent and one explicitly approved Codex session; optional Mac connection; then adapter portability/adoption decision **before** building any competing dashboard. Reliable worker claims, authorization and safe two-host scheduling remain separate acceptance gates; a working Paseo installation does not certify VibeSetup autonomous readiness.

**Paseo references reviewed 2026-11-01:** [Getting started](https://paseo.sh/docs), [Providers](https://paseo.sh/docs/providers), [Security](https://paseo.sh/docs/security), [Connectivity/Tailscale](https://paseo.sh/docs/connectivity), [Configuration/password](https://paseo.sh/docs/configuration), [TypeScript SDK](https://paseo.sh/docs/sdk), [Orchestration](https://paseo.sh/docs/orchestration). Review the pinned release before running commands: vendor interfaces and security defaults may change. Tailscale [grants](https://tailscale.com/docs/features/access-control/grants) provide network-access policy; their existence does not replace application authentication or OS permissions.

## Resource-aware scheduling and SETI@home-style nodes

An enrolled node reports capability, eligibility and resource state, not intrusive details about the person using it. The central scheduler must respect local controls and interactive workloads.

- If miniwin is gaming or generating media, compatible coding work can run on the Mac. If the Mac is occupied, try miniwin. If both are busy, **wait**.
- Distinguish `WAITING_RESOURCES` (no attempt used) from `RETRY_SCHEDULED` (bounded transient error), `BLOCKED` (needs human/policy resolution), and `FAILED` (genuine execution failure).
- Use configurable jittered backoff, e.g. 5 → 15 → 30 → 60 minutes, with capacity-change event wakeups. A long occupied period cannot flood logs, restart models repeatedly or fail the whole queue.
- Provide **manual availability release / recheck now** from board and local tray agent. That notifies the scheduler to re-evaluate promptly; it does not override real GPU/memory constraints or a user's local pause.
- A future lightweight tray/menu-bar component provides Available When Idle, Pause, Resume, current work, reservations and local override. Central schedules and limits apply, but the local user can pause participation immediately. Emergency stop may require task recovery.
- Support additional nodes, e.g. an RTX 3080 PC, by enrolling and configuring the **same** codebase. No public volunteer-computing or untrusted third-party workers are implied.
- A task is migrated via a durable checkpoint, isolated workspace and replay-safe work item; **not** by pretending an in-memory LLM conversation can teleport to a different GPU.

## Autonomous development, deployments and recovery

Within declared per-project and per-node policies, suitable workers may edit code, install approved development dependencies, run tests, make **small atomic commits**, merge/integrate and deploy routine updates, including family-facing apps. Tests, service-specific health checks, before/after evidence and a **verified rollback** are compulsory. Changes to privileged/security-sensitive infrastructure receive stronger acceptance and may require approval.

A production-quality execution system needs ownership leases, crash recovery, deduplicated work, append-preserving results, bounded retries, immutable receipts, audit logs and disaster recovery for its own state. Keep deployment units and file ownership narrow. A rollback of source does not automatically reverse schema migrations, outputs or external side effects; refuse automated rollback when unsafe and request operator intervention.

**Morning coffee summary:** per-project tasks completed, commits and diffs, tests and independent validation, deployed versus unmerged status, recovered/failed attempts, resource waits, approval requests, cloud calls/expenses, and supported one-action review/keep/revert operations with a clear blast radius.

## Cloud and spending policy: default deny

**Automatic cloud use is OFF for all routes—including free cloud models.** Local inference is the default. **Bootstrap exception:** the owner has chosen to use **one existing cloud subscription** to **manually initiate a scoped Paseo installation/integration task**; this is a task-specific authorization to be recorded, *not* authorization for automatic cloud routing or further assignments. The selected subscription/provider and exact spend/usage constraints must be confirmed before the first Codex call. A later task may receive an *explicit, narrow, revocable* authorization to use a specified external provider and model; an authorization is bound to task ID, project, allowed data, expiry, maximum calls/tokens, and (for chargeable routes) an owner-approved monetary ceiling. Even a zero-cost model transmits data externally and requires approval.

| Route | Unattended use without a task-specific grant |
|---|---|
| Local, authorized model | **Allowed**, subject to resource/security policy |
| Verified free external model | **Denied** |
| Paid external model | **Denied** |
| Unknown cost, route or fallback | **Denied** |

Validate the real endpoint/provider, upstream account entitlement and possible fallbacks before honoring an approved cloud grant. Rate limits/zero-price metadata alone are not guarantees of zero charges. Disable implicit paid fallback and prohibit credential inheritance by non-approved workers. All potentially chargeable software purchases/downloads and external spending require a human decision. Report usage and cost provenance; when uncertain, fail closed.

## Creative and research services

- **Images:** The owner reports working image generation in Open WebUI. Preserve that experience and its shared family output path. Separate VibeSetup image-API admission was previously accepted in a *closed* state; reconcile exact generation paths before changing either. Do not equate successful health checks with enabled/authorized image generation.
- **Video:** On-demand ComfyUI video model load when the owner asks. Safely park competing coding workloads, load the selected model, and restore eligible workers after completion. Video generation itself has not been accepted.
- **Research:** Optional, low priority; local by default. Any cloud model or external data disclosure requires task-specific permission.

## Acceptance targets: private production quality

Engineering readiness is not the same as public launch or a requirement for full redundant high availability. Define, test and evidence:

1. **Security:** family account isolation; negative tests preventing child-origin cross-node control (direct API, worker queue, SSH proxy, prompt/tool and forged task paths); secrets and permissions; no unapproved external inference or spending.
2. **Reliability:** model/service health and bounded self-healing; eligible-host failover after durable recovery; no retry storms; repeatable install/upgrades/restore and rollback; observable degradation.
3. **Worker integrity:** no double ownership, lost attempt evidence, orphaned jobs or blind branch merge; independent task tests and reproducible receipts.
4. **Usability:** one board, labels and approvals; local pause/resume and manual resource wake; clear morning review with actual revert capability.
5. **Value:** independently accepted useful tasks per week, review burden, local-only work ratio, measured context/OOM rates, recovery success and operational maintenance time.

**Release in stages:** (a) one reliable supervised local worker; (b) durable project aggregation and protected multi-user WebUI; (c) tested idle scheduling/self-healing and two-node failover; (d) bounded unattended deploy/rollback; (e) optional third-node tray and video. Family access should not be enabled until the relevant security acceptance passes.

## Verified snapshot and current constraints

Historical reports establish working bounded OpenCode tools/feedback, local authenticated inference, gateway/MCP acceptance, and the **Phase 3A contained image API** with generation admission closed. The owner reports a functioning separate Open WebUI image workflow. The Mac 30B model produced a Metal out-of-memory error during an OpenCode run. The local worker queue still has documented claim/liveness/retry/result-persistence defects and is **not accepted for unattended/concurrent use**. A newer acceptance document records a partial architecture ledger of **36 PASS / 7 BLOCKED** at its dated scope audit; that is not a fresh runtime probe or a declaration of overall production GO. Never overwrite older evidence or assume a planned feature works simply because it appears here.

Refer to [Architecture](ARCHITECTURE.md), [Operations](OPERATIONS.md), [Status](STATUS.md), [Architecture acceptance](ARCHITECTURE_ACCEPTANCE.md), root [Agent rules](agents.md), and `overnight/architecture-confidence/CHECKPOINT.md` for current operational truth and resumption. Preserve existing services, accounts, model aliases, guards, security containment and rollback records during migration. The miniwin guard's hidden-window startup change is recorded in current operating docs and was tested in a running session, not across reboot.

## Next practical milestone

First: preserve checkpoints and translate this agreement into an ADR; **install Paseo experimentally on miniwin now**, initially localhost-only, using **one owner-selected, explicitly scoped cloud subscription** for the Codex setup assignment if desired. Secure and verify the direct Tailscale owner-only path (port 6767, authenticated, no wildcard listener or broad tailnet access), and prove one safe local OpenCode task plus one explicitly approved Codex session. Next: connect mac-llm under the same optional adapter/profile, prove a direct OpenCode alternative and decide which Paseo features to reuse. In parallel, fix the existing worker ownership/result bugs and implement **enforceable principal/node/task authorization** before family access or unattended cross-host operations. Add the common node-agent profile, resource scheduling and two-host recovery **incrementally**, with explicit rollback and no premature changes to production model/media paths.
