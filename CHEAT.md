# VibeSetup Sovereign AI Mesh & Desktop Cheatsheet

Unified cross-platform keybindings, workstation shortcuts, and AI operations for **Windows (Komorebi/WHKD)** and **Linux (CachyOS/Hyprland)**.

---

## 1. Unified Desktop & Window Keybindings

Modifier: **`SUPER` / `Win` Key** (Cross-platform consistency).

| Shortcut | Action | Windows (Komorebi / WHKD) | Linux (CachyOS / Hyprland) |
| :--- | :--- | :--- | :--- |
| **`SUPER + 1` .. `6`** | Switch to Workspace 1..6 | `komorebic focus-workspace 0..5` | `workspace, 1..6` |
| **`SUPER + Shift + 1` .. `6`** | Move Window to Workspace 1..6 | `komorebic move-to-workspace 0..5` | `movetoworkspace, 1..6` |
| **`SUPER + Left / Right / Up / Down`** | Focus Window Direction | `komorebic focus left/right/up/down` | `movefocus, l/r/u/d` |
| **`SUPER + Shift + Left / Right / Up / Down`** | Move / Swap Window | `komorebic move left/right/up/down` | `movewindow, l/r/u/d` |
| **`SUPER + Shift + Return`** | Promote to Master Window | `komorebic promote` | `layoutmsg, swapwithmaster` |
| **`SUPER + Q`** | Launch Terminal | `WindowsTerminal.exe` / `Ghostty` | `ghostty` |
| **`SUPER + C`** | Close Active Window | `komorebic close` | `killactive` |
| **`SUPER + V`** | Toggle Floating Window | `komorebic toggle-float` | `togglefloating` |
| **`SUPER + M`** | Toggle Fullscreen / Monocle | `komorebic toggle-monocle` | `fullscreen, 1` |
| **`SUPER + Space`** | App Search / Launcher | Flow Launcher (`Flow.Launcher.exe`) | Wofi Launcher (`wofi --show drun`) |
| **`SUPER + L`** | Lock Workstation | Windows Lock Screen (Native) | Hyprlock (`hyprlock`) |
| **`Alt + Space`** | Dropdown Quick Terminal | Windows Quake Terminal (`wt -w _quake`)| Ghostty Dropdown Scratchpad |
| **`SUPER + <` / `SUPER + \`** | Cheatsheet & Keybinds HUD | Opens HUD in Quake dropdown terminal (`cheatsheet`)| Opens `cheatsheet` in Ghostty scratchpad |
| **`SUPER + A`** | Audio Mixer (Per-App Volume) | EarTrumpet Flyout (`vibe-audio toggle-flyout`) | `pwvucontrol` / `pavucontrol` (Floating) |
| **`SUPER + Ctrl + A`** | Instant Audio Output Switch | Audio Sink Toggle (`vibe-audio toggle-sink`) | `toggle-audio-sink.sh` (Cycle device) |

---

## 2. Workspace Layout Map

| Workspace | Name | Assigned Applications | Behavior / Rules |
| :---: | :--- | :--- | :--- |
| **1** | `web` | Google Chrome, Brave, Firefox | Tiled |
| **2** | `code` | VS Code, OpenCode, Codex, Paseo | Tiled (Master-Stack) |
| **3** | `term` | Ghostty, Windows Terminal | Tiled |
| **4** | `gaming` | Steam, Battle.net, WoW, Game Launchers | **Un-tiled / Floating**, Gaps: 0, Borders: Off, Direct VRR/Tearing |
| **5** | `discord` | Discord, Vesktop | Tiled |
| **6** | `spotify` | Spotify | Tiled |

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
| **LiteLLM Gateway** | `4000` | `mac-llm` / `cachy-node` | Primary AI Gateway & Router across cluster |
| **vibe-fast (Qwen3-14B)** | `1234` | `miniwin` / `cachy-node` | Ultra-fast local coding/chat engine (RTX GPU) |
| **vibe-deep (Qwen3-14B-MLX)** | `1234` | `mac-llm` | Deep local reasoning engine (M2 Pro 32k context) |
| **Open WebUI** | `8080` | `miniwin` / `cachy-node` | Web UI for models & image generation |
| **ComfyUI (Flux/Wan)** | `8188` | `miniwin` / `cachy-node` | Hardware-accelerated diffusion pipeline |
| **Tailscale Mesh** | `100.x.y.z` | All Nodes | Private encrypted East-West node communication |
