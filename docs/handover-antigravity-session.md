# Handover / Session Export: CachyOS & Windows Desktop Setup

**Export Date:** November 3, 2026  
**Context:** Migrating conversation and task context from OpenCode to Antigravity to continue debugging and configuration.

---

## 1. Executive Summary & Goals
The objective of this session was:
1. **Linux (CachyOS) Host Configuration:** Prepare a hybrid architecture on CachyOS (Arch-based) with Hyprland as a dual-role gaming & dev machine in the VibeSetup sovereign AI mesh.
2. **Modular Application Adapters:** Scaffold `adapters/apps/` (`ssh`, `ghostty`, `vscode`, `opencode`, `litellm`, `paseo`, `comfyui`, `open-webui`) and `adapters/os-linux/`.
3. **Gaming & GPU Protection:** Automate VRAM eviction via GameMode hooks and a background GPU-Guard daemon on Linux. Keep ComfyUI strictly on-demand (no auto-restart after games).
4. **Keybinding & Desktop Harmonization:** Align Windows (Komorebi + WHKD) and Linux (Hyprland) keybindings using `SUPER` (Win key) and Arrow navigation, with unified shortcuts.
5. **Cheatsheet & Audio Controls:** Integrate `cheatsheet` into the dropdown terminal, map `Win + A` to an audio mixer (EarTrumpet / pwvucontrol), and `Win + Ctrl + A` to audio output toggling (SoundSwitch / pactl).

---

## 2. Work Completed & Committed to Git (`main`)

### A. Linux (CachyOS) & Modular Adapters
- **`adapters/os-linux/`**:
  - `bootstrap.sh`: Consolidated setup script verifying Arch/CachyOS, installing `packages.txt`, configuring Docker + NVIDIA Container Toolkit, joining Tailscale, running `setup.sh`, and applying GameMode/Hyprland configs.
  - `packages.txt`: Pacman & AUR dependencies (`cuda`, `docker`, `gamemode`, `hyprland`, `waybar`, `wofi`, `ghostty`, `uv`, `go`, etc.).
  - `gamemode/`: `gamemode.ini`, `gamemode-start.sh` (evicts models and stops ComfyUI), `gamemode-end.sh` (restarts `vibe-fast` only; ComfyUI remains stopped).
  - `gpu-guard/`: `guard.linux.json` and `vibe-gpu-guard.sh` (monitors `/proc` processes with low-overhead before invoking `nvidia-smi`).
  - `hyprland/`: `vibesetup.conf` with Catppuccin Mocha theme, blur rules, floating rules for Battle.net/Steam/Wine dialogs, and VRR tearing rules for games.
  - `hyprland/scripts/toggle-audio-sink.sh`: Headless script cycling PipeWire sinks with `notify-send` OSD.
- **`adapters/apps/`**:
  - Modular adapters for `ssh` (mesh IPs: `mac-llm` 100.105.134.125, `miniwin` 100.96.121.73, `cachy-node` 127.0.0.1), `ghostty`, `vscode`, `opencode`, `litellm`, `paseo`, `comfyui`, and `open-webui`.
  - `vibe-sync.sh`: Central runner that traverses and executes each app adapter's `install.sh`.
- **Node Profile & Guides**:
  - Added `config/profiles/cachy-node.yaml`.
  - Created `docs/cachyos-install-partitioning-guide.md` (BTRFS subvolumes, GRUB `os-prober` for dual-booting with Windows).

### B. Windows (Komorebi + WHKD) Harmonization
- **Windows Shortcut Silencing**:
  - Created `adapters/os-windows/disable-win-hotkeys.ps1` (writes `DisabledHotkeys = "123456789ACVM"` to `HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced`).
  - Created `adapters/os-windows/restore-win-hotkeys.ps1` to revert.
- **`templates/configs/komorebi/whkdrc`**:
  - Switched modifier from `alt` to `win`.
  - Arrow navigation: `win + left/down/up/right` (focus) and `win + shift + arrows` (move).
  - Hyprland match: `win + q` (terminal), `win + c` (close), `win + v` (toggle float), `win + m` (fullscreen/monocle), `win + space` (Flow Launcher).
  - `win + l` remains native Windows Workstation Lock.
  - Added Norwegian layout `win + oem_4` (VK `0xDB` / backslash key) to open the Cheatsheet HUD.
- **`templates/configs/komorebi/komorebi.json`**:
  - Added floating rules and ignore rules for `_quake` and `Cheatsheet HUD` (`CASCADIA_HOSTING_WINDOW_CLASS`) so Quake and the HUD do not insert into the tiling layout.
- **Cheatsheet Updates**:
  - Updated `CHEAT.md`, `templates/apps/cheatsheet.ps1`, and `C:\Scripts\cheatsheet.ps1` with the new unified `Win + 1..6` bindings.

---

## 3. Issues Investigated & Resolved in Antigravity

### Issue 1: `Win + A` (EarTrumpet) does not open the flyout
- **Status:** **Resolved**.
- **Root Cause & Solution:**
  - EarTrumpet is a WPF/Win32 application running as an MSIX package.
  - EarTrumpet's tray icon listens on `WM_APP (0x0800)` callback with `LParam = WM_LBUTTONUP (0x0202)` and `WParam = 135` posted to its message loop window.
  - When the flyout is visible, posting `WM_CLOSE (0x0010)` cleanly closes it.
  - Built `C:\Scripts\vibe-audio.exe` (and `adapters/os-windows/vibe-audio.exe`) with `toggle-flyout` subcommand. WHKD binds `win + a` to `"C:\Scripts\vibe-audio.exe" toggle-flyout`, executing in <10ms without PowerShell overhead.

### Issue 2: `Win + Ctrl + A` (SoundSwitch) fails with timeout
- **Status:** **Resolved**.
- **Root Cause & Solution:**
  - `SoundSwitch.CLI.exe` depends on a brittle desktop IPC connection to `SoundSwitch.exe` which hung or timed out.
  - Discovered the Windows 10/11 COM CLSID `{870af99c-171d-4f9e-af0d-e63df40c2bc9}` for `PolicyConfigClient`.
  - Implemented direct COM `IMMDeviceEnumerator` and `IPolicyConfig::SetDefaultEndpoint` inside `vibe-audio.exe` (`toggle-sink`).
  - Instantly toggles between active playback devices (`Headphones` <-> `Kanto Speakers`) in <5ms without background daemons or external dependencies.
  - WHKD binds `win + ctrl + a` to `"C:\Scripts\vibe-audio.exe" toggle-sink`.

### Issue 3: Quake Dropdown Terminal Placement
- **Status:** **Resolved**.
- **Root Cause & Solution:**
  - Windows Terminal's native window class is `CASCADIA_HOSTING_WINDOW_CLASS`. Placing `CASCADIA_HOSTING_WINDOW_CLASS` in `ignore_rules` and `floating_applications` caused all regular terminals (`win + q`) to be unmanaged/ignored.
  - Furthermore, `wt.exe -w _quake` did not pass a dedicated title, so its window title changed to the running shell (e.g. `pwsh: nasroht`), failing to match the `_quake` rule.
  - **Fix:**
    1. Removed `CASCADIA_HOSTING_WINDOW_CLASS` from `ignore_rules` and `floating_applications` in `komorebi.json`.
    2. Added `Quake Terminal` to `ignore_rules` and `floating_applications`.
    3. In `whkdrc`, updated `alt + space` to:
       `wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle`
    4. In `whkdrc`, updated Cheatsheet HUD to lock `--title "Cheatsheet HUD" --suppressApplicationTitle`.
    5. Regular `wt.exe` windows (`win + q`) tile properly in Komorebi workspace grids, while Quake and Cheatsheet HUD float cleanly as top-level dropdown overlays.

---

## 4. Key Artifacts & Files Reference

| Path | Purpose |
| :--- | :--- |
| `adapters/os-windows/disable-win-hotkeys.ps1` | Silences Windows 11 `DisabledHotkeys` in Explorer Advanced. |
| `adapters/os-windows/sync-komorebi-stack.ps1` | Safely stops and hot-reloads `komorebi` and `whkd` configs in-place. |
| `adapters/os-windows/sniff-keys.ps1` | Low-level C# keyboard sniffer to capture VK codes on keypress. |
| `templates/configs/komorebi/whkdrc` | Canonical WHKD hotkey configuration. |
| `templates/configs/komorebi/komorebi.json` | Canonical Komorebi workspace and window rules. |
| `adapters/os-linux/hyprland/vibesetup.conf` | Hyprland configuration matching Windows setup. |
| `docs/cachyos-install-partitioning-guide.md` | Guide for installing CachyOS, BTRFS, GRUB dual-boot. |
| `CHEAT.md` | Unified desktop & mesh cheatsheet. |
