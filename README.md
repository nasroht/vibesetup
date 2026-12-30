# VibeSetup

**A private, local-first AI workshop for a family: chat, coding agents, images and video on one gaming PC, shared safely over Tailscale.**

VibeSetup is the configuration, scripts and small tools behind a home AI setup that is in daily use:

- A Windows box (`miniwin`, RTX 5080 16 GB) serves local LLMs through a single authenticated **LiteLLM** gateway.
- **Open WebUI** gives family members chat, image and video generation in the browser.
- **FLUX.2 Klein** images and **Wan 2.1** video (via ComfyUI) run on the same GPU. They only take it when the owner is not gaming or working, and the LLM is restored afterwards by a guard.
- **Coding agents** (OpenCode, Paseo, Codex, Antigravity) and CLI tools use the same gateway. Cloud-grade reasoning comes from the Google AI Pro subscription inside Antigravity, not from metered APIs.
- Macs and other machines are plain **clients** of `miniwin`.

It is private infrastructure, not a product. This README is written so that a future me, or anyone with similar hardware, can rebuild the same setup. Paths, IPs, model names and ports below are the real ones from this install. Substitute your own.

> **Trust order:** what is running > repository config > documentation. Many dated reports under `docs/` and `CODEX_REPORT.md` are historical. Where they disagree with this file, check the live system. A few known drifts are listed in [Known drift](#known-drift-and-gaps).

---

## Contents

1. [Architecture](#architecture)
2. [Hardware and prerequisites](#hardware-and-prerequisites)
3. [Build it: the GPU node (Windows)](#build-it-the-gpu-node-windows)
4. [Open WebUI, images, video and the family hub](#open-webui-images-video-and-the-family-hub)
5. [Sharing the GPU: guard and admission](#sharing-the-gpu-guard-and-admission)
6. [Clients: Mac, Linux and coding agents](#clients-mac-linux-and-coding-agents)
7. [Secrets](#secrets)
8. [Security model](#security-model)
9. [Daily operations](#daily-operations)
10. [Troubleshooting](#troubleshooting)
11. [Repository map](#repository-map)
12. [Developing and quality gates](#developing-and-quality-gates)
13. [Known drift and gaps](#known-drift-and-gaps)
14. [Design principles](#design-principles)

---

## Architecture

```text
 Family devices / Mac / laptops
        │  (Tailscale only)
        ▼
 ┌──────────────────────────── miniwin (Windows, RTX 5080 16 GB) ──────────────────────────┐
 │                                                                                         │
 │  Open WebUI :8080 ─┐                                                                    │
 │  OpenCode / Paseo ─┼─▶ LiteLLM gateway  100.x.y.z:4000 ─▶ LM Studio  127.0.0.1:1234     │
 │  CLI tools (Go)  ──┘    master key, Tailscale bind           gpt-oss-20b, Gemma 4 26B,  │
 │                                                              Nomic embed                │
 │  Open WebUI ──▶ image API :8801 (FLUX.2 Klein)   ┐                                      │
 │  Open WebUI ──▶ ComfyUI :8188 (Wan 2.1 video)    ┼─ share the same 16 GB GPU            │
 │  Family hub :8850 (Go, token auth, prompt archive)┘                                     │
 │                                                                                         │
 │  GPU guard (scheduled task): detects games / image jobs, restores the LLM afterwards    │
 └─────────────────────────────────────────────────────────────────────────────────────────┘

 Antigravity (Google AI Pro) ── native, never routed through LiteLLM
 Tavily web search ──▶ vibe-research CLI ──▶ local Gemma 4 synthesis
```

### Model routes (the gateway contract)

| Alias | Backend (LM Studio on `miniwin`) | Context | Used for |
|---|---|---|---|
| `vibe-local`, `vibe-fast` | `openai/gpt-oss-20b` (MXFP4, `reasoning_effort: low`) | 24,576 | Routine coding and text, OpenCode, Paseo, CLIs |
| `vibe-research` | `unsloth/gemma-4-26b-a4b-it` (IQ4_NL) | 16,384 | Tavily retrieval, then cited synthesis; family chat |
| `vibe-embed` | `text-embedding-nomic-embed-text-v1.5` | 8,192 | Local embeddings and RAG |
| `gpt-4o`, `gpt-4o-mini` | aliases of `vibe-local`, `vibe-fast` | | Compatibility for tools that hardcode OpenAI names |

There are no cloud fallbacks. Fallback lists are intentionally empty. OpenRouter and ChatGPT OAuth routes are retired. Config lives in [config/gateway/litellm-config-miniwin.yaml](config/gateway/litellm-config-miniwin.yaml). Policy and rationale are in [docs/architecture/UNIFIED_MODEL_ROUTING.md](docs/architecture/UNIFIED_MODEL_ROUTING.md).

### Media

| Capability | Engine | Where |
|---|---|---|
| Images | FLUX.2 Klein 4B (fp8) behind an OpenAI-style image API on `:8801`; ComfyUI for graph workflows | `D:\AI-Models`, `D:\ComfyUI` |
| Video | Wan 2.1 I2V 14B 480p through ComfyUI with `ComfyUI-WanVideoWrapper` | `D:\ComfyUI` |
| Upscaling and background removal | Real-ESRGAN x4 and rembg inside the FLUX runner | `C:\Scripts\flux_runner.py` |

---

## Hardware and prerequisites

**GPU node (what this was built on)**

| Item | Value |
|---|---|
| GPU | NVIDIA RTX 5080, 16 GB VRAM |
| RAM | About 64 GB (the profile file says 32 GB, which is stale) |
| OS | Windows 11 |
| Disks | `C:` for scripts and apps; `D:` for models, ComfyUI, Open WebUI data and the family archive |
| Network | Tailscale on every device |

A 16 GB card runs **one large model at a time**. That one fact drives the whole design: the guard, the admission checks and the idle-GPU rule for media.

**Software on the GPU node**

- Windows tools: [Scoop](https://scoop.sh), PowerShell 7, [uv](https://docs.astral.sh/uv/), Go, Git, gitleaks. The list is in [adapters/os-windows/scoop-manifest.json](adapters/os-windows/scoop-manifest.json).
- [LM Studio](https://lmstudio.ai) with the `lms` CLI.
- [Tailscale](https://tailscale.com).
- Python 3.11 (managed by uv) for Open WebUI, ComfyUI and the image runner.
- Accounts: a [Tavily](https://tavily.com) API key for research; Hugging Face access for FLUX and Wan weights; Google AI Pro for Antigravity.

---

## Build it: the GPU node (Windows)

The repository is the **source**. Live scripts are deployed to `C:\Scripts` by the bootstrap and `scripts/update_*` helpers. Keep the repo and the deployed copy in sync, and prefer editing the repo.

### 0. One-shot bootstrap (optional)

```powershell
git clone git@github.com:nasroht/vibesetup.git
cd vibesetup
.\bootstrap.ps1 -Node miniwin -DryRun   # render configs, change nothing
.\bootstrap.ps1 -Node miniwin           # installs packages, tasks, Open WebUI, ComfyUI
.\bootstrap.ps1 -Node miniwin -SkipVideo
```

The bootstrap self-elevates. It reads [config/profiles/miniwin.yaml](config/profiles/miniwin.yaml), renders configs with `scripts/render_configs.py`, applies WinGet DSC and Scoop packages, and registers scheduled tasks. Read `adapters/os-windows/bootstrap.ps1` before running it on a machine you care about. The manual steps below are what it automates, and they are the reliable fallback.

### 1. Tailscale and network posture

1. Install Tailscale and sign in. Note the node's address with `tailscale ip -4`. This install uses `100.96.121.73`.
2. Bind every service to **loopback or the Tailscale IPv4**, never `0.0.0.0` unless you accept LAN exposure. LM Studio is loopback-only. LiteLLM and the family hub bind to the Tailscale IP.
3. Restrict who can reach the node with your tailnet ACLs. Binding alone is not access control.

### 2. LM Studio (inference engine)

1. Install LM Studio, then bootstrap `lms` (`~\.lmstudio\bin\lms.exe`).
2. Download the models: `openai/gpt-oss-20b`, `unsloth/gemma-4-26b-a4b-it` and `nomic-embed-text-v1.5`.
3. In LM Studio, set **KV-cache quantization to Q4/Q8** and context to **24,576** for gpt-oss and **16,384** for Gemma. This is what makes them fit in 16 GB.
4. Start the server on loopback only. The scheduled task `VibeSetup-LMStudio-Server` runs:

   ```powershell
   lms server start --bind 127.0.0.1 --port 1234
   ```

   Template: `adapters/os-windows/` and `C:\Scripts\start-lmstudio-server.ps1`.

### 3. LiteLLM gateway

1. Create a venv with uv and install `litellm[proxy]`.
2. Generate a long random master key and store it (see [Secrets](#secrets)). `LITELLM_MASTER_KEY` is **required**. The config sets `dangerously_permit_weak_or_unset_master_key: false`.
3. Copy [config/gateway/litellm-config-miniwin.yaml](config/gateway/litellm-config-miniwin.yaml) to `C:\Scripts\litellm-config-miniwin.yaml`.
4. Run `C:\Scripts\start-ai-gateway.ps1`. It reads the key from Credential Manager or an owner-only file, and binds to the Tailscale address on `:4000`. Register it as the scheduled task `VibeSetup-LiteLLM-Gateway`. The registration scripts are `register-ai-gateway-task.ps1` and `scripts/update_vibe_server_task.ps1`.
5. Verify (`/health/liveliness` is public; everything else needs the key):

   ```powershell
   curl http://100.96.121.73:4000/health/liveliness
   curl http://100.96.121.73:4000/v1/models -H "Authorization: Bearer $(Get-Content ~\.config\vibesetup\litellm.key)"
   ```

### 4. Research CLI (Go)

```powershell
go build -o C:\Scripts\vibe-research.exe .\cmd\vibe-research
vibe-research "your question"
```

The CLI calls Tavily MCP for sources and `vibe-research` (Gemma 4) to synthesize an answer. It needs `TAVILY_API_KEY` in `~\.config\vibesetup\secrets.env`. Other Go tools: `vibe-gateway-key` (key retrieval), `vibe-route-evidence` (route proofs), and desktop helpers (`vibe-komorebi-anim`, battery pills).

---

## Open WebUI, images, video and the family hub

### Open WebUI

Open WebUI runs **natively** in a uv venv rather than in Docker. The Docker compose in `adapters/apps/open-webui/` is a generic reference for non-Windows nodes.

```powershell
uv venv D:\AI-Models\open-webui-env --python 3.11
uv pip install --python D:\AI-Models\open-webui-env\Scripts\python.exe open-webui
```

`C:\Scripts\run-open-webui.ps1` is a watchdog loop with a global mutex. The important environment variables are:

| Variable | Value / purpose |
|---|---|
| `OPENAI_API_BASE_URL` | `http://<tailscale-ip>:4000/v1` (the gateway) |
| `OPENAI_API_KEY` | Read from `~\.config\vibesetup\litellm.key` |
| `DATA_DIR` | `D:\AI-Models\open-webui-data` (SQLite DB, uploads, vector DB, secret key) |
| `ENABLE_OLLAMA_API` | `False` |
| `ENABLE_RAG_WEB_SEARCH`, `RAG_WEB_SEARCH_ENGINE` | `True`, `tavily` (key from `secrets.env`) |
| `ENABLE_IMAGE_GENERATION`, `IMAGE_GENERATION_ENGINE`, `IMAGE_GENERATION_API_BASE_URL` | `True`, `openai`, `http://localhost:8801/v1` |
| `WEBUI_AUTH` | **Set this to `True` for any multi-user use.** The current runner sets `False`. See [Known drift](#known-drift-and-gaps). |

Start and stop with `start-open-webui.ps1` (`-Stop`, `-AutoStart` adds a Startup shortcut). Log: `C:\Scripts\open-webui.log`. Scripts for the Open WebUI prompts and actions are `scripts/configure_openwebui_prompt.py` and `scripts/register_openwebui_actions.py`.

**Per-person setups.** Each family member gets their own account or instance, with separate chats and workspaces, that points at the same gateway and the same media backends. Image and video requests are queued and only run when the GPU is free (next section). Give children Open WebUI accounts, never the gateway master key.

### Images (FLUX.2 Klein)

1. Create the Python 3.11 venv at `D:\AI-Models\vibe-image-env` with CUDA PyTorch (cu124 or newer for Blackwell) plus `diffusers accelerate transformers einops sentencepiece huggingface_hub`.
2. Download `FLUX.2-klein-4B` to `D:\AI-Models\FLUX.2-klein-4B`.
3. The runner is `flux_runner.py`. Its image API on `:8801` is the Open WebUI backend. Local CLI wrappers are `vibe-img` and `vibe-image` (`templates/apps/vibe-img.ps1`, `vibe-image.ps1`).
4. Every entrypoint calls `image_admission.py`, which checks whether the GPU may be used (see below).

### Video (Wan 2.1 through ComfyUI)

```powershell
.\scripts\setup_video.ps1      # clones ComfyUI and custom nodes, creates the CUDA venv, links model paths
C:\Scripts\start-comfyui.ps1   # -Status | -Stop | -Foreground
```

- ComfyUI lives in `D:\ComfyUI` and listens on `:8188` (`run-comfyui.ps1`). It is also admission-gated.
- Custom nodes: ComfyUI-Manager, ComfyUI-WanVideoWrapper, ComfyUI-VideoHelperSuite, ComfyUI-Custom-Scripts and ComfyUI-StoryboardEditor.
- Shared weights are linked with `extra_model_paths.yaml` (`D:/AI-Models/checkpoints`, `upscalers`). Wan weights (`Wan2_1-I2V-14B-480P`, fp8) go in the ComfyUI `diffusion_models`, `text_encoders`, `vae` and `clip_vision` folders.
- A 14B video model needs about 15 GB, so the LLM has to be unloaded first.

### Family hub (`vibe-family-hub`, port 8850)

A small Go service on the Tailscale IP. It authenticates with a bearer token (`family-hub.token`), talks to the gateway (default chat model `vibe-research`), and archives prompts to `D:\Family-Archive\<date>\` (`prompts.jsonl`, `chat-prompts.jsonl`). It runs as the scheduled task `VibeSetup-Family-Hub` through `start-family-hub.ps1`. That script refuses to start until the Tailscale IP exists, so it never falls back to a wildcard bind. **Its source is not in this repository yet.** See [Known drift](#known-drift-and-gaps).

---

## Sharing the GPU: guard and admission

Everyone's priorities, highest first: the owner (gaming, interactive work) > family creative jobs > background agents.

- **GPU guard** (`adapters/os-windows/gpu-guard.ps1`, `guard-lifecycle.ps1`, `guard.miniwin.json`). A scheduled task, `VibeSetup-RecoveryOnly-Guard`, runs at login and every five minutes. It runs as the normal user, with Limited privileges and one instance at a time. It watches configured processes and paths (games, `flux`, `comfyui`). When they exit, and the GPU has at least `required_free_vram_mb` free, it reloads the production LLM through the loopback LM Studio API. **It is recovery-only.** It does not start the server, rebind ports, or evict arbitrary models.
- **Image admission** (`image_admission.py`, `scripts/Invoke-Phase3AContainment.ps1`). Image and ComfyUI entrypoints fail closed unless the lifecycle and guard ownership checks pass. Image generation is meant to run through this gate, not around it.
- **Rule:** if the GPU is busy, a job waits with backoff. It does not fail, and it does not evict a production model for a queued task.

The guard log is `C:\Scripts\gpu-guard.log`. The list of game executables is in `guard.miniwin.json`. Edit it for your own games.

---

## Clients: Mac, Linux and coding agents

**Rule: clients never serve models.** A client needs the gateway URL and a key.

| Client | Setup |
|---|---|
| **macOS (`mac-llm`)** | `adapters/os-macos/bootstrap.sh` (Homebrew via `Brewfile`, `defaults.sh`). Native menu bar only. The profile has `primary_gateway: false`. |
| **Linux node** | `adapters/os-linux/` (packages, systemd GPU guard, Hyprland, gamemode hooks). Profile `config/profiles/cachy-node.yaml`. |
| **OpenCode** | `adapters/apps/opencode/opencode.json` and `templates/configs/opencode.json`; base URL `http://<miniwin>:4000/v1`, model `vibe-fast`. |
| **Paseo** (agent sessions and Git worktrees) | `adapters/apps/paseo/` and `C:\Scripts\start-paseo-daemon.ps1`. Bind to Tailscale with a password. Worktrees live outside the repo. |
| **Codex, Claude Code, Kimi** | Templates in `templates/configs/codex/`. Run them through Paseo or directly. |
| **Antigravity** | Google AI Pro, native. Used for coding, review and deep reasoning. **Not** proxied through LiteLLM. |
| **Aichat, Mods, Continue** | `templates/configs/aichat-config.yaml`, `mods.yml`, `continue-config.yaml`; default model `vibe-fast`. |

Task routing, in short: routine text goes to `vibe-local`, research to `vibe-research`, embeddings to `vibe-embed`, and interactive coding and deep reasoning go to Antigravity.

---

## Secrets

Nothing secret belongs in Git. `.gitignore` excludes `.env*`, `*.key` and `*.pem`. CI runs gitleaks.

| Secret | Location on `miniwin` |
|---|---|
| LiteLLM master key | Windows Credential Manager (primary) or `~\.config\vibesetup\litellm.key` (owner-only ACL) |
| Tavily key | `~\.config\vibesetup\secrets.env` (`export TAVILY_API_KEY=...`) |
| Family hub token | `~\.config\vibesetup\family-hub.token` |
| Open WebUI session key | `D:\AI-Models\open-webui-data\webui_secret_key.txt` (generated on first run) |

Helpers: `templates/apps/manage-secrets.ps1` and `cmd/vibe-gateway-key`. On macOS use the Keychain. Rotate by replacing the secret, restarting the owning task, and revoking the old key everywhere.

---

## Security model

- **Tailscale is the perimeter.** No port forwards, no public exposure. LM Studio is loopback-only. LiteLLM and the family hub bind to the Tailscale IP.
- **The gateway requires a master key.** Only `/health*` is public.
- **Hosts are equal in software and unequal in privilege.** A hostname or Tailscale IP does not authorize administration. Only the owner's identity may change other nodes.
- **Family isolation.** Children get Open WebUI (and hub) accounts only: no gateway master key, no shell, no access to private repos. Shared generated images are intentional. Chats, code and credentials are not shared.
- **Agents are scoped.** They work in worktrees on small, testable commits, with human review before merging. Local models do not certify their own production acceptance.
- **Known open risk:** earlier audits found the image API reachable on the LAN. Confirm bind addresses with `Get-NetTCPConnection -State Listen` and fix any `0.0.0.0` listeners you did not intend.

---

## Daily operations

```powershell
# What is running?
Get-ScheduledTask | Where TaskName -like 'VibeSetup*' | Select TaskName,State
Get-NetTCPConnection -State Listen | Where LocalPort -in 1234,4000,8080,8188,8801,8850
nvidia-smi --query-gpu=memory.used,memory.total --format=csv
lms ps                                    # which model is loaded

# Gateway smoke test
curl http://100.96.121.73:4000/health/liveliness
vibe-research "ping"                      # end-to-end: Tavily + Gemma

# Restart pieces
C:\Scripts\start-open-webui.ps1 -Stop; C:\Scripts\start-open-webui.ps1
C:\Scripts\start-comfyui.ps1 -Stop;    C:\Scripts\start-comfyui.ps1
Start-ScheduledTask VibeSetup-LiteLLM-Gateway
```

- **Logs** are in `C:\Scripts\`: `gpu-guard.log`, `open-webui.log`, `comfyui.log`, `family-hub.log`.
- **Backups:** `D:\AI-Models\open-webui-data` (the DB) and `D:\Family-Archive`. Back up `C:\Scripts` before every deploy. `C:\Scripts\backups` is used by the helper scripts.
- **Deploying a change:** edit in the repo, run the quality gates, copy to `C:\Scripts`, restart the single owning task, and verify. Keep a rollback copy.
- **Cheatsheet:** [CHEAT.md](CHEAT.md). **Runbook:** [OPERATIONS.md](OPERATIONS.md). **Status log:** [docs/status.md](docs/status.md).

---

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| LiteLLM returns errors or timeouts | LM Studio not up or the wrong model loaded. Run `lms ps`, and check `http://127.0.0.1:1234/v1/models`. |
| `/health/liveliness` fails from `127.0.0.1` | Expected. The gateway binds only to the Tailscale IP, so use that address. |
| Gateway will not start | Missing `LITELLM_MASTER_KEY`. See [Secrets](#secrets). |
| Chat slow or OOM after a game or image job | The LLM was evicted. Wait for the guard (5-minute cycle), or reload with `lms load`. Check `gpu-guard.log`. |
| Image or video job will not start | Admission gate closed or the GPU is busy. Check the guard and `image_admission.py` output. Do not bypass it. |
| Open WebUI cannot reach models | Wrong `OPENAI_API_BASE_URL` or key file, or Tailscale is down on that device. |
| Open WebUI or ComfyUI not listening | They are on-demand. Start them with `start-open-webui.ps1` or `start-comfyui.ps1`. |
| Family hub refuses to start | The Tailscale IP is not ready. This is intentional and it never binds wildcard. |
| `&&` fails in PowerShell | Windows PowerShell 5.1 does not support it. Use `;` or install PowerShell 7. |

---

## Repository map

```text
bootstrap.ps1 / bootstrap.sh     Entry points; delegate to adapters/os-*/
adapters/
  os-windows/                    Bootstrap, DSC, Scoop manifest, GPU guard, desktop (Komorebi, whkd) helpers
  os-macos/                      Brewfile, defaults, launchd plists, vibe-* shims
  os-linux/                      Packages, systemd GPU guard, Hyprland, gamemode
  apps/                          Per-app installers: open-webui, comfyui, litellm, opencode, paseo, ssh, vscode, ghostty
config/
  profiles/                      Node manifests (miniwin, mac-llm, cachy-node)
  gateway/                       LiteLLM configs
templates/                       Rendered/deployed assets: apps/, configs/, guards/, services/
cmd/, internal/                  Go tools: vibe-research, gateway-key, route-evidence, battery and desktop helpers
src/vibesetup/                   Remaining Python (inference, node agent, paseo helpers); migrating to Go
scripts/                         Operational scripts: render_configs.py, setup_video.ps1, containment, Open WebUI config
firmware/                        Keychron K2 HE battery firmware patches (desktop extra)
docs/                            ADRs, architecture, agent guides, migrations, inventory, status
tests/                           Unit, integration and security tests
archive/                         Historical evaluations and debris
```

**Desktop extras.** `miniwin` also runs a tiling desktop (Komorebi, whkd, YASB) with Go battery and animation helpers. macOS uses AeroSpace and the stock menu bar only. These are comfort features and are not needed for the AI stack.

---

## Developing and quality gates

Go is the language for new tooling. Python is being ported over time.

Before merging or publishing:

```powershell
python -m unittest discover -s tests -p "test_*.py"
python scripts/render_configs.py --check-drift      # repo templates vs rendered configs
gitleaks protect --staged                           # secret scan
go test ./...                                       # Go packages
```

CI (`.github/workflows/lint.yaml`) runs gitleaks and syntax checks on pushes and PRs to `main`.

Working rules for agents and humans:

- Work on branches or worktrees. Keep commits small and attributable.
- Inspect existing changes before editing. Never reset, clean or revert blindly.
- Preserve rollback paths. Report what you ran and what passed, failed or was skipped.
- When a local model is stuck after two failed repair cycles, escalate to Antigravity or to a human with a sanitized handoff ([docs/agent-guides/MODEL_ESCALATION.md](docs/agent-guides/MODEL_ESCALATION.md)).
- Agent rules are in [agents.md](agents.md) and [docs/agent-guides/](docs/agent-guides/).

---

## Known drift and gaps

Honest list of things the next maintainer should know. Fix them as you touch the area.

1. **Primary model naming is inconsistent.** The deployed gateway uses `gpt-oss-20b` for `vibe-local` and `vibe-fast`, but older docs (`ARCHITECTURE.md`, `UNIFIED_MODEL_ROUTING.md`, parts of `AGENTS.md`, the global policy) and `guard.miniwin.json` still say Qwen3-14B. The guard's `model_key` therefore restores a model the gateway no longer targets. Reconcile them. The gateway config is the truth for routing.
2. **Uncommitted routing changes.** The gateway configs, `miniwin.yaml`, the guard JSON and related tests have local edits at the time of writing. Review them and commit.
3. **Family hub source is missing.** `vibe-family-hub.exe` is deployed in `C:\Scripts` but has no `cmd/` source in this repo. Add it so the setup can be rebuilt.
4. **Open WebUI auth.** The deployed runner sets `WEBUI_AUTH=False`. That is fine only behind Tailscale for a single trusted user. Enable auth and accounts for per-person separation.
5. **Per-person Open WebUI isolation** is described here as the intended and in-use pattern. It is not fully encoded in repo config. Capture the actual instance and account layout.
6. **Docs sprawl.** Dated migration and checkpoint files are evidence, not instructions. `docs/status.md` and `CODEX_REPORT.md` carry long histories. Consider archiving.
7. **Guard scope.** The guard is recovery-only by design. Automatic eviction and failover are disabled until ownership and lifecycle are proven.
8. **Profile hardware values** (RAM) are stale.
9. **Docker compose files** in `adapters/apps/` are generic references. The live Windows install does not use them.

---

## Design principles

1. **One codebase, configurable nodes.** Same repo on Windows, macOS and Linux. Each node enables what fits its hardware.
2. **People first.** Gaming and interactive use outrank background work. A busy resource means *wait*, not *fail*.
3. **Local first, one approved cloud.** Local models through one gateway, plus Google AI Pro natively in Antigravity. Nothing else is called silently.
4. **Private by default.** Tailscale only, secrets out of Git, families separated.
5. **Accountable autonomy.** Small commits, tests, rollback, readable summaries.
6. **Evidence over claims.** Verify the live system before asserting what is deployed.

*Built to be rebuilt. If this README and the running system disagree, fix the one that is wrong.*
