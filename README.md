> **2026-11-04 routing deployment:** miniwin serves the six primary aliases; coding fallback is local Qwen -> subscription Sol Medium -> Gemini Flash -> Gemini Argon. Mac hosts are clients. Sonar and live Tavily -> Sol High research fallback passed acceptance. Gateway authentication was strengthened and its listener restricted to Tailscale. See [deployment evidence, client limitations and rollback](docs/migrations/2026-11-04-miniwin-routing-deployment.md).

# VibeSetup

**A private, production-engineered, local-first AI workshop for coding, creativity, and autonomous work.**

> **Mission:** Turn human-directed ideas into useful, testable, reversible progress across multiple projects. Use the computing resources already available at home, respect the people using those computers, preserve security and privacy, and let the owner review results over morning coffee—not babysit individual agents.

**Document status (2026-11-04 routing update; control-plane snapshot dated 2026-11-02):** This README separates **historically verified functionality** from the current architecture. **Paseo (@getpaseo/cli + Desktop App) on miniwin is the active agent-session and Git worktree control plane (bound to Tailscale 100.96.121.73:6767 with password auth)**, not an accepted production dependency. The previous GitHub Issues/Projects + Paseo proposal is **superseded and on hold**; do not implement it without a new owner decision. GitHub remains the Git/PR host, not the chosen Kanban. Legacy `LLM_Tasks/` and `LLM_Results/` queues and the legacy Codex Scheduled Task have been **retired and deleted by owner decision** to eliminate dual-writer risks. Historical evaluation traces have been moved to `archive/overnight/`. The codebase is structured as a clean modular monorepo (`pyproject.toml`, `src/vibesetup/`, `adapters/`, `config/`). Actual runtime state and acceptance evidence take precedence over this document.

## Product principles

1. **One codebase; configurable, peer-capable nodes.** VibeSetup is a single monorepo and software architecture across Windows, macOS, and potentially additional hosts. A node installs the components appropriate for its profile. There are no independently developed “server” and “client” codebases to maintain.
2. **Nodes are peers in implementation, not in privilege or hardware.** The same node software can expose model inference, execute work, host a control-plane capability, provide creative services, or simply report resources. Hardware capacity and authorized capabilities differ. Equality of node architecture must never imply unrestricted trust between hosts.
3. **Production-quality private operations.** Design and verify security, identity, isolation, observability, recovery, upgrades and rollback. VibeSetup is not intended for public hosting, but should be reliable enough for family use.
4. **Human activity has priority.** Coding work opportunistically uses idle resources. Gaming, interactive Mac use, image creation and video production take precedence over background workers. No available resource is a *wait*, not a failure.
5. **Autonomy with accountability.** Authorized agents can make small, atomic commits, run tests, deploy routine changes and recover or roll back safely. Preserve exact ownership, execution evidence, rollback procedures and a readable morning report.
6. **Local default with convenience-first managed failover.** miniwin is the sole model gateway. Default coding requests use local Qwen (`vibe-fast`), then subscription-backed Sol Medium, Gemini Flash and Gemini Argon when needed. Mac hosts are gateway clients. Sonar research uses a separate Tavily basic → Sol High workflow. Only the approved providers and existing spending limits are allowed.
7. **Single task authority after acceptance.** Pilot **Paseo** as the one private Kanban, task store, workflow and agent/session controller. When—and only when—its migration, export, restart, permissions and overnight tests pass, Paseo becomes the sole active task-state authority. Preserve task IDs, repo/PR links and protected evidence in a portable mapping. Do not run the legacy queue, GitHub Projects, Paseo or a custom VibeSetup task board as a second active scheduler. GitHub Issues may be linked when useful but do not own Kanban status.
8. **Bootstrap before autonomy.** Unattended workers still require verified ownership, isolation, testing and per-task execution authorization. The approved gateway fallback policy governs inference requests; it does not authorize additional paid providers, unreviewed privileges or unattended worker launches.

## What success looks like

You create or move cards in **Paseo's central, labeled board** for VibeSetup, ForeverAlts and future repositories. Moving an eligible card to an execution step auto-starts the selected agent in a controlled worktree; review steps remain human-gated. Paseo should coordinate supported Codex CLI, Claude Code CLI, Kimi CLI, OpenCode and Antigravity adapters on **miniwin**, with local and expressly authorized cloud models. The Mac is a client of miniwin and an optional coding host; Mac model serving is retired. Scheduled authorized overnight work should continue without an open laptop, leaving recoverable task history, repo/PR links and a morning **review / keep / revert** summary. These are acceptance targets—not claims of working deployment.

The platform also continues to provide enjoyable local **images** and, later, **on-demand video**. Research is optional and lower priority. A family member can use chat and image generation without acquiring infrastructure privileges.

Measure success in **independently accepted useful work**, not the number of services, configured models, or green health endpoints.

## Architecture: one product, many node profiles

**Single source tree:** shared integration contracts, node lifecycle, security/authorization, resource telemetry, interfaces and test suites. **VibeSetup does not reimplement Paseo's board, task-state or session manager.** Platform-specific code is an adapter within the same repository, not a second product. The desired packaging is one versioned release with components enabled or disabled by declarative configuration, in the spirit of an immutable/role-configured operating environment. Do not equate this goal with an obligation to use any particular OS or container runtime.

### Monorepo layout

```text
vibesetup/
  go.mod                       # Go module for new tooling
  cmd/                         # Go commands, including vibe-research
  internal/                    # Go libraries
  pyproject.toml               # Existing Python package/compatibility tooling
  src/vibesetup/               # Existing Python modules; migration to Go in progress
    tools/                     # Unified CLI utilities (sync, search, notify)
  adapters/                    # Lightweight OS-specific runners & wrappers
    os-windows/                # Windows PowerShell & CMD shims, Task Scheduler hooks
    os-macos/                  # macOS bash shims, LaunchAgents, osascript hooks
  config/                      # Declarative configuration & node profiles
    profiles/                  # Node hardware/model profiles (miniwin.yaml, mac-llm.yaml)
    gateway/                   # LiteLLM routing configurations
  templates/                   # Component templates (apps/, configs/, guards/, services/)
  tests/                       # Unit, integration, and security test suites
  archive/                     # Historical benchmark runs, evaluation outputs, and debris
```

### Configurable components

| Component capability | Function | Example placement (not hardcoded) |
|---|---|---|
| `node-agent` | Identity, enrollment, heartbeat, resource status, local pause/resume, bounded work execution | Every enrolled worker node |
| `inference` | Load/serve configured local model, report available context and health | miniwin; Mac hosts are clients |
| `work-executor` | Enforce VibeSetup authorization/resource policy on approved Paseo-run or manually approved local work | miniwin first; other nodes only after acceptance |
| `coordination` (future/conditional) | Resource admission, bounded dispatch attempts and recovery where Paseo cannot enforce required policy; **never a second task queue or scheduler** | One authorized coordinator if evidence requires it |
| `paseo-integration` | Narrow documented task/workflow/automation/session references, Git/PR evidence and policy hooks; Paseo is the candidate board authority | Owner-only Paseo backend on miniwin |
| `github-link-adapter` (optional) | Link repository Issues/PRs and safe commit/CI evidence; **not** GitHub Projects Kanban writeback | Scoped repository permissions only |
| `agent-runner-adapter` (fallback) | Minimal direct local OpenCode fixture runner, inactive during Paseo ownership; not a competing scheduler | Explicit supervised recovery tests only |
| `media` | Image/ComfyUI workflows, model lifecycle and GPU reservations | Node with compatible GPU/software |
| `research` | Sonar web research; Tavily basic → Sol High fallback | Windows/Mac workflow clients through miniwin |
| `operations` | Health, updates, backup/restore, telemetry and recovery | According to profile and trust policy |

**Logical coordination is not a privileged species of node.** Before cutover, the existing legacy task records retain their current operational status; after acceptance, Paseo owns durable tasks, workflows and sessions. A VibeSetup execution claim is a *policy lock/receipt*, never a second authoritative task status. If a resource-aware coordinator proves necessary, start with one active coordinator, idempotent dispatch keys and crash-safe locks; prevent it and the legacy worker from scheduling the same work. Controlled failover is a future requirement, not achieved high availability.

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
    paseo_integration: false  # pilot only; enable after scoped credentials and safety checks
    media: true
  resource_policy:
    only_when_idle: true
    local_pause_wins: true
  management_origin_eligible: true
```

The Mac profile disables model serving and enables client components; it uses the same codebase. A future RTX 3080 PC could enable only `node_agent`, `inference` and `work_executor`; no forked lightweight-node codebase is allowed. Node identity, operator authorization and installed privileges are separate concepts—an `id` or boolean in an editable file must not grant administrative authority by itself.

### Northbound, east–west and southbound boundaries

| Direction | Interfaces and contracts |
|---|---|
| **Northbound** | **Paseo** Kanban/workflow/automation and owner mobile review (pilot); WebUI chat for permitted family use; morning report and approved local controls |
| **East–west** | Versioned identity/authz, host capabilities/heartbeats, resource eligibility, at-most-one execution lock per task, event/result receipts; no replicated Paseo board database |
| **Southbound** | **Paseo** ACP and supported native-agent sessions/worktrees, inactive direct OpenCode recovery fixture, LM Studio/MLX/LiteLLM, Git, test runners, Windows/macOS adapters, GPU allocation, Open WebUI, ComfyUI |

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

## Project model and one Paseo task authority (conditional)

Individual repositories—VibeSetup, ForeverAlts and future projects—own their code, standards, tests, deployment policy and permitted secrets. Each task executes in its own repository checkout/worktree; agents must not mix context, permissions or dirty changes.

**Preferred pilot: Paseo as the board and execution authority on miniwin.** Configure an owner-only workspace with an explicit `Backlog → Ready → Running → Review → Done` workflow and `Blocked` policy gate. Test a card dragged into `Running` launching exactly one selected agent, and a transition into `Review` requiring human validation. Confirm how multiple repositories appear in one usable overview before calling it a central board. GitHub remains the repository, commit and PR system. A linked Issue is optional context, not a second Kanban or dispatcher. Never infer `Done` merely from agent text or a process exit: link diff, independent tests, commit/PR, acceptance and approved status transition.

**Authority during transition:** Paseo is **not** authoritative just because its pilot is installed. The legacy Markdown queue (`LLM_Tasks/` and `LLM_Results/`) and its Codex Scheduled Task have been retired and deleted to ensure zero dual-writer contention. Use isolated synthetic fixtures; keep Paseo automation disabled for non-fixture repositories. After successful board, export/backup, authentication, agent, scheduler, crash and reconciliation tests, the owner can approve production task authority in Paseo. Never enable a GitHub Projects or Paseo bridge as another task-state writer.

Keep secrets, private prompts, private host/network details and raw logs out of GitHub Issues/PRs and other externally visible task metadata. Restrict Paseo access to the owner: the UI and API are privileged because workspaces can launch shell-capable CLIs.

`docs/cleanup-log.md` (formerly root `CLEANUP_LOG.md`) remains persistent **architecture/audit working memory** for Codex, with phases, file maps and `RESUME HERE` checkpoints. It is not a task queue; proposed deletions need reachability/tests and owner review. Match agents to project and resource needs, not permanent project personalities. Codex is initially preferred for difficult planning/review; OpenCode with local models is a candidate for bounded unattended execution, subject to measured reliability.

## Preferred agent control plane: Paseo (pilot, not production acceptance)

**Decision update (2026-11-01):** **Pilot Paseo first on miniwin; hold GitHub Projects + Paseo.** Paseo is attractive because it combines board drag-to-start, repo worktrees, multi-agent sessions and built-in time-based automations. Selecting it as the pilot does **not** authorize installation, network exposure, unattended cloud calls or migration of real tasks. No Paseo instance or CLI behavior is certified by this README.

### What the pilot must prove

1. **Native Windows host and durability:** pin an official Paseo release, verify installer/checksum and back up existing state. The preferred host is **miniwin** under an ordinary owner account, using a local-only listener at first. Paseo's documented `paseo service` supports Linux systemd and macOS launchd, **not native Windows Service Control Manager**. A desktop/foreground process is not proof of overnight service survival. Test sleep/lock, user logoff, process crash, Windows Update/reboot, app relaunch and data recovery. If an OS-managed unattended launch is needed, design and gain separate approval for its account, PATH, credentials, working directory, process tree, updates, restart policy and Windows security impact. Do not quietly install an arbitrary service wrapper.
2. **CLI compatibility on miniwin:** discover actual installed binaries, versions and account access. Verify Codex CLI, Claude Code CLI, Kimi CLI, OpenCode and Antigravity individually with isolated fixtures; distinguish interactive terminal passthrough from **structured ACP/native profiles that schedules can use**. Paseo's Antigravity integration requires the ACP `agy_acp_server.exe` **and** its companion harness on Windows; an existing `agy` CLI alone does not validate it. Verify available models, mode, tool/permission prompts, path handling, worktree branches, log/provenance capture and resumption before using any profile unattended.
3. **Drag-to-work and review:** one synthetic card moved to `Running` should start **one** designated worktree agent; a human Review gate stops unsafe continuation. Exercise duplicate card/step events, retries, agent crashes, changed branches and conflicting edits; preserve failed outcomes as evidence.
4. **True scheduled overnight work:** test Paseo's workspace cron automation using a supported **Worktree/structured agent profile**, explicit repository and base branch, max concurrency **1**, no fallback provider and a review step. The desired **00:20 overnight start and every-five-hour cadence** are candidate schedules, subject to confirming timezone, task intent and non-overlap. Prove actual unattended firing, timestamp/timezone accuracy, backlog/concurrency behavior, bounded retry and clear `skipped` or `failed` receipts. Test outage during schedule, restart, interrupted shell work, unknown result, duplicate prevention, and morning recovery. Do not assume that every missed firing is backfilled or that a run marked triggered has completed useful work.
5. **Protected phone/remote oversight:** Paseo provides browser/mobile UI, but its backend documentation warns that a default network listener may be `0.0.0.0` with authentication off. Begin localhost-only. Verify exact bind/authentication/TLS and user/device admission before any owner-only Tailscale exposure, with denial tests for family clients and public/LAN routes. Do not change Tailscale ACLs/grants, SSH access or firewall rules without explicit owner approval of the exact diff; Tailscale membership by itself is not application authorization.
6. **Mac remains optional:** miniwin can run CLI agents while the owner operates from the Mac via approved SSH. Mac CLI clients use miniwin's gateway; Mac model serving is retired. Coding execution directly on the Mac is an optional, separately accepted capability. Paseo can use SSH remote executors where supported, but **native Windows is not a supported remote SSH executor destination**; this does not block a miniwin-hosted pilot. Any later Mac executor trial must prove gateway access, SSH policy, worktree paths and resource priority without interrupting interactive work.
7. **Failure and exit:** export Paseo workflow/automation definitions and task/evidence mappings, back up its durable state, prove restore/upgrade and clean uninstall. A failed pilot leaves legacy task/results untouched and GitHub repository/PR history intact. Document PASS/PARTIAL/NO-GO before promoting the new task owner.

### Scoped bootstrap, credentials and autonomy

Paseo runs agents with the executable paths and credentials accessible to its backend/executor account. **A workflow prompt is not a security boundary.** Keep it an **owner-only operator surface**; family WebUI users do not inherit any backend, API or shell tools. While in bootstrap, run one synthetic local-only OpenCode worktree with verified endpoint and **zero external fallback**. Try any Codex/Claude/Kimi/Antigravity cloud route only as a manually owner-initiated, specifically granted task. Agents that possess unapproved provider credentials or can spawn a cloud CLI via shell cannot be trusted for unattended local-only schedules; isolate them by OS account/process/secret permissions or keep automatic execution disabled until effective denial is tested. Local-versus-cloud classification depends on the **actual endpoint**, not the CLI brand.

| Mode | Permitted agent work | Schedule and deployments |
|---|---|---|
| **Bootstrap / current target** | Manual, owner-supervised fixture work, local-first; separate explicit grants for any external models | Schedules off; no automatic privileged deployment |
| **Controlled overnight pilot** | Structured local-only agent profiles after endpoint/credential enforcement and recovery proofs | Small isolated worktrees, one active scheduled owner, human Review, evidence-based safe rollback |
| **Autonomous operation (future)** | Policy-enforced local tasks plus separately task-granted external calls | Repeatable overnight recovery, resource admission, limited reversible releases and human gates for risky operations |

**Milestone ordering:** inventory the miniwin runtime and current scheduler; establish exact Paseo release/security baseline and isolated workspace; test card drag-to-start and the CLI matrix; prove Windows restart/liveness; manually fire a local-only automation; then validate the proposed overnight cron with recovery and no-cloud tests. Only afterward consider one-owner legacy cutover, cross-repository usage, phone control, Mac executor and production autonomy. A functioning desktop Kanban by itself is **not** sufficient acceptance.

**Vendor references reviewed 2026-11-01:** [Paseo Windows support](https://paseo.ai/docs/windows-support), [Tasks and workflows](https://paseo.ai/docs/tasks-and-workflows), [Agents and profiles](https://paseo.ai/docs/agents-and-profiles), [Automation and MCP](https://paseo.ai/docs/automation-and-mcp), [Run as a service](https://paseo.ai/docs/run-as-a-service), [Mobile remote access](https://paseo.ai/docs/mobile-remote-access), [Security](https://paseo.ai/docs/security-and-trust), and [Tailscale grants](https://tailscale.com/docs/features/access-control/grants). Revalidate pinned-release behavior; a documentation statement is a test hypothesis, not a deployment receipt.
## Resource-aware scheduling and SETI@home-style nodes

An enrolled node reports capability, eligibility and resource state, not intrusive details about the person using it. The central scheduler must respect local controls and interactive workloads.

- If miniwin is gaming or generating media, prefer to **wait** until it is safely idle. Mac coding execution is an optional, separately accepted future fallback; do not interrupt Mac interactive use to keep a queue moving. If no permitted capable node is free, **wait**.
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

## Model routing, unified taxonomy and provider spending

miniwin serves the gateway at `http://100.96.121.73:4000/v1` over Tailscale. Windows and Mac clients share an intuitive, prefix-based 3-tier model taxonomy designed to make cost and billing transparent:

- **`vibe-` (Tier 1: Local Silicon):** Hosted on `miniwin`'s local RTX 5080 (16GB VRAM) via LM Studio. Free, unlimited, private ($0.00 metered).
- **`subs-` (Tier 2: Flat Subscription Quota):** Proxied via LiteLLM's `chatgpt/*` OAuth bridge using ChatGPT Plus. Flat monthly fee ($0.00 metered credits).
- **`cred-` (Tier 3: Metered Cloud Credits):** Google Gemini models via OpenRouter. Paid credits strictly enforced under a hard \$15.00/month budget cap.

See [Unified Model Routing Architecture](docs/architecture/UNIFIED_MODEL_ROUTING.md) for complete details on client isolation, token sanitization, and failover mechanics.

| Unified Identifier | Prefix / Cost | Backend Target | Role / Purpose | Legacy Aliases |
| :--- | :--- | :--- | :--- | :--- |
| `vibe-fast` | `vibe-` ($0.00) | LM Studio `qwen3-14b` | Default quick coding & refactoring | `fast`, `gpt-4o`, `gpt-4o-mini` |
| `vibe-research` | `vibe-` (Free/Low) | OpenRouter `perplexity/sonar` | Native web research & citations | `research` |
| `vibe-embed` | `vibe-` ($0.00) | LM Studio `nomic-embed-text-v1.5` | Local semantic embeddings | — |
| `subs-gpt-developer` | `subs-` (Flat Sub) | LiteLLM `chatgpt/gpt-6.1-sol` (Medium) | Primary interactive implementation | `gpt-sol-developer`, `cloud-chatgpt-sol` |
| `subs-gpt-architect` | `subs-` (Flat Sub) | LiteLLM `chatgpt/gpt-6.1-sol` (High) | Deep engineering & refactoring | `gpt-sol-architect` |
| `subs-gpt-specialist` | `subs-` (Flat Sub) | LiteLLM `chatgpt/gpt-6-astra` | Bounded edge-case review | `gpt-astra-specialist` |
| `cred-gemini-developer` | `cred-` (Metered) | OpenRouter `google/gemini-3.8-flash` | Automated failover (1M context) | `gemini-developer`, `cloud-gemini-flash` |
| `cred-gemini-architect` | `cred-` (Metered) | OpenRouter `google/gemini-4-argon` | Terminal audit failover (1M context) | `gemini-architect`, `cloud-gemini-argon` |

### Client Isolation & Subscription Boundaries
- **Native macOS `ChatGPT.app`:** Completely decoupled from LiteLLM. Uses native OpenAI model definitions (`gpt-6.1-sol`, `gpt-6-astra`, etc.) in `~/.codex/config.toml` with zero custom `model_catalog_json` injection, preventing schema crashes and model picker corruption.
- **Antigravity:** Operates on its native internal Google AI Pro quota; accesses outside tools, file operations, and git via MCP (`litellm-gateway`).
- **Paseo & OpenCode:** Connect directly to the sovereign LiteLLM gateway (`http://100.96.121.73:4000/v1`) using the unified `vibe-`, `subs-`, and `cred-` routes.

Default coding fallback is **Qwen (`vibe-fast`) → subscription Sol Medium (`subs-gpt-developer`) → Gemini Flash (`cred-gemini-developer`) → Gemini Argon (`cred-gemini-architect`)**. Sol High requests can fall back to Sol Medium, Flash, and Argon. Flash falls back to Argon; Argon is terminal. Legacy aliases map transparently to their prefixed counterparts. No additional paid provider is enabled on exhaustion.


Google quality escalation follows **Gemini Flash (`gemini-developer`) -> Gemini Argon (`gemini-architect`) -> optional Astra Medium Specialist**. Legacy `cloud-gemini-flash` / `cloud-gemini-argon` selections use the same path. The final Specialist is the existing OpenAI subscription route; no third Google model or new provider is added. Google reviews stay within existing spending limits and await owner approval. OpenCode/Paseo provide `gemini-developer` and `gemini-architect` agent modes. Google reasoning settings and LiteLLM fallback chains are unchanged. Native Codex Google/Responses compatibility is not established by this pilot; use a supported client and transfer the handoff manually. See [Google escalation checks and rollback](docs/migrations/2026-11-05-google-advisory-escalation.md).

**Advisory escalation pilot (2026-11-05):** Developer (Sol Medium) recommends Architect (Sol High) after two distinct unsuccessful repair/check cycles against the same acceptance criterion, or earlier for a concrete unresolved design question. Architect can then recommend Specialist (Astra Medium). The agent explains the reason, saves a sanitized handoff, and waits for your selection/approval unless that continuation is already authorized. It does not automatically call a second model to grade ordinary answers. Repeated unchanged tests, unavailable resources, missing information, and infrastructure errors are not counted as failed repairs. Counts and evidence survive compaction through the saved record.

This quality workflow is separate from LiteLLM's error/context-overflow fallbacks. A weak answer does not itself produce a router error. Explicit reviews should disable fallbacks where supported and report unknown/downgraded routing honestly. Astra Medium is a different model family, not a claim that its effort label ranks above Sol High. A live baseline found the previously unspecified Astra default was already Medium; the pilot makes that setting explicit. Small synthetic trials check behavior and usage only, not a general intelligence ranking or a guaranteed cost saving.

Use the OpenCode model picker or its `architect` / `specialist` primary agents; Paseo exposes the same gateway models through its underlying agent. Optional Codex CLI profiles are `codex -p developer`, `codex -p architect`, and `codex -p specialist`. Existing sessions may need to reload instructions. The native Codex desktop model selector is not necessarily the LiteLLM provider; pass the handoff manually and identify the actual profile. See [workflow, limits and client paths](docs/agent-guides/MODEL_ESCALATION.md), [handoff template](docs/agent-guides/HANDOFF_TEMPLATE.md), and [trial/deployment evidence](docs/migrations/2026-11-05-advisory-model-escalation.md).

The `vibe-research` command orchestrates **Sonar → Tavily basic search → Sol High** when the primary request fails, lacks sources or needs an explicit quality retry. A direct model call such as `aichat -m litellm:vibe-research` uses Sonar alone. Successful sourced Sonar answers do not trigger redundant Tavily searches. To retry an inadequate answer, use `vibe-research --fallback-reason "Evidence was stale" "Original question"`. Check important cited claims; URL syntax checks do not corroborate page content.

The existing OpenRouter key has a **$15 monthly cap**, explicitly retained by the owner after deployment inspection corrected the attachment's $10 assumption. ChatGPT routes use the existing subscription. Provider key limits and prepaid balance are distinct from LiteLLM's budget setting; no payment method or auto-topup setting was changed. Credentials stay in private stores or untracked configuration, not this README.

Configured per-route timeouts are local Qwen 45s, Sol Medium 180s, Sol High 300s, Gemini Flash 90s and Gemini Argon 180s. The gateway request timeout is 540s; common CLI wrappers allow 600s. The research command has its own 540s overall bound. These are configured limits, not a latency guarantee. The router uses zero configured retries, `allowed_fails: 1` and `cooldown_time: 60`. Resource waits never authorize evicting production models.

Live routing, Mac access, Sonar and Tavily/Sol High acceptance are recorded in the [deployment report](docs/migrations/2026-11-04-miniwin-routing-deployment.md), including native-client limits, spending observations and rollback. GUI acceptance is not inferred from a successful gateway call.

### Research in Paseo

All supported clients should expose the same approved gateway models and role names wherever their capabilities permit it. Research is a shared workflow in coding agents because direct Sonar does not support their tool definitions.

In Paseo, choose the **Research (Sonar workflow)** profile. It uses Sol Medium with OpenCode's `research` agent, which runs the `vibe-research` command. Direct Sonar is excluded from OpenCode's model picker because it rejects coding tool definitions such as `edit`. Existing sessions retain their selected model; switch those sessions to Sol Medium and research mode, or start with the research profile.

In OpenCode, select the **research** agent, or run `opencode run --agent research -m litellm/gpt-sol-developer "Your research question"`. The installed primary research agent was confirmed in OpenCode 2.1.4 on 2026-11-05. Agent discovery establishes availability; a complete OpenCode research conversation is not yet accepted.

### Cheatsheet & Quick Reference

- **Desktop Cheatsheet ([`CHEAT.md`](CHEAT.md)):** Unified cross-platform keybindings, workstation shortcuts, and AI operations for Windows (Komorebi/WHKD), macOS (AeroSpace), and Linux.
- **Windows HUD:** **Super + <** (`Win + <`) opens the native AutoHotkey HUD ([`komorebi.ahk`](templates/configs/komorebi/komorebi.ahk)) showing desktop shortcuts, model roles, and fallback chains. Press Escape to dismiss.
- **macOS HUD:** **Super + < / >** (`Cmd + < / >`) toggles the floating AeroSpace Cheatsheet HUD ([`cheatsheet-mac.py`](templates/apps/cheatsheet-mac.py)).
- **Unified Model Routing Architecture:** Full taxonomy, client isolation rules, and troubleshooting runbooks are documented in [`docs/architecture/UNIFIED_MODEL_ROUTING.md`](docs/architecture/UNIFIED_MODEL_ROUTING.md).

TranslucentTB was uninstalled on 2026-11-05 because taskbar transparency failed on Windows build 26220.9836. Its [saved configuration](templates/configs/windows/translucenttb.json) remains available for a future retry; the desktop launcher no longer starts it. A weekly check follows [upstream issue 1394](https://github.com/TranslucentTB/TranslucentTB/issues/1394) and official releases. See the [retirement receipt](docs/migrations/2026-11-05-translucenttb-retirement.md).

**Windows Update & Reboot Startup Self-Healing (`launch_workspaces.vbs`):** Windows feature/build upgrades (e.g., Windows 11 26H2 build `26320.10003` on 2026-11-18 and `26320.10022`) reset `HKCU\Control Panel\Desktop\ForegroundLockTimeout` back to `200000` ms or enforce a live `SPI_GETFOREGROUNDLOCKTIMEOUT` lockout (`2147483647` ms), which caused background-launched `komorebi.exe` to panic at `AllowSetForegroundWindow` (`komorebi\src\main.rs:219:13`). To prevent this:
- [`launch_workspaces.vbs`](templates/configs/windows/launch_workspaces.vbs) self-heals `HKCU\Control Panel\Desktop\ForegroundLockTimeout` to `0` (`REG_DWORD`), clears any stale `%LOCALAPPDATA%\komorebi\komorebi.sock` when `komorebi.exe` is absent, and logs startup state to `~/.config/vibesetup/desktop-startup.log`.
- [`komorebi.ahk`](templates/configs/komorebi/komorebi.ahk), `yasb.exe`, and `Flow.Launcher.exe` are launched **unconditionally before** the readiness loop. `komorebi.ahk` clears any stale `komorebi.sock` and runs `EnsureKomorebiRunning()` via a brief foreground-activation handoff (`VibeKomorebiBootstrap` + `AllowSetForegroundWindow` + direct `komorebi.exe` spawn) with bounded one-shot backoff on startup, while **`Win + Shift + O`** invokes `LaunchOrRecoverWM()` directly in-process (instead of hidden `schtasks`) so hotkey recovery inherits real user input foreground permission.
- [`launch_workspaces.vbs`](templates/configs/windows/launch_workspaces.vbs) gives the AHK foreground-handoff bootstrap the first 4 attempts (~8 seconds) before falling back to `komorebic.exe start --clean-state` across its 20-attempt (~40 second) readiness loop; `YASB`'s `KomorebiEventListener` automatically connects as soon as Komorebi's named pipe comes online.
- **Keyboard Input & Lock-Screen Layout Self-Healing:** The 2026-11-24 Windows 11 26H2 (`26300.9278`) update poisoned the Welcome/Lock screen (`HKEY_USERS\.DEFAULT`) with `Substitutes\00000414 = 00000480` (Uyghur Legacy), a corrupted `User Profile System Backup` (`0414:00000480`), and `CTF\Assemblies` / `0x00000444` (Tatar Cyrillic) entries while resetting `HKCU` input hotkeys. [`fix-keyboard-and-accessibility.ps1`](templates/apps/fix-keyboard-and-accessibility.ps1) audits (`-CheckOnly`) and enforces Norwegian (`00000414`) across both `HKCU` (preserving `WindowsOverride = en-GB`) and `HKEY_USERS\.DEFAULT`; [`launch_workspaces.vbs`](templates/configs/windows/launch_workspaces.vbs) runs `-UserOnly -Quiet` on every logon, and [`register-keyboard-guard-task.ps1`](templates/services/register-keyboard-guard-task.ps1) registers `VibeSetup-Keyboard-Guard` (`NT AUTHORITY\SYSTEM`, triggered at startup and on Windows Update `EventID=19`) to keep the Lock Screen intact across updates.

## Creative and research services

- **Images:** Coordinated GPU image admission enables local FLUX runners ([`vibe-image.ps1`](templates/apps/vibe-image.ps1), [`vibe-img.ps1`](templates/apps/vibe-img.ps1), and Open WebUI / Tailscale via [`vibe-server.py`](templates/services/vibe-server.py)) on miniwin's RTX 5080 without risking VRAM exhaustion or conflicting with coding workloads:
  - **Coordinated `qwen3-14b` Preemption:** When free VRAM is under 10 GB, image admission unloads *only* `qwen3-14b` via `lms unload qwen3-14b`. The LM Studio HTTP server (`:1234`) remains running so cloud fallback and server health are never disrupted.
  - **Guard Lease Coordination:** Active diffusion runners register an ephemeral lease at `C:\Scripts\vibe-image.active.json`. [`gpu-guard.ps1`](templates/guards/gpu-guard.ps1) inspects this lease in `Test-GameOrExclusiveWorkload` and defers recovery while FLUX/SDXL inference is active.
  - **Lazy Guard Recovery:** Upon image completion, the lease is released. After the standard 60-second cooldown, `gpu-guard.ps1` automatically reloads `qwen3-14b` back into VRAM for local coding tasks.
  - **Maintenance & Failsafe:** Image admission can be closed immediately for testing or maintenance by setting `$env:VIBE_IMAGE_ADMISSION = "closed"` or creating `C:\Scripts\vibe-image.maintenance`. Failing closed returns HTTP 503 before any GPU allocation or model side effect. Shared family outputs continue to be saved under `C:\family-media\images`.
- **Video:** On-demand ComfyUI video model load when the owner asks. Safely park competing coding workloads, load the selected model, and restore eligible workers after completion. Video generation itself has not been accepted.
- **Research:** Sonar web research through the approved OpenRouter route; Tavily basic → subscription Sol High on failure or inadequate evidence. Use the workflow command above and preserve source links and uncertainty.

## Workstation UX & Visual Polish Parity (`mac-llm` Reference)

Both operator workstations (`miniwin` on Windows 11 with **Komorebi + WHKD + YASB** and `mac-llm` on macOS with **AeroSpace + JankyBorders + Ghostty**) share a unified keyboard-driven tiling architecture and **Catppuccin Mocha** visual system.

### 1. Keyboard Standard: `miniwin` (Komorebi / Hyprland) as Source of Truth
`miniwin`'s [`whkdrc`](templates/configs/komorebi/whkdrc) defines the canonical muscle-memory standard across the mesh, modeled on Hyprland and Komorebi defaults (`Super` / `Win` as the primary window-manager modifier, with workspaces `1:web`, `2:code`, `3:term`, `4:gaming`, `5:chat`, `6:music`).
- **Why `mac-llm` adapts to `miniwin`:** Rather than maintaining two diverging mental models, [`templates/configs/aerospace.toml`](templates/configs/aerospace.toml) maps `Super` (`Cmd`) to match `miniwin` (`Cmd + 1..6` workspace switching, `Cmd + Shift + 1..6` move-and-follow, `Cmd + Arrows` focus, `Cmd + Shift + Arrows` window move, `Cmd + M` monocle/fullscreen, `Cmd + Shift + R` retile/balance, `Cmd + O` reload config, `Cmd + < / >` floating Cheatsheet HUD).
- **No `Win + Alt + H/J/K/L` on `miniwin`:** `miniwin` strictly uses `Win + Arrows` / `Win + Shift + Arrows` for directional focus and window movement; we intentionally do **NOT** configure `Win + H/J/K/L` or `Win + Alt + H/J/K/L` (preserving `Win + L` for Windows Lock Workstation and avoiding extra chord overrides).
- **Norwegian ISO Keyboard & macOS Native Clipboard Safety:** Using `Super + 1..6` for workspaces on `mac-llm` completely frees `Option + 1..6` so Norwegian currency/code symbols (`Option + 2` `@`, `Option + 3` `£`, `Option + 4` `\$`) work natively in every app. Only the 3 keys that would collide with macOS system clipboard/quit (`Cmd + C` Copy, `Cmd + V` Paste, `Cmd + Q` Quit) use `Alt` / `Cmd + Shift` (`Alt + C` close, `Alt + V` float, `Alt + Q` / `Cmd + Return` terminal).

### 2. `mac-llm` Reference Configurations & Rationale for `miniwin` Adoption
The following upgrades are live on `mac-llm` and serve as the reference blueprint for [`TODO-miniwin-coffe.md`](TODO-miniwin-coffe.md):

| Layer | `mac-llm` Implementation (Reference) | Rationale & Benefit | Corresponding `miniwin` Target ([`TODO-miniwin-coffe.md`](TODO-miniwin-coffe.md)) |
| :--- | :--- | :--- | :--- |
| **Window Borders & Mode Feedback** | **JankyBorders** (`borders`) with a 5px diagonal Catppuccin Mauve $\rightarrow$ Sapphire gradient (`0xffcba6f7` $\rightarrow$ `0xff89b4fa`) that shifts to 6.5px Red $\rightarrow$ Peach in AeroSpace `service` mode (`Alt + Shift + ;`). | Gives instant peripheral-vision feedback on which split pane has keyboard focus and whether the WM is in normal tiling vs. rescue/layout-surgery mode. | Switch [`komorebi.json`](templates/configs/komorebi/komorebi.json) from `Base16/Ashes` to `Catppuccin/Mocha` with rounded corners (`border_style: "Rounded"`) and state-distinct border colors (`Mauve` single, `Sapphire` stack, `Peach` monocle, `Green` float). |
| **Status Bar & Workspace HUD** | **Single Native Menu Bar + SwipeAeroSpace** with transparent appearance (`SLSMenuBarUseBlurredAppearance = false`), visible desktop state (`_HIHideMenuBar = false`), and 3-finger trackpad swipe overview. (SketchyBar permanently retired; no third-party top overlay bars). | Preserves 100% native macOS menu bar stability, Control Center, native system tray apps, and hardware notch compatibility without double-bar clutter or AppleScript lag. | Add a custom AI Mesh & VRAM Guard pill widget to [`yasb/config.yaml`](templates/configs/yasb/config.yaml) displaying RTX 5080 state (`Qwen3-14B`, `ComfyUI`, or `Gaming Lock`). |
| **GPU Terminal Shaders & Typography** | **Ghostty** ([`ghostty-config`](templates/configs/ghostty-config)) at 120Hz ProMotion ("More Space" $1800 \times 1169$), `0.88` frosted blur, `copy-on-select`, and real-time GLSL shaders ([`cursor_blaze.glsl`](templates/configs/ghostty/shaders/cursor_blaze.glsl), [`crt_bloom.glsl`](templates/configs/ghostty/shaders/crt_bloom.glsl)). | Smooth neon cursor comet trails make rapid cursor jumps across code/diffs immediately trackable; frosted blur and balanced padding improve contrast. | Enable `"copyOnSelect": true` and optional DirectX HLSL pixel shader (`experimental.pixelShaderPath`) in [`windows-terminal-settings.json`](templates/configs/windows-terminal-settings.json). |
| **One-Key "Coffee Shop Music Deck"** | **`vibe-deck`** ([`templates/apps/vibe-deck.sh`](templates/apps/vibe-deck.sh), `Alt + D` on Workspace `6:music`): strictly leaves `1:web` (Safari/Chrome) untouched and tiles **Top (~65%)** official `Spotify.app` reskinned with **Spicetify Catppuccin Mocha** auto-playing **StreamBeats - Lofi** (`spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO`) and **Bottom (~35%)** full-width `cava` 60fps Catppuccin gradient spectrum visualizer. | Preserves 100% native Spotify Lossless audio quality on `6:music` above a wide 60fps spectrum analyzer without ever moving browser windows off `1:web`. | Port `vibe-deck.ps1` + Spicetify Catppuccin Mocha to `miniwin` Workspace 6 (`spotify`) with **Top `Spotify` + Bottom `cava` (WASAPI Loopback)** only—never moving `chrome.exe` off Workspace 1 (`web`). |
| **Scratchpad & Cheatsheet HUD** | **`vibe-scratchpad`** ([`templates/apps/vibe-scratchpad.sh`](templates/apps/vibe-scratchpad.sh), `Alt + S`) + floating Ghostty **Cheatsheet HUD** ([`cheatsheet-mac.py`](templates/apps/cheatsheet-mac.py), `Super + < / >`). | Summons an on-demand floating terminal pocket or formatted shortcut reference over any workspace without disturbing the tiling tree. | Bind Komorebi's native scratchpad (`Alt + S`) alongside the existing `Super + < / >` Windows Terminal `cheatsheet.ps1` HUD. |
| **Unified Catppuccin Mocha TUI Suite** | Declarative Catppuccin Mocha configs for [`fastfetch`](templates/configs/fastfetch/config.jsonc), [`btop`](templates/configs/btop/themes/catppuccin_mocha.theme), [`yazi`](templates/configs/yazi/theme.toml) (inline Ghostty image/PDF previews), [`lazygit`](templates/configs/lazygit/config.yml), [`bat`](templates/configs/bat/config), [`zellij`](templates/configs/zellij/config.kdl), and `fzf`. | Every CLI and TUI utility opened inside a terminal split shares the exact same `#1e1e2e` / `#cba6f7` / `#89b4fa` palette as the window manager and status bar. | Deploy the same [`templates/configs/`](templates/configs/) TUI themes to `miniwin` and [`Microsoft.PowerShell_profile.ps1`](templates/configs/Microsoft.PowerShell_profile.ps1). |

## Acceptance targets: private production quality

Engineering readiness is not the same as public launch or a requirement for full redundant high availability. Define, test and evidence:

1. **Security:** family account isolation; negative tests preventing child-origin cross-node control (direct API, worker queue, SSH proxy, prompt/tool and forged task paths); secrets and permissions; no unapproved external inference or spending.
2. **Reliability:** model/service health and bounded self-healing; eligible-host failover after durable recovery; no retry storms; repeatable install/upgrades/restore and rollback; observable degradation.
3. **Worker integrity:** no double ownership, lost attempt evidence, orphaned jobs or blind branch merge; independent task tests and reproducible receipts.
4. **Usability:** one accepted private Paseo task authority (no duplicate task DB); card drag starts one correct agent/worktree; usable owner phone oversight; miniwin remains the execution host even when operated from a Mac; safe project switching, review/approval links, local pause/resume, manual resource wake and morning review with actual revert capability. Remote Mac coding/editor/browser flows are optional later tests.
5. **Value:** independently accepted useful tasks per week, review burden, local-only work ratio, measured context/OOM rates, recovery success and operational maintenance time.

**Release in stages:** (a) one reliable supervised local worker; (b) durable project aggregation and protected multi-user WebUI; (c) tested idle scheduling/self-healing and two-node failover; (d) bounded unattended deploy/rollback; (e) optional third-node tray and video. Family access should not be enabled until the relevant security acceptance passes.

## Historical acceptance snapshot and current constraints

Historical reports establish working bounded OpenCode tools/feedback, local authenticated inference, gateway/MCP acceptance, and the **Phase 3A contained image API** with generation admission closed. The owner reports a functioning separate Open WebUI image workflow. The Mac 30B model produced a Metal out-of-memory error during an OpenCode run. The local worker queue still has documented claim/liveness/retry/result-persistence defects and is **not accepted for unattended/concurrent use**. A newer acceptance document records a partial architecture ledger of **36 PASS / 7 BLOCKED** at its dated scope audit; that is not a fresh runtime probe or a declaration of overall production GO. Never overwrite older evidence or assume a planned feature works simply because it appears here.

Refer to [Architecture](ARCHITECTURE.md), [Operations](OPERATIONS.md), [Status](docs/status.md), [Architecture acceptance](docs/architecture-acceptance.md), and root [Agent rules](agents.md) for current operational truth and system policies. Preserve existing services, accounts, model aliases, guards, security containment and rollback records during migration. The miniwin guard's hidden-window startup change is recorded in current operating docs and was tested in a running session, not across reboot.

## Next practical milestone

First: preserve checkpoints and record the **Paseo-first conditional pilot ADR**, explicitly superseding the earlier GitHub Projects + Paseo handoff. Inventory the real miniwin service/CLI state without changing it. Pin a Paseo Windows build, install **only after scoped owner approval**, keep its owner-only backend localhost-only, and create three synthetic fixture cards. Prove move-to-`Running` auto-start, isolated worktrees and the actual installed **Codex, Claude Code, Kimi, OpenCode and Antigravity** adapter paths. Use the approved gateway routes for bounded manual CLI tests; unattended execution still requires its separate acceptance gates. **Before claiming reliable overnight autonomy**, prove native Windows lifecycle/supervision, an actual worktree cron run, restarts, missed/duplicate run behavior, single ownership, safe retry, no-cloud enforcement and morning evidence; proposed 00:20 and five-hour schedules remain disabled until accepted. Next: review controlled phone/Tailscale access (no implicit firewall/ACL changes), add cross-repo review/PR linkage, and optionally test Mac execution later. Legacy Markdown task queues have been retired. In parallel, implement **enforceable principal/node/task authorization** before family or unattended privileged operations. Retain existing model/media routes and rollback safeguards.
