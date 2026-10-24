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
    try {
        FileAppend("Switching to desktop " . targetIndex . " (" . name . ") at " . A_Now . "`n", "C:\Scripts\hotkey_debug.log")
    }
    Run('"' . vdExe . '" /Animation:0 /Switch:' . targetIndex,, "Hide")
}

; Move currently focused window to desktop index and switch there
MoveActiveWindowToDesktop(targetIndex) {
    global vdExe, desktopNames
    name := (targetIndex < desktopNames.Length) ? desktopNames[targetIndex + 1] : ("Desktop " . (targetIndex + 1))
    ShowWorkspaceOSD("📦 Moved to: " . name)
    try {
        FileAppend("Moving active window to desktop " . targetIndex . " at " . A_Now . "`n", "C:\Scripts\hotkey_debug.log")
    }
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

    g.SetFont("s14 bold cCBA6F7", "Segoe UI Variable Display")
    g.AddText("w680 Center", "⚡ Sovereign Mesh Hotkey Cheat Sheet")

    g.SetFont("s9 cA6ADC8", "Segoe UI")
    g.AddText("w680 Center", "Press Alt + < (or Alt + F1 or Escape) to dismiss")
    g.AddText("w680 0x10", "") ; Divider line

    ; Column 1: Workspaces & Routing
    g.SetFont("s10 bold c89B4FA", "Segoe UI Variable Text")
    g.AddText("w320 Section", "🚀 Workspaces & Desktops")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w320", "Alt + 1`t`tDesktop 1: Web (Browsers)")
    g.AddText("w320", "Alt + 2`t`tDesktop 2: Code (Antigravity)")
    g.AddText("w320", "Alt + 3`t`tDesktop 3: Term (PowerShell)")
    g.AddText("w320", "Alt + 4`t`tDesktop 4: Gaming (WoW/Steam)")
    g.AddText("w320", "Alt + 5`t`tDesktop 5: Audio (Spotify)")
    g.AddText("w320", "Alt + 6..9`t`tDesktops 6–9")

    g.SetFont("s10 bold cA6E3A1", "Segoe UI Variable Text")
    g.AddText("w320 xs", "📦 Window Routing")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w320", "Alt + Shift + 1..9`tMove window to Desktop N & follow")

    ; Column 2: Snap, Tile & Minimize
    g.SetFont("s10 bold cFAB387", "Segoe UI Variable Text")
    g.AddText("w320 ys Section", "🪟 Snap & Tiling (Single Monitor)")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w320", "Win + Left`t`tSnap window to Left half")
    g.AddText("w320", "Win + Right`t`tSnap window to Right half")
    g.AddText("w320", "Win + Up`t`tMaximize / Snap top quarter")
    g.AddText("w320", "Win + Down`t`tMinimize / Snap bottom")
    g.AddText("w320", "Win + Z`t`tWindows Snap Layouts picker")

    g.SetFont("s10 bold cF38BA8", "Segoe UI Variable Text")
    g.AddText("w320 xs", "⚡ Quick Summons & Shell")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w320", "Alt + 3`t`tFull Terminal Workspace")
    g.AddText("w320", "Alt + <`t`tToggle this cheat sheet")
    g.AddText("w320", "Win + Home`t`tMinimize inactive windows")
    g.AddText("w320", "Win + V`t`tClipboard history manager")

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
; -----------------------------------------------------------------------------
!vkE2::ToggleCheatSheet()
!sc056::ToggleCheatSheet()
!+vkE2::ToggleCheatSheet()
!+sc056::ToggleCheatSheet()
<^!vkE2::ToggleCheatSheet()
!F1::ToggleCheatSheet()

; -----------------------------------------------------------------------------
; Suppress Unwanted Windows Hotkeys (Language Switcher)
; -----------------------------------------------------------------------------
#Space::Return ; Block Win+Space language switcher overlay
