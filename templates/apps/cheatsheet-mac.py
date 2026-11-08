#!/usr/bin/env python3
"""
cheatsheet - Sovereign AI Mesh & Desktop Shortcuts Guide for macOS
Displays an ANSI Catppuccin-styled terminal dashboard or opens the interactive floating GUI HUD.
"""

import sys
import os
import subprocess
import argparse
from pathlib import Path

# Catppuccin Mocha 24-bit ANSI colors
RESET = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"

LAVENDER = "\033[38;2;180;190;254m"
MAUVE    = "\033[38;2;203;166;247m"
SAPPHIRE = "\033[38;2;116;199;236m"
BLUE     = "\033[38;2;137;180;250m"
GREEN    = "\033[38;2;166;227;161m"
PEACH    = "\033[38;2;250;179;135m"
YELLOW   = "\033[38;2;249;226;175m"
RED      = "\033[38;2;243;139;168m"
TEXT     = "\033[38;2;205;214;244m"
SUBTEXT  = "\033[38;2;166;173;200m"

HTML_PATH = Path.home() / ".local" / "share" / "vibesetup" / "cheatsheet.html"
PID_FILE = Path("/tmp/cheatsheet-hud.pid")

def print_terminal_cheatsheet():
    print(f"\n{BOLD}{MAUVE}⚡ Sovereign AI Mesh & Desktop Cheat Sheet (macOS & Cross-Device){RESET}")
    print(f"{SUBTEXT}Central Gateway: {SAPPHIRE}http://mac-llm:4000/v1{SUBTEXT}  |  HUD Overlay: {YELLOW}Super + >{SUBTEXT}  |  Run {YELLOW}cheatsheet --hud{SUBTEXT}{RESET}\n")

    bar = "─" * 76

    # Section 1: AeroSpace Tiling & Workspaces
    print(f"{BOLD}{BLUE}┌── 🚀 AeroSpace Tiling & Workspaces {bar[:43]}┐{RESET}")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + 1..6{RESET}              Switch to workspace (1:web, 2:code, 3:term, 4:gaming, 5:chat, 6:music)")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + Shift + 1..6{RESET}        Move focused window to workspace")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + H / J / K / L{RESET}       Focus window left / down / up / right (or Arrow keys)")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + Shift + H/J/K/L{RESET}     Move window left / down / up / right (or Arrow keys)")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + V{RESET}                   Toggle window floating / tiling")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + F{RESET}                   Toggle window fullscreen")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + C{RESET}                   Close active window")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + /  |  Alt + ,{RESET}        Layout tiles (horizontal/vertical) | accordion")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + Ctrl + Left/Right{RESET}   Resize split smart -50 / +50")
    print(f"{BLUE}│{RESET}  {LAVENDER}Super + > (Cmd+Shift+.){RESET}   Toggle this Cheatsheet HUD overlay")
    print(f"{BLUE}│{RESET}  {LAVENDER}Alt + Shift + R{RESET}           Reload AeroSpace configuration")
    print(f"{BLUE}└───{bar}┘{RESET}\n")

    # Section 2: vibe-img 4 Options
    print(f"{BOLD}{PEACH}┌── 🎨 vibe-img Unified Imaging CLI (FLUX.2 Klein 4B + Real-ESRGAN x4) {bar[:10]}┐{RESET}")
    print(f"{PEACH}│{RESET}  {GREEN}1. wallpaper{RESET}  {BOLD}16:9 + 4x upscale to 8K (7680x4288):{RESET}")
    print(f"{PEACH}│{RESET}     {SUBTEXT}vibe-img wallpaper -Prompt \"neon cyberpunk skyline at twilight\"{RESET}")
    print(f"{PEACH}│{RESET}  {GREEN}2. icon{RESET}       {BOLD}1024x1024 + rembg transparency + multi-res Windows .ico:{RESET}")
    print(f"{PEACH}│{RESET}     {SUBTEXT}vibe-img icon -Prompt \"shield gaming badge\" -Output \"badge\"{RESET}")
    print(f"{PEACH}│{RESET}  {GREEN}3. generate{RESET}   {BOLD}Custom aspect ratios (1:1, 16:9, 9:16, 4:3, 21:9):{RESET}")
    print(f"{PEACH}│{RESET}     {SUBTEXT}vibe-img generate -Prompt \"retro synthwave\" -Aspect 1:1{RESET}")
    print(f"{PEACH}│{RESET}  {GREEN}4. edit{RESET}       {BOLD}Image-to-image / multi-reference condition editing:{RESET}")
    print(f"{PEACH}│{RESET}     {SUBTEXT}vibe-img edit -Input \"photo.png\" -Prompt \"add neon visor\"{RESET}")
    print(f"{PEACH}│{RESET}  {DIM}Note: Runs on RTX 5080 speed node; files transfer directly to local $(pwd).{RESET}")
    print(f"{PEACH}└───{bar}┘{RESET}\n")

    # Section 3: Sovereign Models
    print(f"{BOLD}{SAPPHIRE}┌── ⚡ Sovereign AI Models & Inference Grid {bar[:35]}┐{RESET}")
    print(f"{SAPPHIRE}│{RESET}  {LAVENDER}vibe-fast{RESET}      {BOLD}Qwen3 14B Q4_K_M{RESET} (RTX 5080, native tools, 24,576-token context)")
    print(f"{SAPPHIRE}│{RESET}  {LAVENDER}vibe-deep{RESET}      {BOLD}Qwen3 30B MoE{RESET} (Mac M2 Pro, 24,576-token context)")
    print(f"{SAPPHIRE}│{RESET}  {LAVENDER}vibe-research{RESET}  {BOLD}BigBang-v1 21GB{RESET} (research/JIT acceptance pending; no cloud fallback)")
    print(f"{SAPPHIRE}│{RESET}     {SUBTEXT}aichat -m litellm:vibe-research \"Deep comparative analysis\"{RESET}")
    print(f"{SAPPHIRE}│{RESET}     {SUBTEXT}mods -m vibe-research \"Literature review of eBPF networking\"{RESET}")
    print(f"{SAPPHIRE}└───{bar}┘{RESET}\n")

    # Section 4: AI Tools Stack
    print(f"{BOLD}{MAUVE}┌── 🤖 AI Tools Stack (CLI & IDE Agents) {bar[:38]}┐{RESET}")
    print(f"{MAUVE}│{RESET}  {GREEN}opencode{RESET}       Autonomous coding agent: {SUBTEXT}opencode{RESET}")
    print(f"{MAUVE}│{RESET}  {GREEN}mods{RESET}           Unix piping & CLI reasoning: {SUBTEXT}cat log.txt | mods -m vibe-fast \"find bug\"{RESET}")
    print(f"{MAUVE}│{RESET}  {GREEN}aichat{RESET}         Instant terminal REPL: {SUBTEXT}aichat -m litellm:vibe-fast{RESET}")
    print(f"{MAUVE}│{RESET}  {GREEN}Continue{RESET}       VS Code inline code edits ({LAVENDER}Ctrl+I{RESET}) & chat ({LAVENDER}Ctrl+L{RESET})")
    print(f"{MAUVE}│{RESET}  {GREEN}Roo Code{RESET}       Autonomous multi-tool agent in VS Code sidebar")
    print(f"{MAUVE}└───{bar}┘{RESET}\n")

    # Section 5: Coffee Mode & Parachute
    print(f"{BOLD}{YELLOW}┌── ☕ Coffee Mode & Stall Parachute {bar[:42]}┐{RESET}")
    print(f"{YELLOW}│{RESET}  {TEXT}Busy GPU / Swapping{RESET}   Coding request queued in memory up to 60s")
    print(f"{YELLOW}│{RESET}  {TEXT}Audio / Banners{RESET}       Instant Mac chime ({LAVENDER}Glass.aiff{RESET}) & Action Center toast")
    print(f"{YELLOW}│{RESET}  {TEXT}Inactivity Guard{RESET}      Local-only routing; no automatic cloud fallback")
    print(f"{YELLOW}└───{bar}┘{RESET}\n")

def wait_for_exit_key():
    print(f"  {SUBTEXT}Press {BOLD}{YELLOW}[q]{RESET}{SUBTEXT}, {BOLD}{YELLOW}[Esc]{RESET}{SUBTEXT}, or {BOLD}{YELLOW}[Enter]{RESET}{SUBTEXT} to close...{RESET}", end="", flush=True)
    if sys.stdin.isatty():
        import termios
        import tty
        import select
        fd = sys.stdin.fileno()
        old = termios.tcgetattr(fd)
        try:
            tty.setraw(fd)
            # Drain initial terminal emulator capability sequences
            while True:
                r, _, _ = select.select([fd], [], [], 0.05)
                if not r:
                    break
                sys.stdin.read(1)

            # Wait for user keystroke
            while True:
                r, _, _ = select.select([fd], [], [], 0.5)
                if not r:
                    continue
                ch = sys.stdin.read(1)
                if ch == '':  # EOF
                    break
                if ch == '\x1b':
                    # Differentiate bare Escape key from escape sequence (arrow keys/query)
                    r2, _, _ = select.select([fd], [], [], 0.05)
                    if r2:
                        while True:
                            r3, _, _ = select.select([fd], [], [], 0.02)
                            if not r3:
                                break
                            sys.stdin.read(1)
                        continue
                    else:
                        break
                elif ch in ('q', 'Q', '\r', '\n', ' ', '\x03'):
                    break
        finally:
            termios.tcsetattr(fd, termios.TCSADRAIN, old)
    else:
        try:
            input()
        except (EOFError, KeyboardInterrupt):
            pass
    print()

def run_hud():
    try:
        print_terminal_cheatsheet()
        wait_for_exit_key()
    finally:
        PID_FILE.unlink(missing_ok=True)

def toggle_hud():
    # 1. Check PID file
    if PID_FILE.exists():
        try:
            pid = int(PID_FILE.read_text().strip())
            os.kill(pid, 0)
            os.kill(pid, 15)  # SIGTERM
            PID_FILE.unlink(missing_ok=True)
            return
        except (ProcessLookupError, ValueError):
            PID_FILE.unlink(missing_ok=True)
        except Exception:
            pass

    # 2. Check pgrep fallback
    try:
        out = subprocess.run(["pgrep", "-f", "Cheatsheet HUD"], capture_output=True, text=True)
        pids = [int(p) for p in out.stdout.split() if p.isdigit()]
        if pids:
            for p in pids:
                try:
                    os.kill(p, 15)
                except Exception:
                    pass
            PID_FILE.unlink(missing_ok=True)
            return
    except Exception:
        pass

    # 3. Spawn floating Ghostty window
    ghostty_bin = "/Applications/Ghostty.app/Contents/MacOS/ghostty"
    if not os.path.exists(ghostty_bin):
        ghostty_bin = "ghostty"

    this_script = str(Path(__file__).resolve())
    cmd = [
        ghostty_bin,
        "--title=Cheatsheet HUD",
        "--window-width=88",
        "--window-height=42",
        "--confirm-close-surface=false",
        "-e", sys.executable, this_script, "--hud"
    ]
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    PID_FILE.write_text(str(proc.pid))

def open_gui():
    if not HTML_PATH.exists():
        print(f"[cheatsheet] Error: HTML HUD not found at {HTML_PATH}", file=sys.stderr)
        sys.exit(1)
    print(f"[cheatsheet] 🖥️ Opening Floating Cheat Sheet HUD ({HTML_PATH})...")
    subprocess.run(["open", str(HTML_PATH)], check=False)

def main():
    parser = argparse.ArgumentParser(description="Sovereign AI Mesh macOS Cheat Sheet")
    parser.add_argument("--toggle", "-t", action="store_true", help="Toggle floating Ghostty terminal HUD")
    parser.add_argument("--hud", action="store_true", help="Run interactive HUD inside terminal window")
    parser.add_argument("--gui", "-g", action="store_true", help="Open floating GUI HTML HUD")
    parser.add_argument("--json", "-j", action="store_true", help="Print raw JSON format")
    args = parser.parse_args()

    if args.toggle:
        toggle_hud()
    elif args.hud:
        run_hud()
    elif args.gui:
        open_gui()
    elif args.json:
        json_path = Path.home() / ".local" / "share" / "vibesetup" / "cheatsheet.json"
        if not json_path.exists():
            json_path = Path.home() / "Projects" / "vibesetup" / "templates" / "apps" / "cheatsheet.json"
        if json_path.exists():
            print(json_path.read_text())
        else:
            print("{}", file=sys.stderr)
    else:
        print_terminal_cheatsheet()

if __name__ == "__main__":
    main()
