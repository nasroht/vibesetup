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

## 3. Current Issues to Continue in Antigravity

### Issue 1: `Win + A` (EarTrumpet) does not open the flyout
- **Observation:** `Win + A` does nothing or fails to display the EarTrumpet flyout.
- **Diagnostics Done:**
  - EarTrumpet is running: `C:\Program Files\WindowsApps\40459File-New-Project.EarTrumpet_2.3.0.0_x86__725pr5jq8wr8a\EarTrumpet\EarTrumpet.exe` (PID: 30576).
  - `explorer.exe shell:AppsFolder\40459File-New-Project.EarTrumpet_725pr5jq8wr8a!EarTrumpet` does not trigger the flyout when EarTrumpet is already running in the background.
- **Next Step:**
  - EarTrumpet has a native setting inside its own UI under *EarTrumpet Settings -> Shortcuts -> Open EarTrumpet flyout*.
  - Alternatively, invoke EarTrumpet's tray icon via `UIAutomation` or assign a direct hotkey inside EarTrumpet itself (e.g. `Ctrl + Shift + A` or similar) that WHKD or EarTrumpet directly listens to.

### Issue 2: `Win + Ctrl + A` (SoundSwitch) fails with timeout
- **Observation:** Running `SoundSwitch.CLI.exe switch --type Playback` timed out with:
  ```text
  Switching Playback device...
  Error: The operation has timed out.
  ```
- **Diagnostics Done:**
  - Binary is at: `C:\Users\nasroht\AppData\Local\Programs\SoundSwitch\SoundSwitch.CLI.exe`.
  - The SoundSwitch GUI background process was **not running** (`Get-Process SoundSwitch` returned nothing).
  - `SoundSwitch.CLI.exe` needs the SoundSwitch background daemon/GUI process running to execute the device switch IPC call.
- **Next Step:**
  - Ensure `SoundSwitch.exe` starts automatically with Windows / Komorebi.
  - Test `SoundSwitch.CLI.exe switch --type Playback` while `SoundSwitch.exe` is actively running.
  - Or, use a standalone PowerShell script using `AudioDeviceCmdlets` (`Set-AudioDevice`) to cycle playback devices without depending on SoundSwitch.

### Issue 3: Quake Dropdown Terminal Placement
- **Observation:** Windows Terminal Quake (`wt.exe -w _quake`) spawns in the current workspace rather than sliding down from top.
- **Status:** We added `_quake` and `CASCADIA_HOSTING_WINDOW_CLASS` to Komorebi's `floating_applications` list in `templates/configs/komorebi/komorebi.json` and restarted Komorebi via `adapters/os-windows/sync-komorebi-stack.ps1`.
- **Next Step:** Verify if Komorebi now respects the float rule or if `komorebic toggle-float` needs to be sent on window spawn.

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
