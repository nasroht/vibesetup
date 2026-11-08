# `miniwin` "Coffee Shop / OLED Cyberdeck" Visual Polish TODO

> **Core Invariant:** Keep **Komorebi**, **WHKD** (`templates/configs/komorebi/whkdrc`), and **YASB** (`templates/configs/yasb/config.yaml`) intact. `miniwin`'s Hyprland/Komorebi `Win` (`SUPER`) keybindings are the **authoritative keyboard standard** across the mesh (`mac-llm` AeroSpace now conforms to `miniwin`'s `Super + 1..6`, `Super + Arrows`, `Super + M`, `Super + Shift + R`, `Super + O`, and `Super + < / >`).
>
> See [`README.md` § Workstation UX & Visual Polish Parity (`mac-llm` Reference)](README.md#workstation-ux--visual-polish-parity-mac-llm-reference) for the architectural rationale behind each item below.

---

## 1. Komorebi Catppuccin Mocha Multi-State & Rounded Borders (`komorebi.json`)
- **Why (Reference from `mac-llm`):** On `mac-llm`, `JankyBorders` renders a 5px Catppuccin Mauve $\rightarrow$ Sapphire glow on the focused window and shifts to Peach/Red in Rescue/Service Mode so active focus and WM state are unmistakable at a glance.
- **What to change on `miniwin`:**
  In [`templates/configs/komorebi/komorebi.json`](templates/configs/komorebi/komorebi.json) (and `C:\Users\nasroht\komorebi.json`), replace the legacy `"Base16" / "Ashes"` theme block with Catppuccin Mocha state-aware colors and Windows 11 rounded corners:
  ```json
  "border": true,
  "border_width": 4,
  "border_offset": -1,
  "border_style": "Rounded",
  "border_implementation": "Komorebi",
  "theme": {
    "palette": "Catppuccin",
    "name": "Mocha",
    "single_window_border": "Mauve",
    "stack_border": "Sapphire",
    "monocle_border": "Peach",
    "floating_border": "Green",
    "unfocused_border": "Surface0",
    "bar_accent": "Mauve"
  }
  ```

---

## 2. WHKD Additive Ergonomics (`whkdrc` — Zero Breaking Changes)
- **Why (Reference from `mac-llm`):** Keep all existing `win + ...` bindings in [`templates/configs/komorebi/whkdrc`](templates/configs/komorebi/whkdrc) untouched, and add the 4 ergonomic helpers proven on `mac-llm`:
- **What to add to `whkdrc`:**
  1. **Move-and-Follow on `win + shift + 1..6`:** Verify `komorebic move-to-workspace 0..5` follows focus (Komorebi follows by default; if using `send-to-workspace`, keep `move-to-workspace` so view follows the window).
  2. **Instant Workspace Ping-Pong (`win + tab`):**
     ```ini
     win + tab               : komorebic focus-last-workspace
     ```
  3. **Vim `H/J/K/L` aliases alongside `Win + Arrows`:**
     ```ini
     win + h                 : komorebic focus left
     win + j                 : komorebic focus down
     win + k                 : komorebic focus up
     win + l                 : komorebic focus right
     win + shift + h         : komorebic move left
     win + shift + j         : komorebic move down
     win + shift + k         : komorebic move up
     win + shift + l         : komorebic move right
     ```
  4. **One-Key Cyberdeck (`win + d` / `alt + d`):**
     ```ini
     alt + d                 : pwsh.exe -NoProfile -WindowStyle Hidden -File "C:\Scripts\vibe-deck.ps1"
     ```

---

## 3. Windows Terminal HLSL Shader & Selection Polish (`windows-terminal-settings.json`)
- **Why (Reference from `mac-llm`):** On `mac-llm`, Ghostty runs a real-time GPU GLSL shader (`cursor_blaze.glsl` / `crt_bloom.glsl`), balanced padding, and `copy-on-select = clipboard`. Windows Terminal supports DirectX HLSL pixel shaders (`experimental.pixelShaderPath`) on the 240Hz ASUS ROG OLED display.
- **What to change on `miniwin`:**
  1. In [`templates/configs/windows-terminal-settings.json`](templates/configs/windows-terminal-settings.json), set:
     ```json
     "copyOnSelect": true
     ```
  2. (Optional OLED Polish) Add a subtle phosphor bloom HLSL shader (`C:\Scripts\shaders\crt_bloom.hlsl`) to `profiles.defaults`:
     ```json
     "experimental.pixelShaderPath": "C:\\Scripts\\shaders\\crt_bloom.hlsl"
     ```

---

## 4. YASB 2.0: Sovereign AI Mesh & VRAM Guard Pill (`templates/configs/yasb/config.yaml`)
- **Why (Reference from `mac-llm`):** On `mac-llm`, SketchyBar 2.0 displays a live right-hand pill (`󰚩 M2:CODE · ⚡5080`) showing local and remote mesh health.
- **What to change on `miniwin`:**
  Add a custom command/status widget to [`templates/configs/yasb/config.yaml`](templates/configs/yasb/config.yaml) (`right: ["ai_mesh", "gpu", "cpu", "memory", "volume", "clock"]`) that queries `http://127.0.0.1:1234/v1/models` and `guard.miniwin.json` state to show:
  - `󰚩 5080: Qwen3-14B` (Green border) when LM Studio is active
  - `🎨 5080: ComfyUI` (Peach border) when image/video generation holds the VRAM lock
  - `🎮 5080: Gaming Lock` (Mauve border) when a game is running

---

## 5. One-Key "OLED Music Deck" on Workspace 6 (`C:\Scripts\vibe-deck.ps1`)
- **Hard Invariant:** **Never move or touch `chrome.exe` / browser windows on Workspace 1 (`web`).** Workspace 1 (`web`) is strictly for browsing; Workspace 6 (`spotify`) is strictly for **Top (~65%) `Spotify` + Bottom (~35%) `cava`**.
- **Why (Reference from `mac-llm`):** On `mac-llm`, pressing `Alt + D` (`vibe-deck`) builds a Top / Bottom vertical split on Workspace `6:music` (leaving your browser on `1:web` completely untouched):
  - **Top (~65% height):** Official `Spotify` desktop client reskinned with **Spicetify + Catppuccin Mocha** (keeping 100% native Spotify Lossless / Very High audio quality), automatically loading **StreamBeats - Lofi by Harris Heller** (`spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO`)
  - **Bottom (~35% height):** Full-width `cava` 60fps audio spectrum visualizer in a 6-color Catppuccin Mocha gradient ([`templates/configs/cava/config`](templates/configs/cava/config))
- **Even Better on Windows:** On Windows, `cava` uses **WASAPI Loopback** natively—meaning `cava` visualizes the exact digital audio stream going to your headphones with zero room/mic noise!
- **Steps on `miniwin`:**
  1. Install `spicetify-cli`, `cava`, and `yazi` via Scoop/Winget:
     ```powershell
     scoop install spicetify-cli cava yazi poppler ffmpeg
     ```
  2. Install the Catppuccin Mocha Spicetify theme into `$env:APPDATA\spicetify\Themes\catppuccin` and apply:
     ```powershell
     git clone --depth 1 https://github.com/catppuccin/spicetify.git $env:TEMP\catppuccin-spicetify
     Copy-Item -Recurse $env:TEMP\catppuccin-spicetify\catppuccin "$env:APPDATA\spicetify\Themes\"
     spicetify config current_theme catppuccin color_scheme mocha inject_css 1 replace_colors 1 overwrite_assets 1 inject_theme_js 1
     spicetify backup apply
     ```
  3. Copy [`templates/configs/cava/config`](templates/configs/cava/config) to `$HOME\.config\cava\config` (replacing `method = portaudio` with `method = wasapi`).
  4. Create `C:\Scripts\vibe-deck.ps1` to switch Komorebi to Workspace 6 (`komorebic focus-workspace 5`) and tile **only** `Start-Process "spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO"` (Top ~65%) + `cava` (Bottom ~35%) — do **not** launch or move Chrome.

---

## 6. Unified Catppuccin Mocha CLI Suite (`fastfetch`, `yazi`, `lazygit`, `bat`, `fzf`, `btop4win`)
- **Why (Reference from `mac-llm`):** Every TUI tool on `mac-llm` now shares the exact same `#1e1e2e` / `#cba6f7` / `#89b4fa` Catppuccin Mocha palette and `<15ms` hardware/mesh readout.
- **Steps on `miniwin`:**
  1. Deploy [`templates/configs/fastfetch/config.jsonc`](templates/configs/fastfetch/config.jsonc) (adapted for RTX 5080 + Komorebi + 240Hz OLED) to `$HOME\.config\fastfetch\config.jsonc`.
  2. Deploy [`templates/configs/yazi/yazi.toml`](templates/configs/yazi/yazi.toml) and [`templates/configs/yazi/theme.toml`](templates/configs/yazi/theme.toml) to `$env:APPDATA\yazi\config\`.
  3. Deploy [`templates/configs/lazygit/config.yml`](templates/configs/lazygit/config.yml) to `$env:LOCALAPPDATA\lazygit\config.yml`.
  4. Deploy [`templates/configs/btop/themes/catppuccin_mocha.theme`](templates/configs/btop/themes/catppuccin_mocha.theme) to `btop4win` themes directory.
  5. Add `BAT_THEME="Catppuccin Mocha"`, Catppuccin Mocha `FZF_DEFAULT_OPTS`, `ff` (`fastfetch`), and `y` (`yazi` cwd wrapper) to [`templates/configs/Microsoft.PowerShell_profile.ps1`](templates/configs/Microsoft.PowerShell_profile.ps1).
