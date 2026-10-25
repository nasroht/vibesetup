#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent(true)
InstallKeybdHook(true, true)
#UseHook true

; ==============================================================================
; Hyprland-style Workspaces for Windows 11
; Supports both Left Alt and Right Alt (AltGr) on Norwegian keyboards
; Alt + 1..9         : Instant switch to Desktop 1..9 (0ms snap)
; Alt + Shift + 1..9   : Move active window to Desktop 1..9 & follow
; Alt + < (or Alt+F1)  : Toggle Floating Hotkey Cheat Sheet HUD
; ==============================================================================

global vdExe := "C:\Scripts\VirtualDesktop11.exe"
if !FileExist(vdExe) {
    vdExe := A_ScriptDir . "\VirtualDesktop11.exe"
}

global desktopNames := ["1: Web", "2: Code", "3: Term", "4: Gaming", "5: Audio", "6", "7", "8", "9"]

; Tray tooltip
A_IconTip := "Hyprland Workspaces (Alt+1..9)"

ShowWorkspaceOSD(msg) {
    ToolTip(msg)
    SetTimer(() => ToolTip(), -1200)
}

; Switch directly to desktop index (0-indexed: 0 = Desktop 1, etc.)
SwitchToDesktop(targetIndex) {
    global vdExe, desktopNames
    name := (targetIndex < desktopNames.Length) ? desktopNames[targetIndex + 1] : ("Desktop " . (targetIndex + 1))
    ShowWorkspaceOSD("🚀 Workspace: " . name)
    Run('"' . vdExe . '" /Animation:0 /Switch:' . targetIndex,, "Hide")
}

; Move currently focused window to desktop index and switch there
MoveActiveWindowToDesktop(targetIndex) {
    global vdExe, desktopNames
    name := (targetIndex < desktopNames.Length) ? desktopNames[targetIndex + 1] : ("Desktop " . (targetIndex + 1))
    ShowWorkspaceOSD("📦 Moved to: " . name)
    Run('"' . vdExe . '" /Animation:0 /GetDesktop:' . targetIndex . ' /MoveActiveWindow /Switch',, "Hide")
}

; ==============================================================================
; Floating Cheat Sheet HUD Overlay (Alt + < or Alt + F1)
; ==============================================================================
global cheatSheetGui := ""

CloseCheatSheet() {
    global cheatSheetGui
    if (cheatSheetGui is Gui) {
        try {
            cheatSheetGui.Destroy()
        }
        cheatSheetGui := ""
    }
}

ToggleCheatSheet() {
    global cheatSheetGui
    if (cheatSheetGui is Gui) {
        CloseCheatSheet()
        return
    }

    g := Gui("+AlwaysOnTop -Caption +ToolWindow +Border", "VibeSetup Shortcuts")
    cheatSheetGui := g
    g.BackColor := "1e1e2e" ; Catppuccin Mocha base

    g.SetFont("s15 bold cCBA6F7", "Segoe UI Variable Display")
    g.AddText("w1040 Center", "⚡ Sovereign AI Mesh & Desktop Cheat Sheet")

    g.SetFont("s9 cA6ADC8", "Segoe UI")
    g.AddText("w1040 Center", "Press Alt + < (or Escape) to dismiss  |  Central Gateway: http://mac-llm:4000/v1")
    g.AddText("w1040 0x10", "") ; Divider line

    ; -------------------------------------------------------------------------
    ; Column 1: Workspaces & Window Routing (w330)
    ; -------------------------------------------------------------------------
    g.SetFont("s10 bold c89B4FA", "Segoe UI Variable Text")
    g.AddText("w330 Section", "🚀 Workspaces & Desktops (Alt + 1..9)")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w330", "Alt + 1`t`tDesktop 1: Web (Browsers)")
    g.AddText("w330", "Alt + 2`t`tDesktop 2: Code (Antigravity/IDE)")
    g.AddText("w330", "Alt + 3`t`tDesktop 3: Term (PowerShell/Ghostty)")
    g.AddText("w330", "Alt + 4`t`tDesktop 4: Gaming (WoW/Steam)")
    g.AddText("w330", "Alt + 5`t`tDesktop 5: Audio (Spotify/Media)")
    g.AddText("w330", "Alt + 6..9`t`tDesktops 6–9 (Auto-spawns)")

    g.SetFont("s10 bold cA6E3A1", "Segoe UI Variable Text")
    g.AddText("w330 xs", "📦 Window Routing & Snapping")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w330", "Alt+Shift+1..9`tMove window to Desktop N & follow")
    g.AddText("w330", "Win + Left/Right`tTile Left / Right 50% split")
    g.AddText("w330", "Win + Up/Down`tMaximize / Snap corner / Restore")
    g.AddText("w330", "Win + Z`t`tWindows Snap Layouts picker")
    g.AddText("w330", "Win + V`t`tClipboard history manager")
    g.AddText("w330", "Win + Home`t`tMinimize inactive windows")

    ; -------------------------------------------------------------------------
    ; Column 2: Sovereign AI Models & Image Generation (w340 ys Section)
    ; -------------------------------------------------------------------------
    g.SetFont("s10 bold cFAB387", "Segoe UI Variable Text")
    g.AddText("w340 ys Section", "🎨 vibe-img (FLUX.2 Klein + Real-ESRGAN)")
    g.SetFont("s8 cA6ADC8", "Segoe UI")
    g.AddText("w340", "RTX 5080 VRAM Preemption (Evicts 14B -> 4-Step Diffusion)")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w340", "1. wallpaper`tvibe-img wallpaper -Prompt `"...`" (8K)")
    g.AddText("w340", "2. icon`tvibe-img icon -Prompt `"...`" (rembg .ico)")
    g.AddText("w340", "3. generate`tvibe-img generate -Prompt `"...`" -Aspect 16:9")
    g.AddText("w340", "4. edit`tvibe-img edit -Input img.png -Prompt `"...`"")
    g.SetFont("s8 cA6ADC8", "Segoe UI")
    g.AddText("w340", "Cross-Device: Run on Mac or Windows -> saves to local pwd")

    g.SetFont("s10 bold cCBA6F7", "Segoe UI Variable Text")
    g.AddText("w340 xs", "🔬 vibe-research (BigBang-v1 21GB)")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w340", "Mac M2 Pro JIT Swap (Unified Memory, up to 1hr run)")
    g.SetFont("s9 cA6E3A1", "Consolas")
    g.AddText("w340", "aichat -m litellm:vibe-research `"Deep topic`"")
    g.AddText("w340", "mods -m vibe-research `"Literature synthesis`"")
    g.SetFont("s8 cA6ADC8", "Segoe UI")
    g.AddText("w340", "Swaps with 30B MoE; 75s stall guard, falls back to Gemini")

    g.SetFont("s10 bold c89DCEB", "Segoe UI Variable Text")
    g.AddText("w340 xs", "⚡ vibe-fast & vibe-deep Coding")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w340", "vibe-fast`t`t14B Q5_K_M (RTX 5080, ~61 tok/s)")
    g.AddText("w340", "vibe-deep`t`t30B MoE (Mac M2 Pro, 32k ctx)")

    ; -------------------------------------------------------------------------
    ; Column 3: AI Tools & Coffee Mode (w340 ys Section)
    ; -------------------------------------------------------------------------
    g.SetFont("s10 bold cF38BA8", "Segoe UI Variable Text")
    g.AddText("w340 ys Section", "🤖 AI Tools Stack & How to Run")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w340", "OpenCode CLI`topencode (terminal coding agent)")
    g.AddText("w340", "VS Code (Continue)`tCtrl+I (inline edit), Ctrl+L (chat)")
    g.AddText("w340", "VS Code (Roo Code)`tAutonomous tool agent in sidebar")
    g.SetFont("s9 cA6E3A1", "Consolas")
    g.AddText("w340", "mods -m vibe-fast `"review staged diff`"")
    g.AddText("w340", "cat log.txt | mods -m vibe-deep `"find bug`"")
    g.AddText("w340", "aichat -m litellm:vibe-fast `"explain func`"")

    g.SetFont("s10 bold cF9E2AF", "Segoe UI Variable Text")
    g.AddText("w340 xs", "☕ Coffee Mode & Stall Parachute")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w340", "Busy GPU / Swapping`tRequest queued up to 60s")
    g.AddText("w340", "Desktop Audio/Toast`tAlerts on Mac chime & Win banner")
    g.AddText("w340", "Inactivity Watchdog`t75s silence -> Gemini Flash fallback")

    g.OnEvent("Escape", (*) => CloseCheatSheet())
    g.OnEvent("Close", (*) => CloseCheatSheet())
    g.Show("Center")
}

; -----------------------------------------------------------------------------
; Hotkeys: Left Alt + 1..9 (Switch Workspace)
; -----------------------------------------------------------------------------
!1::SwitchToDesktop(0) ; Desktop 1: Web
!2::SwitchToDesktop(1) ; Desktop 2: Code
!3::SwitchToDesktop(2) ; Desktop 3: Term
!4::SwitchToDesktop(3) ; Desktop 4: Gaming
!5::SwitchToDesktop(4) ; Desktop 5: Audio
!6::SwitchToDesktop(5) ; Desktop 6
!7::SwitchToDesktop(6) ; Desktop 7
!8::SwitchToDesktop(7) ; Desktop 8
!9::SwitchToDesktop(8) ; Desktop 9

; Numpad Support
!Numpad1::SwitchToDesktop(0)
!Numpad2::SwitchToDesktop(1)
!Numpad3::SwitchToDesktop(2)
!Numpad4::SwitchToDesktop(3)
!Numpad5::SwitchToDesktop(4)

; -----------------------------------------------------------------------------
; Hotkeys: Right Alt / AltGr + 1..9 (Norwegian Keyboard AltGr Support)
; -----------------------------------------------------------------------------
<^!1::SwitchToDesktop(0)
<^!2::SwitchToDesktop(1)
<^!3::SwitchToDesktop(2)
<^!4::SwitchToDesktop(3)
<^!5::SwitchToDesktop(4)
<^!6::SwitchToDesktop(5)
<^!7::SwitchToDesktop(6)
<^!8::SwitchToDesktop(7)
<^!9::SwitchToDesktop(8)

; -----------------------------------------------------------------------------
; Hotkeys: Alt + Shift + 1..9 (Move Active Window & Switch)
; -----------------------------------------------------------------------------
!+1::MoveActiveWindowToDesktop(0)
!+2::MoveActiveWindowToDesktop(1)
!+3::MoveActiveWindowToDesktop(2)
!+4::MoveActiveWindowToDesktop(3)
!+5::MoveActiveWindowToDesktop(4)
!+6::MoveActiveWindowToDesktop(5)
!+7::MoveActiveWindowToDesktop(6)
!+8::MoveActiveWindowToDesktop(7)
!+9::MoveActiveWindowToDesktop(8)

<^!+1::MoveActiveWindowToDesktop(0)
<^!+2::MoveActiveWindowToDesktop(1)
<^!+3::MoveActiveWindowToDesktop(2)
<^!+4::MoveActiveWindowToDesktop(3)
<^!+5::MoveActiveWindowToDesktop(4)

; -----------------------------------------------------------------------------
; Hotkeys: Cheat Sheet HUD (Norwegian < key: VK 0xE2 / SC 0x056 + Alt+F1)
; Triggered exclusively by Alt + < (or AltGr + < / Alt + F1).
; Shift + < (producing >) is intentionally excluded so it will NOT trigger.
; -----------------------------------------------------------------------------
!vkE2::ToggleCheatSheet()
!sc056::ToggleCheatSheet()
<^!vkE2::ToggleCheatSheet()
<^!sc056::ToggleCheatSheet()
!F1::ToggleCheatSheet()

; -----------------------------------------------------------------------------
; Suppress Unwanted Windows Hotkeys (Language Switcher)
; -----------------------------------------------------------------------------
#Space::Return ; Block Win+Space language switcher overlay
