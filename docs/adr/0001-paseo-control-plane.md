# ADR-0001: Paseo-Only Agent & Worktree Control Plane

## Status  
Accepted — Supersedes Kandev Pilot  

## Context & Why Kandev Was Retired  
Kandev was decommissioned due to redundant Kanban/board complexity and operational overhead. Its removal simplifies VibeSetup’s workflow by eliminating external dependency on Kanban systems, aligning with the shift to Paseo as a unified agent and Git worktree orchestrator.  

## Architecture: Paseo Daemon, Tailscale Direct Access & OpenCode Routing  
- **Paseo Agent**: @getpaseo/cli v0.14.0 + Paseo Desktop App serves as the sole agent for session management and Git worktree orchestration.  
- **Daemon Binding**: On miniwin, Paseo runs as an always-on user-level daemon bound strictly to Tailscale IPv4 (100.96.121.73:6767) with password authentication (~/.paseo/.daemon-password). Cloud relay is disabled; no wildcard (0.0.0.0) LAN exposure permitted.  
- **Model Routing**:  
  - Paseo invokes OpenCode with the Sovereign LiteLLM Gateway (http://100.105.134.125:4000/v1).  
  - Default coding model: `litellm/vibe-deep` (mac-llm M2 Pro Qwen3-14B MLX, 32k context).  
  - Background helpers (small_model, title, summary, compaction) use `litellm/vibe-fast` with automatic gateway failover.  

## Three-Gate Autonomous Worktree Merge & Rollback Policy  
Git worktrees (.worktrees/<branch>) are isolated per task. Auto-merge into `main` and GitHub push require passing:  
1. **Full unit test suite**  
2. **Host drift check**: `render_configs.py --check-drift`  
3. **Gitleaks secret scan**  

- Successful merges record a pre-merge rollback ref (`refs/rollback/<branch>`).  
- Failed branches after 3 retries remain intact for inspection and trigger `vibe-notify` alerts on miniwin/mac-llm.  

## Security Boundaries & Rollback Plan  
- **Security**: Paseo daemon is strictly bound to Tailscale; no external exposure. Password authentication and disabled cloud relay enforce isolation.  
- **Rollback**: Failed branches persist for inspection. Rollback refs (`refs/rollback/<branch>`) enable revert to pre-merge state if required.
