# VibeSetup Sovereign AI Mesh & Desktop Cheatsheet

Unified cross-platform keybindings, workstation shortcuts, and AI operations for **Windows (Komorebi/WHKD)**, **macOS (AeroSpace)**, and **Linux (CachyOS/Hyprland)**.

---

## 1. Unified Desktop & Window Keybindings

Modifiers: **`SUPER` (`Win` / `Cmd`)** and **`Alt` (`Option`)** (Cross-platform parity).

| Shortcut | Action | Windows (Komorebi / WHKD) | macOS (AeroSpace) | Linux (CachyOS / Hyprland) |
| :--- | :--- | :--- | :--- | :--- |
| **`SUPER + 1` .. `6`** | Switch to Workspace 1..6 | `komorebic focus-workspace 0..5` | `workspace 1:web` .. `6:music` | `workspace, 1..6` |
| **`SUPER + Shift + 1` .. `6`** | Move Window to Workspace & Follow | `komorebic move-to-workspace 0..5` | `move-node-to-workspace` + `workspace` | `movetoworkspace, 1..6` |
| **`Alt + Tab`** | Workspace Ping-Pong | Last workspace | `workspace-back-and-forth` | `workspace, previous` |
| **`Alt + Arrows` / `HJKL`** | Focus Window Direction | `komorebic focus left/down/up/right` | `focus left/down/up/right` | `movefocus, l/d/u/r` |
| **`Alt + Shift + Arrows` / `HJKL`** | Move / Swap Window | `komorebic move left/down/up/right` | `move left/down/up/right` | `movewindow, l/d/u/r` |
| **`Alt + V` / `Cmd+Shift+V`** | Toggle Floating Window | `komorebic toggle-float` | `layout floating tiling` | `togglefloating` |
| **`Alt + F` / `Cmd+Shift+F`** | Toggle Fullscreen / Maximize | `komorebic toggle-monocle` | `fullscreen` | `fullscreen, 1` |
| **`Alt + C`** | Close Active Window | `komorebic close` | `close` | `killactive` |
| **`Alt + B`** | Balance Split Sizes | `komorebic retile` | `balance-sizes` | Equalize splits |
| **`Alt + /` \| `Alt + ,`** | Layout: Tiles \| Accordion | Toggle layout presets | `layout tiles` \| `accordion` | Dynamic tiling |
| **`Alt + S`** | Floating Scratchpad Pocket | Quake terminal | `vibe-scratchpad` (Floating Ghostty) | Special workspace |
| **`Alt + D` / `Cmd+Shift+D`** | Coffee Shop Music Deck | Top/Bottom music split | `vibe-deck` (`Spotify` 65% + `cava` 35%) | Music deck layout |
| **`Alt + Ctrl + Left / Right`** | Resize Split Ratio | Preset ratio resize | `resize smart -50` / `+50` | Split resize |
| **`Alt + Shift + ;`** | Service / Rescue Mode | Layout rescue | `mode service` (`r` flatten, `b` balance) | Submap service |
| **`Alt + Shift + R`** | Reload Config | `whkd -r` / Komorebi reload | `reload-config` | `hyprctl reload` |
| **`SUPER + Space`** | App Search / Launcher | Flow Launcher (`Flow.Launcher.exe`) | Raycast (`Raycast.app`) | Wofi Launcher (`wofi --show drun`) |
| **`SUPER + >` / `SUPER + <`** | Cheatsheet & Keybinds HUD | Opens HUD in Quake dropdown terminal (`cheatsheet`) | Opens floating Ghostty HUD (`cheatsheet --toggle`) | Opens `cheatsheet` in Ghostty scratchpad |
| **`SUPER + A`** | Audio Mixer (Per-App Volume) | EarTrumpet Flyout (`vibe-audio toggle-flyout`) | Control Center / Sound | `pwvucontrol` (Floating) |
| **`SUPER + Ctrl + A`** | Instant Audio Output Switch | Audio Sink Toggle (`vibe-audio toggle-sink`) | Audio Device Toggle | `toggle-audio-sink.sh` |

---

## 2. Workspace Layout Map

| Workspace | Name | Assigned Applications | Behavior / Rules |
| :---: | :--- | :--- | :--- |
| **1** | `web` | Google Chrome, Brave, Firefox | Tiled |
| **2** | `code` | VS Code, OpenCode, Codex, Paseo | Tiled (Master-Stack) |
| **3** | `term` | Ghostty, Windows Terminal | Tiled |
| **4** | `gaming` | Steam, Battle.net, WoW, Game Launchers | **Un-tiled / Floating**, Gaps: 0, Borders: Off, Direct VRR/Tearing |
| **5** | `discord` | Discord, Vesktop | Tiled |
| **6** | `HiFi` | Spotify | Tiled |

---

## 3. Gaming Model Offload & GPU Protection

- **Game Detection**: Triggered automatically via **GameMode hooks** (Linux) and **GPU Guard** (Windows & Linux).
- **VRAM Eviction**: Unloads `vibe-fast` (Qwen3-14B) and stops background ComfyUI batch containers whenever games launch.
- **VRAM Recovery**: Waits for game exit and free VRAM before restarting `vibe-fast`. ComfyUI remains strictly **on-demand** (no auto-restart).
- **Windows Registry Helper**:
  - Disable conflicting Windows shortcuts: `powershell -File adapters/os-windows/disable-win-hotkeys.ps1`
  - Restore default Windows shortcuts: `powershell -File adapters/os-windows/restore-win-hotkeys.ps1`

---

## 4. Sovereign AI Mesh Endpoints & Ports

| Endpoint / Service | Port | Node | Routing / Purpose |
| :--- | :--- | :--- | :--- |
| **LiteLLM Gateway** | `4000` | `miniwin` (Sole Gateway) | Primary AI Gateway & Router across cluster (`http://100.96.121.73:4000/v1`) |
| **LM Studio (Qwen3-14B)** | `1234` | `miniwin` | Ultra-fast local coding/chat engine (RTX 5080, $0 metered) |
| **Open WebUI** | `8080` | `miniwin` | Web UI for chat, models & image generation (Dynamic `/v1/models` retrieval) |
| **ComfyUI (Flux/Wan)** | `8188` | `miniwin` | Hardware-accelerated diffusion pipeline |
| **Paseo Daemon** | `6767` | `miniwin` / `mac-llm` | Worktree agent controller and session runner |
| **Tailscale Mesh** | `100.x.y.z` | All Nodes | Private encrypted East-West node communication |

---

## 5. Sovereign AI Model Taxonomy & Quick CLI Cheatsheet

Models use explicit billing prefixes to make cost transparent:

| Tier / Prefix | Model Identifier | Backend Target | Cost / Billing | CLI Invocation Example |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 1 (`vibe-`)** | `vibe-fast` | LM Studio Qwen3 14B | **$0.00** (Local Silicon) | `mods -m vibe-fast "quick question"`<br>`aichat -m litellm:vibe-fast` |
| **Tier 1 (`vibe-`)** | `vibe-research` | OpenRouter Sonar + Tavily | Free/Low (Web Search) | `vibe-research "topic"` |
| **Tier 1 (`vibe-`)** | `vibe-embed` | Nomic Embed Text v1.5 | **$0.00** (Local Embeddings) | Used by RAG & Vector Stores |
| **Tier 2 (`subs-`)** | `subs-gpt-developer` | ChatGPT Plus `gpt-6.1-sol` (Medium) | **$0.00** (Flat Sub Quota) | `codex -p developer`<br>`aichat -m litellm:subs-gpt-developer` |
| **Tier 2 (`subs-`)** | `subs-gpt-architect` | ChatGPT Plus `gpt-6.1-sol` (High) | **$0.00** (Flat Sub Quota) | `codex -p architect`<br>`aichat -m litellm:subs-gpt-architect` |
| **Tier 2 (`subs-`)** | `subs-gpt-specialist` | ChatGPT Plus `gpt-6-astra` (Medium) | **$0.00** (Flat Sub Quota) | `codex -p specialist`<br>`aichat -m litellm:subs-gpt-specialist` |
| **Tier 3 (`cred-`)** | `cred-gemini-developer` | OpenRouter Gemini 3.8 Flash | **Metered** ($15/mo cap, 1M ctx) | `aichat -m litellm:cred-gemini-developer` |
| **Tier 3 (`cred-`)** | `cred-gemini-architect` | OpenRouter Gemini 4 Argon | **Metered** ($15/mo cap, 1M ctx) | `aichat -m litellm:cred-gemini-architect` |

*Default coding fallback: `vibe-fast` → `subs-gpt-developer` → `cred-gemini-developer` → `cred-gemini-architect` (terminal).*  
*Legacy aliases (`gpt-sol-developer`, `gpt-sol-architect`, `gemini-developer`, etc.) remain fully functional.*
