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

; Self-heal live Win32 ForegroundLockTimeout = 0 (SPI_SETFOREGROUNDLOCKTIMEOUT = 0x2001, SPIF_UPDATEINIFILE | SPIF_SENDCHANGE = 3).
; Windows feature updates reset HKCU\Control Panel\Desktop\ForegroundLockTimeout to 200000ms, causing komorebi.exe AllowSetForegroundWindow to fail.
try {
    DllCall("SystemParametersInfo", "UInt", 0x2001, "UInt", 0, "Ptr", 0, "UInt", 3)
}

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
    static exePath := FileExist("C:\Program Files\komorebi\bin\komorebic.exe")
        ? '"C:\Program Files\komorebi\bin\komorebic.exe"'
        : "komorebic.exe"
    if (!ProcessExist("komorebi.exe"))
        EnsureKomorebiRunning(false)
    try {
        Run(exePath . " " . args,, "Hide")
    }
}

LogDesktopStartup(msg) {
    try {
        logDir := EnvGet("USERPROFILE") . "\.config\vibesetup"
        if (!DirExist(logDir))
            DirCreate(logDir)
        stamp := FormatTime(, "dd.MM.yyyy HH:mm:ss")
        FileAppend(stamp . " [AHK] " . msg . "`n", logDir . "\desktop-startup.log", "UTF-8-RAW")
    }
}

EnsureCompanionDaemons() {
    try {
        if (!ProcessExist("yasb.exe")) {
            yasbExe := EnvGet("USERPROFILE") . "\scoop\apps\yasb\current\yasb.exe"
            if (FileExist(yasbExe))
                Run('"' . yasbExe . '"',, "Hide")
        }
        if (!ProcessExist("Flow.Launcher.exe")) {
            flowExe := EnvGet("LOCALAPPDATA") . "\FlowLauncher\Flow.Launcher.exe"
            if (FileExist(flowExe))
                Run('"' . flowExe . '"',, "Hide")
        }
    }
}

KomorebiApiReady() {
    static cliPath := FileExist("C:\Program Files\komorebi\bin\komorebic.exe")
        ? '"C:\Program Files\komorebi\bin\komorebic.exe"'
        : "komorebic.exe"
    try {
        return RunWait(cliPath . " query focused-workspace-index",, "Hide") == 0
    } catch {
        return false
    }
}

RestoreManagedWindows() {
    restoreScript := EnvGet("USERPROFILE") . "\.config\komorebi\restore_all.ps1"
    if (FileExist(restoreScript))
        RunHidden('powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' . restoreScript . '"')
}

EnsureKomorebiRunning(isManual := false) {
    static inProgress := false
    if (inProgress)
        return false
    inProgress := true
    fgGui := ""
    prevHwnd := 0
    try {
        if (ProcessExist("komorebi.exe") && KomorebiApiReady())
            return true

        if (!ProcessExist("komorebi.exe")) {
            sockPath := EnvGet("LOCALAPPDATA") . "\komorebi\komorebi.sock"
            if (FileExist(sockPath)) {
                try FileDelete(sockPath)
            }
        }

        komoExe := FileExist("C:\Program Files\komorebi\bin\komorebi.exe")
            ? "C:\Program Files\komorebi\bin\komorebi.exe"
            : "komorebi.exe"
        komoCfg := EnvGet("USERPROFILE") . "\.config\komorebi\komorebi.json"
        komoPid := 0
        spiOk := 0
        asfwAnyOk := 0
        asfwPidOk := 0

        if (!ProcessExist("komorebi.exe")) {
            prevHwnd := WinExist("A")
            fgGui := Gui("+ToolWindow -Caption +AlwaysOnTop", "VibeKomorebiBootstrap")
            fgGui.Show("x0 y0 w1 h1")
            try WinSetTransparent(1, "ahk_id " . fgGui.Hwnd)
            try WinActivate("ahk_id " . fgGui.Hwnd)
            WinWaitActive("ahk_id " . fgGui.Hwnd,, 0.35)

            spiOk := DllCall("user32\SystemParametersInfo", "UInt", 0x2001, "UInt", 0, "Ptr", 0, "UInt", 3, "Int")
            asfwAnyOk := DllCall("user32\AllowSetForegroundWindow", "UInt", 0xFFFFFFFF, "Int")
            Run('"' . komoExe . '" --clean-state --log-level error --config "' . komoCfg . '"',, "Hide", &komoPid)
            if (komoPid)
                asfwPidOk := DllCall("user32\AllowSetForegroundWindow", "UInt", komoPid, "Int")
            DllCall("user32\AllowSetForegroundWindow", "UInt", 0xFFFFFFFF, "Int")
            Sleep(350)
            LogDesktopStartup("AHK launched komorebi.exe (pid=" . komoPid . ", spi=" . spiOk . ", asfwAny=" . asfwAnyOk . ", asfwPid=" . asfwPidOk . ", manual=" . (isManual ? 1 : 0) . ")")

            try fgGui.Destroy()
            fgGui := ""
            if (prevHwnd && WinExist("ahk_id " . prevHwnd)) {
                try WinActivate("ahk_id " . prevHwnd)
            }
            prevHwnd := 0
        }

        ready := false
        Loop 8 {
            if (KomorebiApiReady()) {
                ready := true
                break
            }
            if (!komoPid && !ProcessExist("komorebi.exe"))
                break
            if (komoPid && !ProcessExist(komoPid) && !ProcessExist("komorebi.exe"))
                break
            Sleep(250)
        }

        if (ready) {
            LogDesktopStartup("Komorebi control API ready via AHK foreground handoff")
            EnsureCompanionDaemons()
            RestoreManagedWindows()
            if (isManual)
                ShowOSD("  [Komorebi: Started]  ", -1200)
            return true
        }

        LogDesktopStartup("AHK komorebi.exe launch did not become ready (pid=" . komoPid . ")")
        if (isManual)
            ShowOSD("  [Komorebi: Start failed - check desktop-startup.log]  ", -2500)
        return false
    } finally {
        if (fgGui != "") {
            try fgGui.Destroy()
        }
        if (prevHwnd && WinExist("ahk_id " . prevHwnd)) {
            try WinActivate("ahk_id " . prevHwnd)
        }
        inProgress := false
    }
}

LaunchOrRecoverWM() {
    EnsureCompanionDaemons()
    if (!ProcessExist("komorebi.exe") || !KomorebiApiReady()) {
        EnsureKomorebiRunning(true)
        return
    }
    RestoreManagedWindows()
    ShowOSD("  [WM Stack: Healthy & Retiled]  ", -1200)
}

BootstrapKomorebiOnStartup() {
    static attempt := 0
    static delays := [2000, 4000, 8000, 15000]
    if (ProcessExist("komorebi.exe") && KomorebiApiReady())
        return
    if (EnsureKomorebiRunning(false))
        return
    if (attempt < delays.Length) {
        attempt += 1
        SetTimer(BootstrapKomorebiOnStartup, -delays[attempt])
    }
}
SetTimer(BootstrapKomorebiOnStartup, -800)
OnMessage(0x8002, (*) => EnsureKomorebiRunning(false))

; =====================================================================
; OSD Feedback (Transient Waybar-style indicator)
; =====================================================================
WorkspaceNames := ["1:web", "2:code", "3:term", "4:gaming", "5:discord", "6:HiFi"]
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

WorkspaceAppMap := [
    ["chrome.exe", "msedge.exe", "firefox.exe"],
    ["Antigravity.exe", "Code.exe", "codex.exe", "opencode.exe", "Paseo.exe"],
    ["WindowsTerminal.exe", "pwsh.exe", "powershell.exe", "cmd.exe"],
    ["Battle.net.exe", "steam.exe", "wow.exe", "WowClassic.exe"],
    ["Discord.exe"],
    ["Spotify.exe", "WindowsTerminal.exe", "cava.exe"]
]

AlignChromiumSwapchain(parentHwnd) {
    try {
        if (WinGetClass("ahk_id " . parentHwnd) != "Chrome_WidgetWin_1")
            return

        childHwnd := DllCall("user32\FindWindowEx", "Ptr", parentHwnd, "Ptr", 0, "Str", "Intermediate D3D Window", "Ptr", 0, "Ptr")
        if (!childHwnd)
            return

        clientRect := Buffer(16, 0)
        if !DllCall("user32\GetClientRect", "Ptr", parentHwnd, "Ptr", clientRect)
            return
        cWidth := NumGet(clientRect, 8, "Int")
        cHeight := NumGet(clientRect, 12, "Int")
        if (cWidth <= 0 || cHeight <= 0)
            return

        childRect := Buffer(16, 0)
        if !DllCall("user32\GetWindowRect", "Ptr", childHwnd, "Ptr", childRect)
            return
        parentPt := Buffer(8, 0)
        DllCall("user32\ClientToScreen", "Ptr", parentHwnd, "Ptr", parentPt)
        pScreenX := NumGet(parentPt, 0, "Int")
        pScreenY := NumGet(parentPt, 4, "Int")

        cScreenX := NumGet(childRect, 0, "Int")
        cScreenY := NumGet(childRect, 4, "Int")

        relX := cScreenX - pScreenX
        relY := cScreenY - pScreenY
        if (relX != 0 || relY != 0) {
            ; SWP_NOZORDER (4) | SWP_NOACTIVATE (16) | SWP_SHOWWINDOW (64) = 84
            DllCall("user32\SetWindowPos", "Ptr", childHwnd, "Ptr", 0, "Int", 0, "Int", 0, "Int", cWidth, "Int", cHeight, "UInt", 84)
        }
    }
}

UncloakAndRepaint(hwnd) {
    try {
        ; 0x0181 = RDW_INVALIDATE (0x0001) | RDW_ALLCHILDREN (0x0080) | RDW_UPDATENOW (0x0100)
        ; Excludes RDW_FRAME (0x0400) and RDW_ERASE (0x0004) to avoid triggering non-client title bar frame recomputation
        DllCall("user32\RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x0181)
        AlignChromiumSwapchain(hwnd)
    }
}

IsWindowCloaked(hwnd) {
    try {
        cloaked := Buffer(4, 0)
        DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", hwnd, "UInt", 14, "Ptr", cloaked, "UInt", 4)
        return NumGet(cloaked, 0, "Int") != 0
    }
    return false
}

ActivateWorkspaceWindows(idx) {
    global WorkspaceAppMap, HUD_Gui
    quakeHwnd := GetQuakeHwnd()
    hudHwnd := (HUD_Gui != "") ? HUD_Gui.Hwnd : 0
    appList := (idx >= 0 && idx < WorkspaceAppMap.Length) ? WorkspaceAppMap[idx + 1] : []
    activated := false

    for appExe in appList {
        for hwnd in WinGetList("ahk_exe " . appExe) {
            try {
                if (hwnd == quakeHwnd || hwnd == hudHwnd)
                    continue
                if ((WinGetStyle("ahk_id " . hwnd) & 0x10000000) == 0)
                    continue
                t := WinGetTitle("ahk_id " . hwnd)
                if (t == "" || InStr(t, "GDI+ Window") || InStr(t, "_quake") || InStr(t, "Quake Terminal"))
                    continue
                if (appExe == "WindowsTerminal.exe") {
                    isCava := (InStr(t, "Cyberdeck Cava") || InStr(t, "cava"))
                    if (idx == 5 && !isCava)
                        continue
                    if (idx != 5 && isCava)
                        continue
                }
                if (WinGetMinMax("ahk_id " . hwnd) == -1)
                    WinRestore("ahk_id " . hwnd)
                UncloakAndRepaint(hwnd)
                if (!activated) {
                    WinActivate("ahk_id " . hwnd)
                    activated := true
                }
            }
        }
    }
}

SwitchWorkspace(idx) {
    global CurrentWorkspaceIdx, LastSwitchedTick
    CurrentWorkspaceIdx := idx
    LastSwitchedTick := A_TickCount
    Komorebic("focus-workspace " . idx)
    ShowWorkspaceOSD(idx + 1)
    SetTimer(() => ActivateWorkspaceWindows(idx), -60)
}

LastActiveHwnd := 0
LastSwitchedTick := 0
GamingCompanionPendingHwnd := 0
GamingCompanionPendingSince := 0
GamingCompanionHandledHwnd := 0
GamingCompanionWowCache := false
GamingCompanionWowCheckedTick := 0
GamingCompanionHookCallback := 0
GamingCompanionWinEventHook := 0

IsGamingCompanionProcess(hwnd) {
    try {
        proc := WinGetProcessName("ahk_id " . hwnd)
        return (proc = "chrome.exe" || proc = "Discord.exe" || proc = "Spotify.exe")
    } catch {
        return false
    }
}

IsWowRunning() {
    global GamingCompanionWowCache, GamingCompanionWowCheckedTick
    now := A_TickCount
    if (GamingCompanionWowCheckedTick != 0 && now >= GamingCompanionWowCheckedTick && (now - GamingCompanionWowCheckedTick) < 2000)
        return GamingCompanionWowCache
    GamingCompanionWowCache := (ProcessExist("Wow.exe") || ProcessExist("WowClassic.exe")) ? true : false
    GamingCompanionWowCheckedTick := now
    return GamingCompanionWowCache
}

; Let workspace activation settle before requesting komorebi-native maximization.
; Never issue window commands against the game or other applications.
MaximizeGamingCompanion() {
    global LastSwitchedTick, GamingCompanionPendingHwnd, GamingCompanionPendingSince, GamingCompanionHandledHwnd, GamingCompanionWinEventHook
    try {
        hwnd := WinExist("A")
        if (!hwnd) {
            GamingCompanionPendingHwnd := 0
            GamingCompanionHandledHwnd := 0
            return
        }
        ; Short-circuit before any process-table scan: skip handled windows and non-companion apps.
        if (hwnd == GamingCompanionHandledHwnd)
            return
        if (!IsGamingCompanionProcess(hwnd)) {
            GamingCompanionPendingHwnd := 0
            GamingCompanionHandledHwnd := 0
            return
        }
        if (hwnd != GamingCompanionPendingHwnd) {
            GamingCompanionPendingHwnd := hwnd
            GamingCompanionPendingSince := A_TickCount
            GamingCompanionHandledHwnd := 0
        }
        now := A_TickCount
        waitPending := (now >= GamingCompanionPendingSince) ? (600 - (now - GamingCompanionPendingSince)) : 0
        waitSwitch := (LastSwitchedTick > 0 && now >= LastSwitchedTick) ? (600 - (now - LastSwitchedTick)) : 0
        waitMs := Max(waitPending, waitSwitch)
        if (waitMs > 0) {
            if (GamingCompanionWinEventHook)
                SetTimer(MaximizeGamingCompanion, -waitMs)
            return
        }
        if (WinGetMinMax("ahk_id " . hwnd) != 0 || !WinActive("ahk_id " . hwnd))
            return
        if (!IsWowRunning())
            return
        GamingCompanionHandledHwnd := hwnd
        ; Unlike WinMaximize, this keeps komorebi's own maximize state in sync.
        exitCode := RunWait("komorebic.exe toggle-maximize",, "Hide")
        if (exitCode != 0)
            ShowOSD("Gaming app maximize failed; check komorebi", -2000)
    } catch {
        ShowOSD("Gaming app maximize unavailable", -2000)
    }
}

OnForegroundWindowChanged(hWinEventHook, event, hwnd, idObject, idChild, idEventThread, dwmsEventTime) {
    global GamingCompanionPendingHwnd, GamingCompanionPendingSince, GamingCompanionHandledHwnd
    if (idObject != 0 || idChild != 0)
        return
    if (!hwnd) {
        SetTimer(MaximizeGamingCompanion, 0)
        GamingCompanionPendingHwnd := 0
        GamingCompanionHandledHwnd := 0
        return
    }
    if (hwnd == GamingCompanionHandledHwnd)
        return
    if (!IsGamingCompanionProcess(hwnd)) {
        SetTimer(MaximizeGamingCompanion, 0)
        GamingCompanionPendingHwnd := 0
        GamingCompanionHandledHwnd := 0
        return
    }
    GamingCompanionPendingHwnd := hwnd
    GamingCompanionPendingSince := A_TickCount
    GamingCompanionHandledHwnd := 0
    SetTimer(MaximizeGamingCompanion, -600)
}

CleanupGamingCompanionHook(*) {
    global GamingCompanionWinEventHook, GamingCompanionHookCallback
    if (GamingCompanionWinEventHook) {
        DllCall("user32\UnhookWinEvent", "Ptr", GamingCompanionWinEventHook)
        GamingCompanionWinEventHook := 0
    }
    if (GamingCompanionHookCallback) {
        CallbackFree(GamingCompanionHookCallback)
        GamingCompanionHookCallback := 0
    }
}

try {
    GamingCompanionHookCallback := CallbackCreate(OnForegroundWindowChanged, "", 7)
    ; EVENT_SYSTEM_FOREGROUND (0x0003), WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS (0x0002)
    GamingCompanionWinEventHook := DllCall(
        "user32\SetWinEventHook",
        "UInt", 0x0003,
        "UInt", 0x0003,
        "Ptr", 0,
        "Ptr", GamingCompanionHookCallback,
        "UInt", 0,
        "UInt", 0,
        "UInt", 0x0002,
        "Ptr"
    )
    if (GamingCompanionWinEventHook) {
        OnExit(CleanupGamingCompanionHook)
    } else {
        CleanupGamingCompanionHook()
        SetTimer(MaximizeGamingCompanion, 1000)
    }
} catch {
    CleanupGamingCompanionHook()
    SetTimer(MaximizeGamingCompanion, 1000)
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

RetileWorkspace() {
    ShowOSD("  [Workspace: Retiled]  ", -900)
    try {
        if (hwnd := WinExist("A"))
            UncloakAndRepaint(hwnd)
        for hwnd in WinGetList("ahk_class Chrome_WidgetWin_1") {
            if (WinGetMinMax("ahk_id " . hwnd) != -1)
                AlignChromiumSwapchain(hwnd)
        }
    }
    Komorebic("enforce-workspace-rules")
    Komorebic("retile")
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
$#+r::RetileWorkspace()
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

    ; Fallback: find by Cascadia window geometry (excluding Cyberdeck Cava)
    for candidateHwnd in WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS") {
        try {
            candTitle := WinGetTitle("ahk_id " . candidateHwnd)
            if (InStr(candTitle, "Cyberdeck Cava") || InStr(candTitle, "cava"))
                continue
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

; =====================================================================
; One-Key "OLED Music Deck" (Alt+D -> Workspace 6: Top Spotify 65% + Bottom Cava 35%)
; =====================================================================
SettleMusicDeck() {
    Komorebic("enforce-workspace-rules")
    Komorebic("focus-workspace 5")
    ActivateWorkspaceWindows(5)
    Komorebic("layout-ratios -r 0.65 0.35")
    Komorebic("retile")
}

RunVibeDeckSettle() {
    RunHidden('pwsh.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Scripts\vibe-deck.ps1" -SettleOnly')
}

LaunchMusicDeck(*) {
    ShowOSD("  [🎧 OLED Music Deck: Spotify 65% + Cava 35%]  ", -1800)
    Komorebic("workspace-layout 0 5 horizontal-stack")
    SwitchWorkspace(5)
    Sleep(100)

    try {
        ProcessClose("cava.exe")
        for hwnd in WinGetList("ahk_class CASCADIA_HOSTING_WINDOW_CLASS") {
            t := WinGetTitle("ahk_id " . hwnd)
            if (InStr(t, "Cyberdeck Cava") || InStr(t, "cava")) {
                WinClose("ahk_id " . hwnd)
                if IsWindowCloaked(hwnd) {
                    cavaPid := WinGetPID("ahk_id " . hwnd)
                    if (cavaPid)
                        ProcessClose(cavaPid)
                }
            }
        }
        for sHwnd in WinGetList("ahk_exe Spotify.exe") {
            if ((WinGetStyle("ahk_id " . sHwnd) & 0x10000000) == 0)
                continue
            UncloakAndRepaint(sHwnd)
            if (WinGetMinMax("ahk_id " . sHwnd) == -1)
                WinRestore("ahk_id " . sHwnd)
            if IsWindowCloaked(sHwnd) {
                while ProcessExist("Spotify.exe")
                    ProcessClose("Spotify.exe")
                Sleep(250)
                break
            }
        }
    }

    spotifyExe := EnvGet("USERPROFILE") . "\scoop\apps\spotify\current\Spotify.exe"
    if !FileExist(spotifyExe)
        spotifyExe := EnvGet("APPDATA") . "\Spotify\Spotify.exe"

    playlistUri := "spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO"
    if FileExist(spotifyExe) {
        Run('"' . spotifyExe . '" --uri=' . playlistUri)
    } else {
        Run(playlistUri)
    }

    cavaExe := EnvGet("USERPROFILE") . "\scoop\shims\cava.exe"
    if FileExist(cavaExe) {
        Run('wt.exe -w new --title "Cyberdeck Cava" -p "Cava"')
    }

    SetTimer(SettleMusicDeck, -700)
    SetTimer(RunVibeDeckSettle, -1100)
    SetTimer(SettleMusicDeck, -1600)
}

$!d::LaunchMusicDeck()
$!SC020::LaunchMusicDeck()
OnMessage(0x8001, (*) => LaunchMusicDeck())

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
; 1: web, 2: code, 3: term, 4: gaming, 5: discord, 6: HiFi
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
$#Tab::Komorebic("focus-last-workspace")
$#PgDn::CycleWorkspace(1)
$#PgUp::CycleWorkspace(-1)

; =====================================================================
; Management / Reload
; =====================================================================
$#o::Reload()
$#+o::LaunchOrRecoverWM()
