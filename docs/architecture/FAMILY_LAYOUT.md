# Family layout: who runs what

How the family-facing part of VibeSetup is actually wired. Everything marked **(code)** was read from this repository. Everything marked **(host)** was observed on `miniwin` on 2026-12-31. Things that live on the son's PC and cannot be inspected from `miniwin` are listed under [Not verifiable from miniwin](#not-verifiable-from-miniwin).

## The two machines

| | `miniwin` (owner, GPU hub) | Son's PC (kid workstation) |
|---|---|---|
| GPU | RTX 5080, 16 GB | RTX 3080 Ti, 12 GB **(code comments)** |
| Chat models | LM Studio behind the LiteLLM gateway (`:4000`) | Local Ollama (`127.0.0.1:11434`) **(code)** |
| Open WebUI | Owner's instance, `:8080` **(host)** | His own instance, for local chat, images and video |
| Image / video | FLUX.2 Klein 4B, Wan 2.1 14B via ComfyUI | Local FLUX and Wan 1.3B runners (`vibe-kid-studio`) **(code)** |
| Family service | `vibe-family-hub` on the Tailscale IP `:8850` **(host)** | `vibe-kid-studio` on `127.0.0.1:8860` **(code)** |

His machine does everything locally first. When `miniwin` is idle, heavy work is **offloaded to the 5080**. When the owner is gaming or using the GPU, the work stays local, or waits.

## Request flow

```text
son's browser / Open WebUI
   │  images: OpenAI-style /v1/images/generations
   ▼
vibe-kid-studio  127.0.0.1:8860   (his PC)      kid-friendly UI, gallery, familysafety prompt filter
   │ 1. GET miniwin /v1/status  (bearer token)  -> is the 5080 idle?
   │ 2a. idle      -> POST /v1/images|videos/generations to the hub  (5080, FLUX.2 Klein / Wan 2.1 14B)
   │ 2b. not idle  -> render locally (free Ollama VRAM first, then FLUX or Wan 1.3B on the 3080 Ti)
   │ 3. every prompt + result is archived: POST /v1/archive on the hub (queued on disk and retried if miniwin is offline)
   ▼
vibe-family-hub  100.96.121.73:8850  (miniwin)  bearer token on every route except /v1/health
   ├─ /v1/status                 idle detector (see below)
   ├─ /v1/chat/completions       proxy to LiteLLM `vibe-research`, kid-safe system prompt enforced server-side
   ├─ /v1/images/generations     FLUX.2 Klein runner
   ├─ /v1/videos/generations     Wan 2.1 14B through ComfyUI
   └─ /v1/archive                append-only parental archive in D:\Family-Archive\<date>\
```

The family hub holds the LiteLLM key **server-side**. The son's PC only ever has the family token, never the gateway master key.

### Idle detection **(code: `internal/familyhub/idle.go`)**

`miniwin` counts as busy when any of these is true:

- A known game process is running. The list is in `defaultGamingProcessNames`, and launchers sitting idle are deliberately ignored.
- GPU utilisation is above 35%.
- The maintenance file `C:\Scripts\vibe-image.maintenance` exists. This is the owner's manual "hands off the GPU" switch.
- An image/video lease is already active (`C:\Scripts\vibe-image.active.json`).

Free VRAM is **not** a blocker, because the resident LLM may be preempted for the duration of a media run. The GPU guard then reloads it.

### Safety and archive **(code: `internal/familysafety`, `internal/familyhub/archive.go`)**

- A conservative blocklist runs on both the kid studio and the hub. A blocked prompt gets a gentle message and is **still archived** with `blocked: true` and a category.
- Image and video requests carry a default safe negative prompt. Chat gets a kid-appropriate system prompt.
- The archive is for the parent's review: `prompts.jsonl`, `chat-prompts.jsonl` and the media files, per day.

## Ports

| Port | Host | Bind | Service |
|---|---|---|---|
| 4000 | miniwin | Tailscale IP | LiteLLM gateway (master key) |
| 1234 | miniwin | loopback | LM Studio |
| 8850 | miniwin | Tailscale IP only (refuses `0.0.0.0` **(code)**) | Family hub (bearer token) |
| 8080 | miniwin | all interfaces today | Owner's Open WebUI |
| 8188 | miniwin | all interfaces today | ComfyUI (on demand) |
| 8801 | miniwin | Tailscale IP and loopback | Image API |
| 8860 | son's PC | loopback | Kid studio |
| 11434 | son's PC | loopback | Ollama |

## Accounts and secrets

| Thing | Where | Notes |
|---|---|---|
| Family token (`family-hub.token`, 32+ characters) | miniwin `~\.config\vibesetup\`; son's PC `C:\ProgramData\VibeFamily\secrets\` | Same value on both. Rotate by replacing both files and restarting the hub and the studio. |
| LiteLLM key | miniwin only (`litellm.key`) | Read by the hub and Open WebUI. Never copied to family devices. |
| Open WebUI accounts | Each Open WebUI instance has its own user database | See below. |

### Open WebUI authentication

- The runner template [`templates/services/run-open-webui.ps1`](../../templates/services/run-open-webui.ps1) now starts with **auth on, signup off and new users `pending`**, for fresh installs and whenever `auth-enabled.flag` exists in the data directory.
- The existing `miniwin` install was created in no-auth mode: one passwordless admin and 16 chats (checked 2026-12-31). Turning auth on blindly would lock that admin out. Run [`scripts/Enable-OpenWebUIAuth.ps1`](../../scripts/Enable-OpenWebUIAuth.ps1) once. It backs up `webui.db`, sets an email and password on the existing admin, and writes the flag. It was tested on a copy of the live database, **not** on the live one. After that, create one account per person under Admin Panel, then Users.
- Until the script is run, the runner logs a warning and keeps the old no-auth behaviour so nothing breaks.

## Not verifiable from miniwin

Capture these when you next sit at his PC. Then replace this section with facts.

- His Open WebUI version, data directory, whether it has auth on, and which accounts exist.
- How his Open WebUI is pointed at the studio (image endpoint) and Ollama (chat), and whether it also uses the hub's `/v1/chat/completions`.
- Where `vibe-kid-studio` is deployed and how it autostarts on his PC. There is no registration script in this repo.
- Wan 1.3B and FLUX weight locations (`D:\AI-Models\...` is the default in code).
