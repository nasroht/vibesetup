# ADR-0001: Kandev-First Local Orchestration Pilot on miniwin

## Status  
Proposed / Conditional Pilot on miniwin; supersedes GitHub Projects + Paseo which is placed on hold.

## Context  
VibeSetup’s one-codebase equal-node architecture operates across miniwin (RTX 5080) and mac-llm (M2 Pro), requiring deterministic task orchestration without cloud dependencies. The legacy Markdown-based `LLM_Tasks/LLM_Results` queue was retired to eliminate dual-writer conflicts and ensure atomic state transitions. A local-first Git worktree Kanban orchestrator is required to enforce single-writer rules, track task lifecycles, and align with the system’s zero-trust security model.

## Decision  
Pilot **Kandev** on miniwin, bound strictly to `127.0.0.1:38429`. Workflow board includes:  
- **Backlog** → **Ready** → **Running** → **Review** → **Done**, with a **Blocked** gate.  
- **Single-Writer Rule**: Only one task may modify the Git worktree at a time.  
- **Model routing aliases**: `fast`, `deep`, `research`, `flash`, `argon`.  
- **Local OpenCode** default; no unattended cloud calls or fallbacks.  

## Security & Isolation Boundaries  
- **Loopback bind**: All Kandev traffic restricted to `127.0.0.1`.  
- **Family WebUI isolation**: No cross-user or network access.  
- **Owner-only administration**: No shared or automated user permissions.  
- **No automatic cloud fallback**: Scheduled runs must terminate on local failure.  

## Consequences  
**Positive outcomes**:  
- Eliminates dual-writer risk via Git worktree atomicity.  
- Enforces deterministic task lifecycles with auditability.  
- Reduces cloud dependency for critical workflows.  

**Risks**:  
- Windows non-SCM service lifecycle (logoff/reboot) may disrupt long-running tasks.  
- Requires acceptance of VS-001 through VS-008 (e.g., memory safety, isolation validation).  

## Rollback Plan  
1. Stop Kandev via `taskkill /F /PID <kandev_pid>`.  
2. Remove `~/.kandev/config.yaml` (backup if needed).  
3. Uninstall via Scoop: `scoop uninstall kandev`.  
4. Verify LiteLLM, LM Studio, and GPU guards remain unaffected.
