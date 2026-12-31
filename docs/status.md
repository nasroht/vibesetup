# VibeSetup status

Short, current, verified. For rebuild instructions see [README.md](../README.md). For family wiring see [architecture/FAMILY_LAYOUT.md](architecture/FAMILY_LAYOUT.md).

Long dated histories are **archived, not authoritative**:

- [docs/archive/history/status-2026-10-to-12.md](archive/history/status-2026-10-to-12.md): the old running status log.
- [docs/archive/history/CODEX_REPORT-2026-10-to-12.md](archive/history/CODEX_REPORT-2026-10-to-12.md): the old Codex mission report.
- [docs/migrations/](migrations/README.md): dated change and deployment evidence.

Update this file after each substantial phase, with a date. Keep it under about 100 lines. Move anything older to the archive.

## Verified on miniwin, 2026-12-31

| Item | State |
|---|---|
| LM Studio | Loopback `127.0.0.1:1234`, task `VibeSetup-LMStudio-Server`. Models present: gpt-oss-20b, Gemma 4 26B-A4B (unsloth IQ4_NL and google), Nomic embed, plus extras |
| LiteLLM gateway | Task `VibeSetup-LiteLLM-Gateway` running on `100.96.121.73:4000`. `vibe-local`/`vibe-fast` → `gpt-oss-20b`, `vibe-research` → `unsloth/gemma-4-26b-a4b-it`, `vibe-embed` → Nomic |
| Family hub | Task `VibeSetup-Family-Hub`, listening on `100.96.121.73:8850` |
| GPU guard | Task `VibeSetup-RecoveryOnly-Guard` (see scope below) |
| Open WebUI, ComfyUI | Not running at check time. They are started on demand |
| Config drift | 0 drift (`scripts/render_configs.py --check-drift`) |
| Tests | Python unittest (173) and Go tests pass |

## GPU guard scope

- Despite its task name, the guard is **recovery plus allowlisted preemption**. Source of truth: `templates/guards/` (the copies in `adapters/os-windows/` are kept identical).
- When a game, ComfyUI or FLUX process runs and `evict_on_busy` is true, it unloads only models named in `evict_models`. It never starts, stops or rebinds the LM Studio server.
- When the workload ends and VRAM is free, it reloads the production model (`gpt-oss-20b`, 24,576 context, parallel 1) and verifies identity.
- Not enabled: automatic failover to other models, eviction of models outside the allowlist, any cloud fallback. Enabling them needs proven ownership and lifecycle first.

## Open items

1. **Open WebUI auth** on `miniwin`: run `scripts/Enable-OpenWebUIAuth.ps1` (needs the owner's chosen admin email and password), then add one account per person.
2. Capture the son's PC details listed at the bottom of [FAMILY_LAYOUT.md](architecture/FAMILY_LAYOUT.md).
3. Ports 8080 and 8188 bind to all interfaces. Consider binding them to the Tailscale IP.
4. Remaining Python tooling is being ported to Go.
5. The global agent policy file (outside this repo) still describes `vibe-local`/`vibe-fast` as Qwen3-14B. Update it to `gpt-oss-20b`.
