# VibeSetup Repository Agent Rules

VibeSetup is a private, production-quality, local-first AI development and creative platform. Follow the current user-approved task and the installed global policy. These rules are a concise map, not a runtime-status log.

## Architecture and boundaries

- **Shared model availability across clients.** Keep the same approved gateway models and role names available in every supported tool where technically possible. Expose research through the shared `vibe-research` workflow in tool-using agents; do not present direct Sonar as a coding model when it cannot accept their tool definitions. Document any client capability exception explicitly.

- **One codebase, equal configurable nodes.** `miniwin` and `mac-llm` can enable different components/models; a logical coordinator does not create a permanent privileged server class.
- Use explicit northbound (UI/boards), southbound (models/tools/hosts) and east-west (node/service) contracts. Keep Paseo and other boards/runners optional adapters; durable task state, policy and evidence must remain vendor-independent.
- Only owner-authorized administrative identities on `miniwin` or `mac-llm` may initiate privileged cross-node changes. A host name or Tailscale address by itself is not authorization. Children's WebUI/future coding sessions must not administer other nodes or access private projects.
- Preserve separate family chat/workspaces. Shared generated images are intentional; sharing images must not disclose private chats or credentials.
- Resource constraints are not failures: park eligible work with backoff and support operator-triggered reevaluation. Never evict or rebind production models merely to satisfy a queued coding task.
- **macOS Top Bar Invariant (Bulletproof Single Native Bar):** Never install, configure, re-enable, or experiment with custom top bars or overlay bars (such as SketchyBar, Polybar, simple-bar, or notch overlays) on `mac-llm`. macOS uses exclusively the single native stock menu bar with auto-hide disabled (`_HIHideMenuBar = false`, `autohide menu bar = false`). AeroSpace tiles windows with `outer.top = 8` cleanly beneath the native bar, and SwipeAeroSpace handles workspace overview. Never attempt to replace, duplicate, or hide the native macOS menu bar again.

## Work and authorization

- Start from `README.md`, `ARCHITECTURE.md`, `OPERATIONS.md`, `docs/status.md`, and the latest relevant checkpoint. Verify current state before asserting deployment facts; historical reports are not current proof.
- Inference policy is **Local Default with Convenience-First Managed Failover**: `vibe-fast` on miniwin defaults to local Qwen, then subscription-backed `gpt-sol-developer` (Sol Medium), `gemini-developer` (Gemini Flash), and `gemini-architect` (Gemini Argon). Automatic fallback through these approved routes is authorized, subject to existing provider spending controls. miniwin is the sole model gateway; Mac hosts are clients and must not recreate model serving. `vibe-research` targets Sonar; its research workflow invokes Tavily MCP before Sol High when fallback is necessary. Repository implementation does not establish live acceptance; see `docs/migrations/2026-11-04-miniwin-routing.md`. Arbitrary or unapproved third-party cloud routes remain denied. Local tasks may run unattended only after worker ownership, isolation, testing, checkpointing and rollback gates pass.
- Work on isolated branches/worktrees for development. Keep commits small and attributable; don't merge, restart services or deploy until the specific project's current policy permits it. Owner-facing morning summaries must link changes, tests and rollback.
- Keep the image, guard, LM Studio, Open WebUI, Tailscale/SSH and other live services operational unless an authorized, bounded task explicitly coordinates them. Do not assume that network binding alone proves access control.
- Never run prohibited model/context tests, bypass a denied worker launch, weaken image admission or change credentials/privileges without explicit authorization. Do not use WebUI command-execution actions for diagnostics.
- Privileged and family-facing operations require enforceable identity/permission checks, not instructions alone.

## Language Strategy: Migration to Go

- **Go is the primary implementation language.** All new tooling, agent utilities, gateways, and mesh services are written in Go.
- **Python migration in progress.** Existing Python scripts and packages under `src/` and `scripts/` will be systematically ported to Go under `cmd/` (binaries) and `internal/` (libraries). Do not author new features in Python unless explicitly tasked for temporary backward compatibility.
- **Readability & Java parity.** Code should be idiomatic Go, with clean modular boundaries, structured concurrency, and clear patterns accessible to developers transitioning from Java.

## Task execution and evidence

- **Advisory model escalation:** Follow the advisory escalation section in the installed global policy and [the handoff workflow](docs/agent-guides/MODEL_ESCALATION.md). Recommend the selected family's Architect (`gpt-sol-architect` for Sol; `gemini-architect` for Gemini Flash), then optional `gpt-astra-specialist` after Architect is stuck. Save a fresh, scoped handoff before recommending the switch; recommendations do not authorize a model call, deployment, or extra provider spending.

- Read task-specific allowed/forbidden paths, dependencies, attempt limits and safe tests. Do not let two workers claim conflicting files or reuse a stale lease without verified recovery.
- Distinguish `WAITING_RESOURCES`, recoverable transient errors, `BLOCKED` human decisions and tested completion. A local worker cannot independently certify its own production acceptance.
- Preserve existing mission records, immutable results and unrelated working-tree edits. Do not repeat completed scored cases merely to generate a new report.
- Update `CODEX_REPORT.md` once after a substantial phase when the active workflow requires it. Keep authoritative checkpoints machine-resumable; never substitute a prose report for runtime acceptance.
- Consult `docs/agent-guides/AGENT_OPERATIONS.md` only for relevant shell, model, validation, reporting or remote-access details.
