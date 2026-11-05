#Requires AutoHotkey v2.0
#SingleInstance Force
InstallKeybdHook()
KeyHistory(0)

; Window matching & hidden window detection across workspaces
SetTitleMatchMode(2)
DetectHiddenWindows(True)

; Zero-latency execution tuning (Hyprland instant response)
SetWinDelay(-1)
SetControlDelay(-1)
ProcessSetPriority("High")

; Prevent Start Menu from activating when pressing, holding, or releasing the Windows key alone
A_MenuMaskKey := "vkE8"
~*LWin::Send("{Blind}{vkE8}")
~*RWin::Send("{Blind}{vkE8}")

; Non-blocking execution helper
RunHidden(cmd) {
    try {
        Run(cmd,, "Hide")
    }
}

Komorebic(args) {
    try {
        Run('komorebic.exe ' . args,, "Hide")
    }
}

; =====================================================================
; OSD Feedback (Transient Waybar-style indicator)
; =====================================================================
WorkspaceNames := ["1:web", "2:code", "3:term", "4:gaming", "5:discord", "6:spotify"]
OSD_Gui := ""
CurrentWorkspaceIdx := 0

; Click anywhere on OSD to dismiss immediately
HandleOSDClick(wParam, lParam, msg, hwnd) {
    global OSD_Gui
    if (OSD_Gui != "") {
        if (hwnd == OSD_Gui.Hwnd || DllCall("IsChild", "Ptr", OSD_Gui.Hwnd, "Ptr", hwnd)) {
            HideOSD()
            return 0
        }
    }
}
OnMessage(0x0201, HandleOSDClick) ; WM_LBUTTONDOWN

ShowOSD(displayText, duration := -1200) {
    global OSD_Gui
    try {
        if (OSD_Gui != "")
            OSD_Gui.Destroy()
    }
    OSD_Gui := Gui("+AlwaysOnTop -Caption +ToolWindow +Border", "VibeOSD")
    OSD_Gui.BackColor := "181825"
    OSD_Gui.MarginX := 18
    OSD_Gui.MarginY := 7

    ; Native Windows 11 rounded corners (Catppuccin floating pill)
    try {
        cornerPref := Buffer(4, 0)
        NumPut("UInt", 2, cornerPref) ; DWMWCP_ROUND
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", OSD_Gui.Hwnd, "UInt", 33, "Ptr", cornerPref, "UInt", 4)
    }

    OSD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
    ctrl := OSD_Gui.Add("Text",, displayText)
    ctrl.OnEvent("Click", (*) => HideOSD())

    ; Measure offscreen to calculate dynamic horizontal center
    OSD_Gui.Show("x-10000 y-10000 AutoSize NoActivate")
    OSD_Gui.GetPos(&gx, &gy, &gw, &gh)
    MonitorGetWorkArea(, &monL, &monT, &monR, &monB)
    targetX := monL + ((monR - monL - gw) // 2)
    OSD_Gui.Show("x" . targetX . " y16 NoActivate")

    SetTimer(HideOSD, duration)
}

HideOSD() {
    global OSD_Gui
    try {
        if (OSD_Gui != "") {
            OSD_Gui.Destroy()
            OSD_Gui := ""
        }
    }
}

ShowWorkspaceOSD(activeIdx) {
    ; Retired in favor of persistent Yasb top status bar
    return
}

Old_ShowWorkspaceOSD(activeIdx) {
    global OSD_Gui, WorkspaceNames
    try {
        if (OSD_Gui != "")
            OSD_Gui.Destroy()
    }
    OSD_Gui := Gui("+AlwaysOnTop -Caption +ToolWindow +Border", "VibeWorkspaceOSD")
    OSD_Gui.BackColor := "181825"
    OSD_Gui.MarginX := 16
    OSD_Gui.MarginY := 7

    ; Native Windows 11 rounded corners (Catppuccin floating pill)
    try {
        cornerPref := Buffer(4, 0)
        NumPut("UInt", 2, cornerPref) ; DWMWCP_ROUND
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", OSD_Gui.Hwnd, "UInt", 33, "Ptr", cornerPref, "UInt", 4)
    }

    for idx, name in WorkspaceNames {
        isCur := (idx == activeIdx)
        posOpt := (idx == 1) ? "Section" : "ys x+12"

        if (isCur) {
            ; Active workspace: Catppuccin Blue with filled indicator
            OSD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
            ctrl := OSD_Gui.Add("Text", posOpt, "● " . name)
            ctrl.OnEvent("Click", (*) => HideOSD())
        } else {
            ; Inactive workspaces: Subtle Catppuccin Overlay0 with hollow indicator
            OSD_Gui.SetFont("s10 c6c7086", "Cascadia Code")
            ctrl := OSD_Gui.Add("Text", posOpt, "○ " . name)
            ctrl.OnEvent("Click", (*) => HideOSD())
        }
    }

    ; Measure offscreen to calculate dynamic horizontal center
    OSD_Gui.Show("x-10000 y-10000 AutoSize NoActivate")
    OSD_Gui.GetPos(&gx, &gy, &gw, &gh)
    MonitorGetWorkArea(, &monL, &monT, &monR, &monB)
    targetX := monL + ((monR - monL - gw) // 2)
    OSD_Gui.Show("x" . targetX . " y16 NoActivate")

    SetTimer(HideOSD, -1300)
}

SwitchWorkspace(idx) {
    global CurrentWorkspaceIdx, LastSwitchedTick
    CurrentWorkspaceIdx := idx
    LastSwitchedTick := A_TickCount
    Komorebic("focus-workspace " . idx)
    ShowWorkspaceOSD(idx + 1)
    ActivateWorkspaceWindows(idx)
    SetTimer(CheckAndAutoSpawn, -350)
}

; Workspace application mapping (0:web, 1:code, 2:term, 3:gaming, 4:discord, 5:spotify)
WorkspaceAppMap := [
    ["chrome.exe", "msedge.exe", "firefox.exe", "Notepad.exe"],
    ["Antigravity.exe", "Code.exe", "codex.exe", "opencode.exe", "Paseo.exe"],
    ["WindowsTerminal.exe", "pwsh.exe", "powershell.exe", "cmd.exe"],
    ["Battle.net.exe", "steam.exe", "wow.exe", "WowClassic.exe"],
    ["Discord.exe"],
    ["Spotify.exe"]
]

LastActiveHwnd := 0
LastSwitchedTick := 0

GetWorkspaceForWindow(hwnd) {
    global WorkspaceAppMap
    try {
        if (!hwnd || !WinExist("ahk_id " . hwnd))
            return -1

        proc := WinGetProcessName("ahk_id " . hwnd)
        title := WinGetTitle("ahk_id " . hwnd)
        cls := WinGetClass("ahk_id " . hwnd)

        ; Skip Windows system UI, shells, overlays, Quake, OSD, Cheatsheet, Flow Launcher
        if (cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd" || cls == "Windows.UI.Core.CoreWindow" || cls == "TopLevelWindowForOverflowXamlIsland" || cls == "XamlExplorerHostIslandWindow")
            return -1
        if (InStr(proc, "Flow.Launcher") || InStr(title, "_quake") || InStr(title, "Quake Terminal") || InStr(title, "VibeOSD") || InStr(title, "VibeWorkspaceOSD") || InStr(title, "VibeSetup Cheatsheet") || InStr(proc, "iCloud") || InStr(proc, "Apple") || InStr(title, "iCloud"))
            return -1

        ; Priority check for code workspace (VS Code, Antigravity, Codex, OpenCode, Paseo)
        if (InStr(title, "Visual Studio Code") || InStr(title, "Paseo") || InStr(title, "OpenCode") || InStr(proc, "Code") || InStr(proc, "Antigravity") || InStr(proc, "codex") || InStr(proc, "opencode"))
            return 1

        for idx, appList in WorkspaceAppMap {
            wsIdx := idx - 1
            for appExe in appList {
                if (proc = appExe) {
                    if (wsIdx == 2 && InStr(title, "Paseo"))
                        return 1
                    return wsIdx
                }
            }
        }
    }
    return -1
}

; Automatically sync Komorebi workspace when active window changes (Alt+Tab, link click, or taskbar)
SyncWorkspaceWithActiveWindow() {
    global CurrentWorkspaceIdx, LastActiveHwnd, LastSwitchedTick
    try {
        hwnd := WinExist("A")
        if (!hwnd || hwnd == LastActiveHwnd)
            return

        LastActiveHwnd := hwnd

        ; Ignore switches within 350ms of an explicit SwitchWorkspace keypress
        if (A_TickCount - LastSwitchedTick < 350)
            return

        targetWs := GetWorkspaceForWindow(hwnd)
        if (targetWs >= 0 && targetWs != CurrentWorkspaceIdx) {
            CurrentWorkspaceIdx := targetWs
            LastSwitchedTick := A_TickCount
            if (WinGetMinMax("ahk_id " . hwnd) == -1)
                WinRestore("ahk_id " . hwnd)
            ; Switch view without re-inserting or re-stacking window containers
            Komorebic("focus-workspace " . targetWs)
        }
    }
}
SetTimer(SyncWorkspaceWithActiveWindow, 100)

; Win32 Shell Hook: Event-driven 0ms window activation handling
try {
    DllCall("RegisterShellHookWindow", "Ptr", A_ScriptHwnd)
    ShellHookMsg := DllCall("RegisterWindowMessage", "Str", "SHELLHOOK")
    OnMessage(ShellHookMsg, ShellEventWatcher)
}

ShellEventWatcher(wParam, lParam, msg, hwnd) {
    if (wParam == 4 || wParam == 0x8004) { ; HSHELL_WINDOWACTIVATED / HSHELL_RUDEAPPACTIVATED
        SyncWorkspaceWithActiveWindow()
    }
}

; Auto-Restore & Auto-Focus on Workspace Switch
ActivateWorkspaceWindows(idx) {
    global WorkspaceAppMap, HUD_Gui
    quakeHwnd := GetQuakeHwnd()
    hudHwnd := (HUD_Gui != "") ? HUD_Gui.Hwnd : 0

    ; Priority title match for workspace 1 (code)
    if (idx == 1) {
        for hwnd in WinGetList() {
            try {
                if (hwnd == quakeHwnd || hwnd == hudHwnd)
                    continue
                t := WinGetTitle("ahk_id " . hwnd)
                if (InStr(t, "Paseo") || InStr(t, "OpenCode") || InStr(t, "Visual Studio Code")) {
                    if (WinGetMinMax("ahk_id " . hwnd) == -1)
                        WinRestore("ahk_id " . hwnd)
                    WinActivate("ahk_id " . hwnd)
                    return
                }
            }
        }
    }

    appList := (idx >= 0 && idx < WorkspaceAppMap.Length) ? WorkspaceAppMap[idx + 1] : []
    activated := false

    for appExe in appList {
        for hwnd in WinGetList("ahk_exe " . appExe) {
            try {
                if (hwnd == quakeHwnd || hwnd == hudHwnd)
                    continue

                t := WinGetTitle("ahk_id " . hwnd)
                if (InStr(t, "_quake") || InStr(t, "Quake Terminal"))
                    continue

                ; Skip Paseo when on term workspace (Paseo routes to code)
                if (idx == 2 && InStr(t, "Paseo"))
                    continue

                ; Unminimize if minimized
                if (WinGetMinMax("ahk_id " . hwnd) == -1)
                    WinRestore("ahk_id " . hwnd)

                if (!activated) {
                    WinActivate("ahk_id " . hwnd)
                    activated := true
                }
            }
        }
    }
}

; Debounced auto-spawn (fires 350ms after settling on a workspace)
CheckAndAutoSpawn() {
    global CurrentWorkspaceIdx
    if (CurrentWorkspaceIdx == 2) { ; term
        hasTerminal := false
        quakeHwnd := GetQuakeHwnd()

        for hwnd in WinGetList("ahk_exe WindowsTerminal.exe") {
            try {
                if (hwnd == quakeHwnd)
                    continue
                t := WinGetTitle("ahk_id " . hwnd)
                if (InStr(t, "_quake") || InStr(t, "Quake Terminal") || InStr(t, "Paseo"))
                    continue
                hasTerminal := true
                break
            }
        }
        if (!hasTerminal) {
            for exe in ["pwsh.exe", "powershell.exe", "cmd.exe"] {
                if WinExist("ahk_exe " . exe) {
                    hasTerminal := true
                    break
                }
            }
        }
        if (!hasTerminal) {
            Run("wt.exe -w new")
        }
    }
}

CycleWorkspace(direction) {
    global CurrentWorkspaceIdx, WorkspaceNames
    numWorkspaces := WorkspaceNames.Length
    CurrentWorkspaceIdx := Mod(CurrentWorkspaceIdx + direction + numWorkspaces, numWorkspaces)
    SwitchWorkspace(CurrentWorkspaceIdx)
}

MoveToWorkspace(idx) {
    Komorebic("move-to-workspace " . idx)
    ShowWorkspaceOSD(idx + 1)
}

ToggleMaximize() {
    Komorebic("toggle-maximize")
    ShowOSD("  [Window: Maximize Toggled]  ", -900)
}

ToggleMonocle() {
    Komorebic("toggle-monocle")
    ShowOSD("  [Window: Monocle Toggled]  ", -900)
}

; =====================================================================
; Cheatsheet HUD Modal (Catppuccin Mocha Floating Overlay)
; =====================================================================
HUD_Gui := ""

ToggleHUD(*) {
    global HUD_Gui
    if (HUD_Gui != "" && WinExist("ahk_id " . HUD_Gui.Hwnd)) {
        HUD_Gui.Destroy()
        HUD_Gui := ""
        return
    }

    HUD_Gui := Gui("+AlwaysOnTop -Caption +ToolWindow +Border", "VibeSetup Cheatsheet")
    HUD_Gui.BackColor := "1e1e2e"
    HUD_Gui.MarginX := 24
    HUD_Gui.MarginY := 18

    ; Header
    HUD_Gui.SetFont("s13 bold c89b4fa", "Cascadia Code")
    HUD_Gui.Add("Text", "w700 Center", "⚡ Sovereign AI Mesh & Desktop Cheat Sheet")
    HUD_Gui.SetFont("s9 c6c7086", "Cascadia Code")
    HUD_Gui.Add("Text", "w700 Center", "Press Win + < , Win + \ , or Escape to close`n")

    ; Columns - Row 1
    HUD_Gui.SetFont("s10 bold cfab387", "Cascadia Code")
    HUD_Gui.Add("Text", "w340 Section", "🚀 WORKSPACES & NAVIGATION")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "Win + 1..6        Switch to Desktop 1-6`nWin + Ctrl + Arr  Cycle Desktop Left/Right`nWin + Wheel       Cycle Desktop Left/Right`nWin + Shift + 1..6 Move window to Desktop`nWin + Arrows      Navigate window focus`nWin + Shift + Arr Move window direction`nWin + Shift + Ret Promote to master")

    HUD_Gui.SetFont("s10 bold ca6e3a1", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w340", "🪟 WINDOWS & LAYOUT")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "Win + M / Win + F Toggle Maximize (Full)`nWin + Shift + M   Toggle Monocle mode`nWin + V           Toggle Floating window`nWin + C           Close active window`nWin + Shift + R   Retile all windows`nWin + P           Pause/Resume tiling")

    ; Columns - Row 2
    HUD_Gui.SetFont("s10 bold cf9e2af", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w340", "📐 HOW TO EXPAND & SPLIT")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "Win + Alt + Left  Expand Left (75% / 25%)`nWin + Alt + Right Expand Right (75% / 25%)`nWin + Alt + Up    Equal split (50% / 50%)`nWin + Alt + Down  Two-thirds (67% / 33%)`nMouse Drag Border Click & drag tile gap`nWin + = / -       Fine resize horizontal")

    HUD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w340", "💻 APPS & SYSTEM")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "Win + Q           Launch Terminal (wt)`nAlt + Space       Quake Dropdown Terminal`nWin + Space       App Search (Flow)`nWin + < or \      Toggle this HUD`nWin + O           Reload Config")

    ; Row 3 - Middle Bottom
    HUD_Gui.SetFont("s10 bold cf38ba8", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w700 Center", "`n🎧 AUDIO & MIXER")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w700 Center", "Win + A: EarTrumpet mixer flyout    •    Win + Ctrl + A: Toggle Headphones/Speakers")

    ; One model guide, in the same HUD as the desktop shortcuts.
    HUD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w340", "`n⚡ LOCAL & SUBSCRIPTION MODELS")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "vibe-fast          Qwen3 14B (local)`ngpt-sol-developer  Sol Medium (subscription)`ngpt-sol-architect  Sol High (subscription)`nLocal Qwen: 24,576-token context")

    HUD_Gui.SetFont("s10 bold ccba6f7", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w340", "`n🌐 CLOUD & RESEARCH MODELS")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w340", "gemini-developer   Gemini Flash (OpenRouter)`ngemini-architect   Gemini Argon (OpenRouter)`nvibe-research      Sonar native web search`nResearch fallback: Tavily basic → Sol High")

    HUD_Gui.SetFont("s9 cA6ADC8", "Cascadia Code")
    HUD_Gui.Add("Text", "xs w700 Center", "`nDefault: Qwen → Sol Medium → Gemini Flash → Gemini Argon`nminiwin gateway: 100.96.121.73:4000 • Mac is a client • OpenRouter cap: $15/month`nCoding: codex -p developer / codex -p architect • Research: vibe-research <topic>")

    HUD_Gui.OnEvent("Escape", (*) => ToggleHUD())
    HUD_Gui.Show("Center AutoSize")
}

; =====================================================================
; Application & Window Operations (Hyprland Defaults)
; =====================================================================
$#c::Komorebic("close")
$#v::Komorebic("toggle-float")
$#m::ToggleMaximize()
$#f::ToggleMaximize()
$#+m::ToggleMonocle()
$#+r::Komorebic("retile")
$#p::Komorebic("toggle-pause")

; Launch Terminal (Hyprland default: Super+Q)
$#q::Run("wt.exe -w new")

; AutoHotkey owns Super+Space; Flow's native registration fails on this Windows build.
$#Space::{
    flowExe := EnvGet("LOCALAPPDATA") . "\FlowLauncher\Flow.Launcher.exe"
    if FileExist(flowExe)
        Run(flowExe)
}

; =====================================================================
; Dropdown Quick Terminal (Alt+Space Quake Terminal)
; =====================================================================
GetQuakeHwnd() {
    if (hwnd := WinExist("Quake Terminal ahk_class CASCADIA_HOSTING_WINDOW_CLASS"))
        return hwnd
    if (hwnd := WinExist("_quake ahk_class CASCADIA_HOSTING_WINDOW_CLASS"))
        return hwnd

    ; Fallback: find by Cascadia window geometry (avoiding single-letter variable collisions)
    for candidateHwnd in WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS") {
        try {
            WinGetPos(&winX, &winY, &winW, &winH, "ahk_id " . candidateHwnd)
            if ((winY >= -10 && winY <= 20) || (winY == -32000 && winW > 200))
                return candidateHwnd
        }
    }
    return 0
}

ToggleQuake() {
    quakeHwnd := GetQuakeHwnd()
    if (!quakeHwnd || !WinExist("ahk_id " . quakeHwnd)) {
        Run('wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle')
        if WinWait("ahk_class CASCADIA_HOSTING_WINDOW_CLASS",, 2) {
            try {
                spawnedHwnd := WinExist("ahk_class CASCADIA_HOSTING_WINDOW_CLASS")
                WinSetAlwaysOnTop(1, "ahk_id " . spawnedHwnd)
                WinActivate("ahk_id " . spawnedHwnd)
            }
        }
        return
    }

    try {
        if (WinActive("ahk_id " . quakeHwnd)) {
            WinMinimize("ahk_id " . quakeHwnd)
        } else {
            WinSetAlwaysOnTop(1, "ahk_id " . quakeHwnd)
            WinRestore("ahk_id " . quakeHwnd)
            WinActivate("ahk_id " . quakeHwnd)
        }
    } catch {
        Run('wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle')
    }
}

$!Space::ToggleQuake()

; Cheatsheet & Keybinds HUD (Norwegian < / \ and US \)
$#SC056::ToggleHUD()
$#vkE2::ToggleHUD()
$#SC00C::ToggleHUD()
$#vkDB::ToggleHUD()
$#SC02B::ToggleHUD()
$#\::ToggleHUD()
$#<::ToggleHUD()

; =====================================================================
; Audio Controls (EarTrumpet + Device Toggle)
; =====================================================================
; Win + A: EarTrumpet per-app volume mixer flyout
$#a::RunHidden('"C:\Scripts\vibe-audio.exe" toggle-flyout')

; Win + Ctrl + A: Toggle audio playback device (Headphones / Speakers)
$#^a::RunHidden('"C:\Scripts\vibe-audio.exe" toggle-sink')

; =====================================================================
; Window Navigation (Hyprland Arrow Defaults)
; =====================================================================
$#Left::Komorebic("focus left")
$#Down::Komorebic("focus down")
$#Up::Komorebic("focus up")
$#Right::Komorebic("focus right")

$#+Left::Komorebic("move left")
$#+Down::Komorebic("move down")
$#+Up::Komorebic("move up")
$#+Right::Komorebic("move right")
$#+Enter::Komorebic("promote")

; =====================================================================
; Container Resize & Split Ratios
; =====================================================================
SetSplitRatio(col1, col2, desc) {
    Komorebic("layout-ratios -c " . col1 . " " . col2)
    ShowOSD("  [Split: " . desc . "]  ", -1000)
}

; Quick split presets (Win + Alt + Arrows)
; Win + Alt + Left:  75% / 25% (Left wide, Right narrow)
$#!Left::SetSplitRatio("0.75", "0.25", "75% / 25%")
; Win + Alt + Right: 25% / 75% (Left narrow, Right wide)
$#!Right::SetSplitRatio("0.25", "0.75", "25% / 75%")
; Win + Alt + Up:    50% / 50% (Equal split)
$#!Up::SetSplitRatio("0.5", "0.5", "50% / 50%")
; Win + Alt + Down:  67% / 33% (Two-thirds / One-third golden ratio)
$#!Down::SetSplitRatio("0.67", "0.33", "67% / 33%")

; Smooth axis resizing (Win + = / -)
$#=::Komorebic("resize-axis horizontal increase")
$#-::Komorebic("resize-axis horizontal decrease")
$#+=::Komorebic("resize-axis vertical increase")
$#+-::Komorebic("resize-axis vertical decrease")

; =====================================================================
; Workspaces Navigation (Workspaces 1..6)
; 1: web, 2: code, 3: term, 4: gaming, 5: discord, 6: spotify
; =====================================================================
$#1::SwitchWorkspace(0)
$#2::SwitchWorkspace(1)
$#3::SwitchWorkspace(2)
$#4::SwitchWorkspace(3)
$#5::SwitchWorkspace(4)
$#6::SwitchWorkspace(5)

$#+1::MoveToWorkspace(0)
$#+2::MoveToWorkspace(1)
$#+3::MoveToWorkspace(2)
$#+4::MoveToWorkspace(3)
$#+5::MoveToWorkspace(4)
$#+6::MoveToWorkspace(5)

; Cycle Workspaces Left / Right with Wraparound (1 <-> 6)
; Mouse: Win + Scroll Wheel
$#WheelDown::CycleWorkspace(1)
$#WheelUp::CycleWorkspace(-1)

; Keyboard: Win + Ctrl + Left / Right
$#^Right::CycleWorkspace(1)
$#^Left::CycleWorkspace(-1)

; PageDown / PageUp
$#PgDn::CycleWorkspace(1)
$#PgUp::CycleWorkspace(-1)

; =====================================================================
; Management / Reload
; =====================================================================
$#o::Reload()
$#+o::RunHidden('schtasks /run /tn "VibeSetup-Launch-WM"')
