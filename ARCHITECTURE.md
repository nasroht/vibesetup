> **2026-11-27 local-only + Google AI Pro standardization:** `miniwin` serves a 100% local LiteLLM gateway (`vibe-local` / `vibe-fast` Qwen3-14B, `vibe-research` Tavily + Gemma 4 26B-A4B, `vibe-embed` Nomic Embed v1.5). OpenRouter and ChatGPT Plus OAuth are retired; cloud coding and complex reasoning run natively via Google AI Pro inside Antigravity. Mac hosts are clients. Historical [2026-11-04 deployment evidence](docs/migrations/2026-11-04-miniwin-routing-deployment.md) and earlier two-host serving descriptions below are historical.

# VibeSetup architecture

Current reconciliation: 2026-10-30. The four-stage architecture-confidence mission is **PARTIAL**. Some scheduled capabilities are blocked by SSH configuration visibility and PowerShell script policy; these are not blanket blockers for all work. Both production model assignments are preserved. Historical benchmark conclusions and evaluation logs remain preserved in the archive.

## Coding paths — historical acceptance plus current deployment deltas

```mermaid
flowchart LR
  O[Installed OpenCode] --> G[Authenticated Mac LiteLLM :4000]
  G -->|vibe-fast| W[miniwin LM Studio :1234]
  G -->|vibe-deep| D[Mac dispatcher :1235]
  D --> M[Mac LM Studio :1234]
  G -.->|Tier 1 failover| F[cloud-gemini-flash : Gemini 3.8 Flash]
  G -.->|Tier 2 failover| A[cloud-gemini-argon : Gemini 4 Argon]
```

Both normal client configurations retain the aliases and defaults. LiteLLM routes local models first (`vibe-fast` on miniwin, `vibe-deep` on mac-llm) with mutual local failover before escalating to Gemini 3.8 Flash, then Gemini 4 Argon. Timeouts are harmonized monotonically across callers (600s), gateway (360s/180s/90s), dispatcher sock-read (260s), cold swap (180s), and busy lease timeout (15s) to eliminate cascading retry DDoS. Output is capped at 4096. Mac shared-client caching and disk limits were repaired.

| Host/component | Runtime verified at handoff | Limits |
|---|---|---|
| miniwin RTX5080 | Qwen3-14B Q4_K_M, identifier `qwen3-14b` | context24576, parallel1 |
| M2 Pro Mac,32GB unified memory | Qwen3-Coder-30B-A3B MLX4bit plus Nomic embedding model | LLM context24576, parallel1 |
| LiteLLM/Mac dispatcher | Original user jobs running; original bindings retained | gateway Tailscale IPv4; dispatcher/backend loopback |
| Candidate, currently unloaded | Cached Qwen3.5-9B Q6_K passed6/7 full agent cases and7/7 independent patch checks | 64k loaded with~5.5GiB free VRAM;50k recall failed;32k validation NOT RUN |

Windows CIM reports~61.55GiB visible system memory; node profile (`config/profiles/miniwin.yaml`, formerly inventory) still says32GiB. Do not use that profile value as verified hardware evidence.

## Confidence boundaries

[Acceptance](docs/architecture-acceptance.md) distinguishes live tests, deterministic mocks and untested behavior. Native tools, history, file editing/testing, streaming, owned-session cancellation and local errors worked through both coding paths. Dispatcher leases now cover complete streams; readiness and bounded recovery fail closed. Live same-model queueing and mocked cross-model exclusion passed. Actual Mac model-reload/fault recovery under the repaired dispatcher remains untested.

Auxiliary title generation can use fast during a deep session; it is separate from coding inference. Scored fixtures supplied explicit titles. Direct context probes intentionally bypassed OpenCode/LiteLLM/dispatcher. The temporary `vibe-eval-local` route and client catalog entries were removed; production aliases were never reassigned.

The repaired explicit MCP history/tool contract is now deployed to Windows C:/Scripts/litellm-mcp.py and Mac ~/.local/bin/litellm-mcp.py. Eleven mocked protocol tests and actual deployed stdio tool-list checks passed. This does not establish installed-client multi-turn/compaction acceptance; that remains pending. Research/BigBang, external research tools, image/video generation, Open WebUI actions and synchronization remain outside this acceptance scope. Research profile (`config/profiles/mac-llm.yaml`)/runtime context alignment still needs review; the renderer now limits generated research metadata to24k, while historical configuration may advertise32k.

## Security and reproducibility

Tailscale/firewall/SSH/identities/credentials were unchanged. Previous image API LAN/SYSTEM findings remain unresolved; no new perimeter verification is claimed. No package/model downloads, paid inference, commits, hooks or synchronization ran. Legacy `C:/Scripts/vram-guard.ps1` can conditionally execute `run-admin.ps1`; it was read only and must not be invoked casually.

Repository generation now retains local-only routing and installs the required policy callback. These renderer/template changes were tested offline, not deployed by running setup. Runtime repairs used scoped private backups preserving authentication. Historical evaluation checkpoints/results and every AGENTS file retain their protected hashes. Exact recovery evidence and private-backup locations are in the current mission journals; [operations](OPERATIONS.md) explains the boundaries.


## Current deployed deltas — 2026-10-30

Mac dispatcher source hash `ea20f51a88b5432bd5a855fe9ecc09eaf49939f20683882d1d1b0cde13ce2b3c`: all chat/completions/responses inference aliases acquire the lease, with cancellation cleanup coverage. Only its verified user LaunchAgent was restarted. A real local request returned OK from30B and left30B+Nomic resident24576/parallel1. MCP code is deployed on both hosts, preserving all service/global assignments; no MCP service restart is needed for new stdio processes. Windows cheatsheet text corrections are deployed; Mac UI private-diff patch remains pending.

Gateway configuration currently routes vibe-fast to openai/qwen3-14b on miniwin:1234 and vibe-deep to openai/qwen3-coder-30b-a3b-instruct-mlx via127.0.0.1:1235, output4096, empty configured fallback lists. Bounded authenticated requests to actual Tailscale listener100.105.134.125:4000 returned OK./OK and finish stop. Bodies report aliases, so these canaries alone do not independently prove backend attribution. On Mac, mac-llm resolves127.0.0.1; the installed Mac OpenCode configuration correctly uses100.105.134.125:4000/v1. The failed loopback diagnostic is preserved; no client/global DNS change was made.

```mermaid
flowchart LR
  S[Windows five-hour task] --> C[Codex CLI workspace-write / ChatGPT subscription]
  C --> R[Shared repository backlog and owned journals]
  O[Windows or Mac OpenCode] --> G[Mac LiteLLM Tailscale :4000]
  G -->|vibe-fast| W[miniwin LM Studio14B]
  G -->|vibe-deep| D[Mac dispatcher :1235]
  D --> M[Mac LM Studio30B]
  R -. allowed deployment after acceptance .-> D
```

Codex scheduler inference itself uses ChatGPT subscription, not a LiteLLM model alias. Local MCP/OpenCode delegation must be tested separately; no measured cloud-credit savings are claimed. Complete end-to-end workflow acceptance and practical image/coding coexistence remain pending.
