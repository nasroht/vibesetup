#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent(true)

; ==============================================================================
; Hyprland-style Workspaces & Hotkey HUD for Windows 11
; Alt + 1..9         : Instant switch to Desktop 1..9
; Alt + Shift + 1..9   : Move active window to Desktop 1..9 & follow
; Alt + Shift + O      : Re-organize all windows into their designated home desktops
; Alt + / (or Alt + ?) : Toggle Floating Hotkey Cheat Sheet HUD
; ==============================================================================

dllPath := A_ScriptDir . "\VirtualDesktopAccessor.dll"
if !FileExist(dllPath) {
    dllPath := "C:\Scripts\VirtualDesktopAccessor.dll"
}

if !FileExist(dllPath) {
    MsgBox("VirtualDesktopAccessor.dll not found at: " . dllPath, "Hyprland Workspaces Error", 16)
    ExitApp(1)
}

hDll := DllCall("LoadLibrary", "Str", dllPath, "Ptr")
if !hDll {
    MsgBox("Failed to load VirtualDesktopAccessor.dll", "Hyprland Workspaces Error", 16)
    ExitApp(1)
}

; Tray Menu
A_IconTip := "Hyprland Workspaces & Hotkeys (Alt+/ for Help)"

; Switch directly to desktop index (0-indexed: 0 = Desktop 1, etc.)
SwitchToDesktop(targetIndex) {
    global hDll
    count := DllCall("VirtualDesktopAccessor.dll\GetDesktopCount", "Int")
    while (count <= targetIndex) {
        DllCall("VirtualDesktopAccessor.dll\CreateDesktop")
        count := DllCall("VirtualDesktopAccessor.dll\GetDesktopCount", "Int")
    }
    DllCall("VirtualDesktopAccessor.dll\GoToDesktopNumber", "Int", targetIndex)
}

; Move currently focused window to desktop index and switch there
MoveActiveWindowToDesktop(targetIndex) {
    global hDll
    count := DllCall("VirtualDesktopAccessor.dll\GetDesktopCount", "Int")
    while (count <= targetIndex) {
        DllCall("VirtualDesktopAccessor.dll\CreateDesktop")
        count := DllCall("VirtualDesktopAccessor.dll\GetDesktopCount", "Int")
    }
    try {
        hwnd := WinGetID("A")
        if (hwnd) {
            DllCall("VirtualDesktopAccessor.dll\MoveWindowToDesktopNumber", "Ptr", hwnd, "Int", targetIndex)
            DllCall("VirtualDesktopAccessor.dll\GoToDesktopNumber", "Int", targetIndex)
        }
    }
}

; Auto-Organize applications into their dedicated workspaces
; Desktop 0: Web (Browsers)
; Desktop 1: Code (Antigravity / VS Code)
; Desktop 2: Term (Windows Terminal)
; Desktop 3: Gaming (WoW, Steam, CurseForge, Battle.net)
; Desktop 4: Audio (Spotify, CLIAMP)
OrganizeWorkspaces() {
    global hDll
    rules := Map(
        "chrome.exe", 0,
        "msedge.exe", 0,
        "firefox.exe", 0,
        "brave.exe", 0,
        "Antigravity.exe", 1,
        "Code.exe", 1,
        "WindowsTerminal.exe", 2,
        "Wow.exe", 3,
        "WowB.exe", 3,
        "WowClassic.exe", 3,
        "steam.exe", 3,
        "CurseForge.exe", 3,
        "Battle.net.exe", 3,
        "Spotify.exe", 4
    )

    for procName, targetDesktop in rules {
        try {
            for hwnd in WinGetList("ahk_exe " . procName) {
                DllCall("VirtualDesktopAccessor.dll\MoveWindowToDesktopNumber", "Ptr", hwnd, "Int", targetDesktop)
            }
        }
    }
}

; Run workspace organizer on launch
SetTimer(OrganizeWorkspaces, -1000)

; ==============================================================================
; Floating Cheat Sheet HUD Overlay (Alt + /)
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
    g.AddText("w680 Center", "Press Alt + < (or Alt + F1 or Escape) to dismiss  |  Editable via templates/cheatsheet.json")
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
    g.AddText("w320", "Alt + 6..9`t`tDesktops 6–9 (Auto-spawns)")

    g.SetFont("s10 bold cA6E3A1", "Segoe UI Variable Text")
    g.AddText("w320 xs", "📦 Window Routing")
    g.SetFont("s9 cCDD6F4", "Consolas")
    g.AddText("w320", "Alt + Shift + 1..9`tMove window to Desktop N")
    g.AddText("w320", "Alt + Shift + O`tAuto-Organize all apps")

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
    g.AddText("w320", "Ctrl+Alt+Enter`tQuake Terminal dropdown")
    g.AddText("w320", "Alt + <`t`tToggle this cheat sheet")
    g.AddText("w320", "Win + Home`t`tMinimize inactive windows")
    g.AddText("w320", "Win + V`t`tClipboard history manager")

    g.OnEvent("Escape", (*) => CloseCheatSheet())
    g.OnEvent("Close", (*) => CloseCheatSheet())
    g.Show("Center")
}

; -----------------------------------------------------------------------------
; Hotkeys: Alt + 1..9 (Switch Workspace)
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

; -----------------------------------------------------------------------------
; Hotkeys: Workspace Utility, Quake Terminal & Cheat Sheet HUD
; -----------------------------------------------------------------------------
!+o::OrganizeWorkspaces()

; Cheat sheet toggle hotkeys (Norwegian < key has VK 0xE2 and SC 0x056)
!vkE2::ToggleCheatSheet()
!sc056::ToggleCheatSheet()
!+vkE2::ToggleCheatSheet()
!+sc056::ToggleCheatSheet()
!F1::ToggleCheatSheet() ; Universal fallback: Alt + F1

; Quake Terminal Dropdown Toggle (Ctrl + Alt + Enter)
ToggleQuakeTerminal() {
    DetectHiddenWindows(true)
    if (hwnd := WinExist("ahk_class CASCADIA_HOSTING_WINDOW_CLASS")) {
        if WinActive("ahk_id " . hwnd) {
            WinHide("ahk_id " . hwnd)
        } else {
            WinShow("ahk_id " . hwnd)
            WinActivate("ahk_id " . hwnd)
        }
    } else {
        Run("wt.exe -w _quake")
    }
}

^!Enter::ToggleQuakeTerminal()

; -----------------------------------------------------------------------------
; Suppress Unwanted Windows Hotkeys (Language Switcher)
; -----------------------------------------------------------------------------
#Space::Return ; Block Win+Space language switcher overlay
