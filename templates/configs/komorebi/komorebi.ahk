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
        if (!ProcessExist("nitshift.exe")) {
            nitshiftExe := "C:\Scripts\nitshift.exe"
            if (FileExist(nitshiftExe))
                Run('"' . nitshiftExe . '" watch',, "Hide")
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

ApplySavedAnimationPreset() {
    animExe := "C:\Scripts\vibe-komorebi-anim.exe"
    if (FileExist(animExe))
        RunHidden('"' . animExe . '" apply')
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
            ApplySavedAnimationPreset()
            SetTimer(SyncStartupWorkspaceOffsets, -400)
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
    ApplySavedAnimationPreset()
    SetTimer(SyncStartupWorkspaceOffsets, -400)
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
SetTimer(EnsureCompanionDaemons, -1000)

HandleAnimationPresetOSD(wParam, lParam, msg, hwnd) {
    if (wParam == 0) {
        ShowOSD("  [Animation: None (Instant)]  ", -1400)
    } else if (wParam == 1) {
        ShowOSD("  [Animation: 1. Snappy Hyprland / Niri (EaseOutExpo · 200ms)]  ", -1400)
    } else if (wParam == 2) {
        ShowOSD("  [Animation: 2. Official LGUG2Z (EaseOutSine · 250ms)]  ", -1400)
    } else if (wParam == 3) {
        ShowOSD("  [Animation: 3. Fun Springy (EaseOutBack · 220ms)]  ", -1400)
    }
}
HandleNitshiftOSD(wParam, lParam, msg, hwnd) {
    if (wParam == 1) {
        ShowOSD("  [Display: HDR -> SDR (Game Mode)]  ", -1400)
    } else if (wParam == 2) {
        ShowOSD("  [Display: SDR -> HDR (Restored)]  ", -1400)
    } else if (wParam == 3) {
        ShowOSD("  [Display: HDR Enabled]  ", -1400)
    } else if (wParam == 4) {
        ShowOSD("  [Display: SDR Mode]  ", -1400)
    }
}
OnMessage(0x8002, (*) => EnsureKomorebiRunning(false))
OnMessage(0x8003, HandleAnimationPresetOSD)
OnMessage(0x8004, HandleNitshiftOSD)

; =====================================================================
; OSD Feedback (Transient Waybar-style indicator)
; =====================================================================
WorkspaceNames := ["1:web", "2:code", "3:gaming", "4:media"]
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
    global OSD_Gui, StatusBarVisible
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
    targetY := StatusBarVisible ? 44 : 16
    OSD_Gui.Show("x" . targetX . " y" . targetY . " NoActivate")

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
    ["Antigravity.exe", "Code.exe", "codex.exe", "opencode.exe", "Paseo.exe", "WindowsTerminal.exe"],
    ["Playnite.DesktopApp.exe", "Battle.net.exe", "steam.exe", "XboxPcApp.exe", "XboxPcAppFT.exe", "EpicGamesLauncher.exe", "upc.exe", "EADesktop.exe", "CurseForge.exe", "wow.exe", "WowClassic.exe", "exefile.exe"],
    ["Discord.exe", "Spotify.exe", "WindowsTerminal.exe", "cava.exe"]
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
                    if (idx == 3 && !isCava)
                        continue
                    if (idx != 3 && isCava)
                        continue
                }
                if (IsWindowCloaked(hwnd))
                    continue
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
    ScheduleLayoutSync(120)
}

LastActiveHwnd := 0
LastSwitchedTick := 0
; MaximizeGamingCompanion retired for 5120x1440 so Chrome/Discord/Spotify stay at centered 3440px or tiled instead of stretching across 5120px.

CycleWorkspace(direction) {
    global CurrentWorkspaceIdx, WorkspaceNames
    numWorkspaces := WorkspaceNames.Length
    CurrentWorkspaceIdx := Mod(CurrentWorkspaceIdx + direction + numWorkspaces, numWorkspaces)
    SwitchWorkspace(CurrentWorkspaceIdx)
}

KomorebicWait(args) {
    static exePath := FileExist("C:\Program Files\komorebi\bin\komorebic.exe")
        ? '"C:\Program Files\komorebi\bin\komorebic.exe"'
        : "komorebic.exe"
    if (!ProcessExist("komorebi.exe"))
        EnsureKomorebiRunning(false)
    try {
        return RunWait(exePath . " " . args,, "Hide")
    } catch {
        return -1
    }
}

RunCommandCapture(cmdLine) {
    sa := Buffer(24, 0)
    NumPut("UInt", 24, sa, 0)
    NumPut("Int", 1, sa, 16) ; bInheritHandle = TRUE
    hRead := 0, hWrite := 0
    if (!DllCall("kernel32\CreatePipe", "Ptr*", &hRead, "Ptr*", &hWrite, "Ptr", sa, "UInt", 0, "Int"))
        return ""

    hProc := 0, hThread := 0
    output := ""
    try {
        DllCall("kernel32\SetHandleInformation", "Ptr", hRead, "UInt", 1, "UInt", 0)

        si := Buffer(104, 0)
        NumPut("UInt", 104, si, 0)
        NumPut("UInt", 0x00000101, si, 60) ; STARTF_USESHOWWINDOW | STARTF_USESTDHANDLES
        NumPut("UShort", 0, si, 64)        ; SW_HIDE
        NumPut("Ptr", hWrite, si, 88)      ; hStdOutput
        NumPut("Ptr", hWrite, si, 96)      ; hStdError

        pi := Buffer(24, 0)
        cmdBuf := Buffer((StrLen(cmdLine) + 1) * 2, 0)
        StrPut(cmdLine, cmdBuf, "UTF-16")

        ok := DllCall("kernel32\CreateProcessW",
            "Ptr", 0,
            "Ptr", cmdBuf,
            "Ptr", 0,
            "Ptr", 0,
            "Int", 1,           ; bInheritHandles = TRUE
            "UInt", 0x08000000, ; CREATE_NO_WINDOW
            "Ptr", 0,
            "Ptr", 0,
            "Ptr", si,
            "Ptr", pi,
            "Int")

        DllCall("kernel32\CloseHandle", "Ptr", hWrite)
        hWrite := 0
        if (!ok)
            return ""

        hProc := NumGet(pi, 0, "Ptr")
        hThread := NumGet(pi, 8, "Ptr")

        chunk := Buffer(65536, 0)
        bytesRead := 0
        while (DllCall("kernel32\ReadFile", "Ptr", hRead, "Ptr", chunk, "UInt", 65536, "UInt*", &bytesRead, "Ptr", 0, "Int") && bytesRead > 0) {
            output .= StrGet(chunk, bytesRead, "UTF-8")
        }
        DllCall("kernel32\WaitForSingleObject", "Ptr", hProc, "UInt", 1000)
    } finally {
        if (hWrite)
            DllCall("kernel32\CloseHandle", "Ptr", hWrite)
        if (hRead)
            DllCall("kernel32\CloseHandle", "Ptr", hRead)
        if (hThread)
            DllCall("kernel32\CloseHandle", "Ptr", hThread)
        if (hProc)
            DllCall("kernel32\CloseHandle", "Ptr", hProc)
    }
    return output
}

JsonParse(str) {
    if (str == "")
        return ""
    if (SubStr(str, 1, 1) == Chr(0xFEFF))
        str := SubStr(str, 2)
    pos := 1
    len := StrLen(str)
    pos := JsonSkipWs(str, pos, len)
    if (pos > len)
        return ""
    try {
        return JsonParseValue(str, &pos, len)
    } catch {
        return ""
    }
}

JsonSkipWs(str, pos, len) {
    if (pos <= len && RegExMatch(str, "A)[ \t\r\n]+", &m, pos))
        return pos + m.Len
    return pos
}

JsonParseString(str, &pos, len) {
    if (!RegExMatch(str, 'As)"([^"\\]*(?:\\.[^"\\]*)*)"', &m, pos))
        throw Error("Invalid JSON string at " . pos)
    pos += m.Len
    raw := m[1]
    if (!InStr(raw, "\"))
        return raw
    out := ""
    i := 1
    rlen := StrLen(raw)
    while (i <= rlen) {
        ch := SubStr(raw, i, 1)
        if (ch != "\") {
            nextSlash := InStr(raw, "\",, i)
            if (!nextSlash) {
                out .= SubStr(raw, i)
                break
            }
            out .= SubStr(raw, i, nextSlash - i)
            i := nextSlash
            continue
        }
        i += 1
        if (i > rlen)
            break
        esc := SubStr(raw, i, 1)
        i += 1
        switch esc {
            case '"': out .= '"'
            case "\": out .= "\"
            case "/": out .= "/"
            case "b": out .= Chr(8)
            case "f": out .= Chr(12)
            case "n": out .= "`n"
            case "r": out .= "`r"
            case "t": out .= "`t"
            case "u":
                hex := SubStr(raw, i, 4)
                i += 4
                code := Integer("0x" . hex)
                if (code >= 0xD800 && code <= 0xDBFF && SubStr(raw, i, 2) == "\u") {
                    loHex := SubStr(raw, i + 2, 4)
                    loCode := Integer("0x" . loHex)
                    if (loCode >= 0xDC00 && loCode <= 0xDFFF) {
                        code := 0x10000 + ((code - 0xD800) << 10) + (loCode - 0xDC00)
                        i += 6
                    }
                }
                out .= Chr(code)
            default: out .= esc
        }
    }
    return out
}

JsonParseValue(str, &pos, len) {
    pos := JsonSkipWs(str, pos, len)
    if (pos > len)
        throw Error("Unexpected end of JSON")
    ch := SubStr(str, pos, 1)
    if (ch == "{") {
        obj := Map()
        pos := JsonSkipWs(str, pos + 1, len)
        if (pos <= len && SubStr(str, pos, 1) == "}") {
            pos += 1
            return obj
        }
        while (pos <= len) {
            pos := JsonSkipWs(str, pos, len)
            key := JsonParseString(str, &pos, len)
            pos := JsonSkipWs(str, pos, len)
            if (SubStr(str, pos, 1) != ":")
                throw Error("Expected ':' at " . pos)
            pos += 1
            obj[key] := JsonParseValue(str, &pos, len)
            pos := JsonSkipWs(str, pos, len)
            sep := SubStr(str, pos, 1)
            if (sep == ",") {
                pos += 1
                continue
            }
            if (sep == "}") {
                pos += 1
                return obj
            }
            throw Error("Expected ',' or '}' at " . pos)
        }
        throw Error("Unterminated JSON object")
    }
    if (ch == "[") {
        arr := []
        pos := JsonSkipWs(str, pos + 1, len)
        if (pos <= len && SubStr(str, pos, 1) == "]") {
            pos += 1
            return arr
        }
        while (pos <= len) {
            arr.Push(JsonParseValue(str, &pos, len))
            pos := JsonSkipWs(str, pos, len)
            sep := SubStr(str, pos, 1)
            if (sep == ",") {
                pos += 1
                continue
            }
            if (sep == "]") {
                pos += 1
                return arr
            }
            throw Error("Expected ',' or ']' at " . pos)
        }
        throw Error("Unterminated JSON array")
    }
    if (ch == '"')
        return JsonParseString(str, &pos, len)
    if (SubStr(str, pos, 4) == "true") {
        pos += 4
        return true
    }
    if (SubStr(str, pos, 5) == "false") {
        pos += 5
        return false
    }
    if (SubStr(str, pos, 4) == "null") {
        pos += 4
        return ""
    }
    if (RegExMatch(str, "A)-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?", &m, pos)) {
        pos += m.Len
        numStr := m[0]
        return (InStr(numStr, ".") || InStr(numStr, "e") || InStr(numStr, "E")) ? Float(numStr) : Integer(numStr)
    }
    throw Error("Unexpected JSON token at " . pos)
}

GetKomorebiState() {
    static exePath := FileExist("C:\Program Files\komorebi\bin\komorebic.exe")
        ? '"C:\Program Files\komorebi\bin\komorebic.exe"'
        : "komorebic.exe"
    if (!ProcessExist("komorebi.exe"))
        return ""
    stateJson := RunCommandCapture(exePath . " state")
    if (stateJson == "")
        return ""
    parsed := JsonParse(stateJson)
    return (parsed is Map) ? parsed : ""
}

GetFocusedWorkspaceInfo(state) {
    if (!(state is Map) || !state.Has("monitors"))
        return ""
    monitors := state["monitors"]
    if (!(monitors is Map) || !monitors.Has("elements") || !(monitors["elements"] is Array))
        return ""
    monElems := monitors["elements"]
    monIdx := monitors.Has("focused") ? Integer(monitors["focused"]) : 0
    if (monIdx < 0 || monIdx >= monElems.Length)
        return ""
    mon := monElems[monIdx + 1]
    if (!(mon is Map) || !mon.Has("workspaces") || !(mon["workspaces"] is Map))
        return ""
    workspaces := mon["workspaces"]
    wsElems := workspaces.Has("elements") ? workspaces["elements"] : []
    if (!(wsElems is Array))
        return ""
    wsIdx := workspaces.Has("focused") ? Integer(workspaces["focused"]) : 0
    if (wsIdx < 0 || wsIdx >= wsElems.Length)
        return ""
    ws := wsElems[wsIdx + 1]
    if (!(ws is Map))
        return ""

    containerCount := 0
    if (ws.Has("containers") && (ws["containers"] is Map) && ws["containers"].Has("elements") && (ws["containers"]["elements"] is Array))
        containerCount := ws["containers"]["elements"].Length

    isMonocle := (ws.Has("monocle_container") && (ws["monocle_container"] is Map))

    offsetRight := 0
    if (ws.Has("work_area_offset") && (ws["work_area_offset"] is Map) && ws["work_area_offset"].Has("right"))
        offsetRight := Integer(ws["work_area_offset"]["right"])

    layout := ""
    if (ws.Has("layout") && (ws["layout"] is Map) && ws["layout"].Has("Default"))
        layout := String(ws["layout"]["Default"])

    ratios := []
    scrollingCols := 0
    if (ws.Has("layout_options") && (ws["layout_options"] is Map)) {
        opts := ws["layout_options"]
        if (opts.Has("column_ratios") && (opts["column_ratios"] is Array))
            ratios := opts["column_ratios"]
        if (opts.Has("scrolling") && (opts["scrolling"] is Map) && opts["scrolling"].Has("columns"))
            scrollingCols := Integer(opts["scrolling"]["columns"])
    }

    return {
        monIdx: monIdx,
        wsIdx: wsIdx,
        tile: ws.Has("tile") ? !!ws["tile"] : true,
        containerCount: containerCount,
        isMonocle: isMonocle,
        offsetRight: offsetRight,
        layout: layout,
        ratios: ratios,
        scrollingCols: scrollingCols
    }
}

IsWindowFloatingInKomorebi(hwnd) {
    static exePath := FileExist("C:\Program Files\komorebi\bin\komorebic.exe")
        ? '"C:\Program Files\komorebi\bin\komorebic.exe"'
        : "komorebic.exe"
    if (!hwnd || !ProcessExist("komorebi.exe"))
        return false
    stateJson := RunCommandCapture(exePath . " state")
    if (stateJson == "")
        return false
    pos := 1
    while (found := RegExMatch(stateJson, 's)"floating_windows"\s*:\s*\{\s*"elements"\s*:\s*\[(.*?)\]\s*,\s*"focused"', &m, pos)) {
        if (RegExMatch(m[1], '"hwnd"\s*:\s*' . hwnd . '(?!\d)'))
            return true
        pos := found + StrLen(m[0])
    }
    return false
}

WorkspacePresets := Map(0, "balanced", 1, "balanced", 2, "balanced", 3, "balanced")
LayoutWinEventCb := 0
LayoutWinEventHooks := []

GetUltrawidePresetSpec(wsIdx, presetName, containerCount, isMonocle := false) {
    MonitorGet(, &monL, &monT, &monR, &monB)
    monW := monR - monL
    usableW := monW - 16
    useCenteredTwo := (wsIdx == 0 || wsIdx == 1) && (containerCount == 2) && !isMonocle && (monW >= 3840)

    switch presetName {
        case "wide":
            if (useCenteredTwo)
                return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: Round(usableW * 0.20), ratioArgs: "-c 0.75", r0: 0.75, r1: 0, scrollingCols: 0 }
            return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: 0, ratioArgs: "-c 0.6 0.2", r0: 0.6, r1: 0.2, scrollingCols: 0 }
        case "thirds":
            if (useCenteredTwo)
                return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: Round(usableW * 0.33), ratioArgs: "-c 0.5076 0.33", r0: 0.5076, r1: 0.33, scrollingCols: 0 }
            return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: 0, ratioArgs: "-c 0.34 0.33", r0: 0.34, r1: 0.33, scrollingCols: 0 }
        case "dual":
            return { layout: "columns", komoLayout: "Columns", offsetRight: 0, ratioArgs: "-c 0.5", r0: 0.5, r1: 0, scrollingCols: 0 }
        case "scrolling":
            return { layout: "scrolling", komoLayout: "Scrolling", offsetRight: 0, ratioArgs: "", r0: 0, r1: 0, scrollingCols: 3 }
        default:
            if (useCenteredTwo)
                return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: Round(usableW * 0.25), ratioArgs: "-c 0.6667 0.25", r0: 0.6667, r1: 0.25, scrollingCols: 0 }
            return { layout: "ultrawide-vertical-stack", komoLayout: "UltrawideVerticalStack", offsetRight: 0, ratioArgs: "-c 0.5 0.25", r0: 0.5, r1: 0.25, scrollingCols: 0 }
    }
}

PresetRatiosMatch(ratios, spec) {
    if (!(ratios is Array))
        return false
    if (spec.r1 == 0) {
        return ratios.Length == 1 && (ratios[1] is Number) && Abs(Number(ratios[1]) - spec.r0) <= 0.005
    }
    return ratios.Length >= 2
        && (ratios[1] is Number) && (ratios[2] is Number)
        && Abs(Number(ratios[1]) - spec.r0) <= 0.005
        && Abs(Number(ratios[2]) - spec.r1) <= 0.005
}

ApplyWorkspacePreset(presetName, desc := "", showFeedback := true) {
    global WorkspacePresets, CurrentWorkspaceIdx
    state := GetKomorebiState()
    if (!IsObject(state)) {
        if (showFeedback && !ProcessExist("komorebi.exe"))
            EnsureKomorebiRunning(false)
        return
    }
    info := GetFocusedWorkspaceInfo(state)
    if (!IsObject(info))
        return

    WorkspacePresets[info.wsIdx] := presetName
    CurrentWorkspaceIdx := info.wsIdx
    spec := GetUltrawidePresetSpec(info.wsIdx, presetName, info.containerCount, info.isMonocle)

    if (info.offsetRight != spec.offsetRight)
        KomorebicWait("workspace-work-area-offset " . info.monIdx . " " . info.wsIdx . " 0 0 " . spec.offsetRight . " 0")

    if (showFeedback || (presetName != "dual" && presetName != "scrolling")) {
        layoutChanged := (info.layout != spec.komoLayout)
        if (layoutChanged)
            KomorebicWait("change-layout " . spec.layout)

        if (presetName == "scrolling") {
            if (layoutChanged || info.scrollingCols != spec.scrollingCols)
                KomorebicWait("scrolling-layout-columns " . spec.scrollingCols)
        } else if (layoutChanged || !PresetRatiosMatch(info.ratios, spec)) {
            KomorebicWait("layout-ratios " . spec.ratioArgs)
        }
    }

    if (showFeedback) {
        if (info.containerCount < 2)
            ShowOSD("  [Layout: " . desc . " (" . info.containerCount . " tiled)]  ", -1300)
        else
            ShowOSD("  [Layout: " . desc . "]  ", -1000)
    }
}

ScheduleLayoutSync(delayMs := 140) {
    SetTimer(SyncFocusedWorkspaceLayout, -Abs(delayMs))
}

SyncFocusedWorkspaceLayout() {
    global CurrentWorkspaceIdx, WorkspacePresets
    static syncInProgress := false
    if (syncInProgress || !ProcessExist("komorebi.exe"))
        return
    syncInProgress := true
    try {
        state := GetKomorebiState()
        info := GetFocusedWorkspaceInfo(state)
        if (!IsObject(info))
            return
        CurrentWorkspaceIdx := info.wsIdx
        if ((info.wsIdx != 0 && info.wsIdx != 1) || !info.tile)
            return

        presetName := WorkspacePresets.Get(info.wsIdx, "balanced")
        spec := GetUltrawidePresetSpec(info.wsIdx, presetName, info.containerCount, info.isMonocle)

        if (info.offsetRight != spec.offsetRight)
            KomorebicWait("workspace-work-area-offset " . info.monIdx . " " . info.wsIdx . " 0 0 " . spec.offsetRight . " 0")

        if (presetName != "dual" && presetName != "scrolling") {
            layoutChanged := (info.layout != spec.komoLayout)
            if (layoutChanged)
                KomorebicWait("change-layout " . spec.layout)
            if (layoutChanged || !PresetRatiosMatch(info.ratios, spec))
                KomorebicWait("layout-ratios " . spec.ratioArgs)
        }
    } finally {
        syncInProgress := false
    }
}

SyncStartupWorkspaceOffsets() {
    global WorkspacePresets
    if (!ProcessExist("komorebi.exe"))
        return
    state := GetKomorebiState()
    info := GetFocusedWorkspaceInfo(state)
    if (!IsObject(info))
        return
    if (info.wsIdx != 0) {
        try {
            mon := state["monitors"]["elements"][info.monIdx + 1]
            ws0 := mon["workspaces"]["elements"][1]
            ws0Containers := ws0["containers"]["elements"].Length
            ws0Monocle := (ws0["monocle_container"] is Map)
            ws0OffsetRight := (ws0["work_area_offset"] is Map) ? Integer(ws0["work_area_offset"]["right"]) : 0
            ws0Preset := WorkspacePresets.Get(0, "balanced")
            ws0Spec := GetUltrawidePresetSpec(0, ws0Preset, ws0Containers, ws0Monocle)
            if (ws0Containers == 2 && ws0OffsetRight != ws0Spec.offsetRight)
                KomorebicWait("workspace-work-area-offset " . info.monIdx . " 0 0 0 " . ws0Spec.offsetRight . " 0")
        }
    }
    SyncFocusedWorkspaceLayout()
}

OnLayoutWinEvent(hHook, event, hwnd, idObject, idChild, threadId, eventTime) {
    global OSD_Gui, HUD_Gui
    if ((idObject & 0xFFFFFFFF) != 0 || (idChild & 0xFFFFFFFF) != 0 || !hwnd)
        return
    if (OSD_Gui != "" && hwnd == OSD_Gui.Hwnd)
        return
    if (HUD_Gui != "" && hwnd == HUD_Gui.Hwnd)
        return
    try {
        cls := WinGetClass("ahk_id " . hwnd)
        if (cls == "AutoHotkeyGUI" || cls == "tooltips_class32" || InStr(cls, "komoborder"))
            return
    }
    ScheduleLayoutSync(140)
}

RegisterLayoutWinEventHooks() {
    global LayoutWinEventCb, LayoutWinEventHooks
    if (LayoutWinEventCb)
        return
    LayoutWinEventCb := CallbackCreate(OnLayoutWinEvent, "", 7)
    ranges := [
        [0x0003, 0x0003],
        [0x0016, 0x0017],
        [0x8001, 0x8003]
    ]
    for r in ranges {
        h := DllCall("user32\SetWinEventHook", "UInt", r[1], "UInt", r[2], "Ptr", 0, "Ptr", LayoutWinEventCb, "UInt", 0, "UInt", 0, "UInt", 2, "Ptr")
        if (h)
            LayoutWinEventHooks.Push(h)
    }
}

CleanupLayoutWinEventHooks(*) {
    global LayoutWinEventCb, LayoutWinEventHooks
    for h in LayoutWinEventHooks
        DllCall("user32\UnhookWinEvent", "Ptr", h)
    LayoutWinEventHooks := []
    if (LayoutWinEventCb) {
        CallbackFree(LayoutWinEventCb)
        LayoutWinEventCb := 0
    }
}

RegisterLayoutWinEventHooks()
OnExit(CleanupLayoutWinEventHooks)
SetTimer(SyncStartupWorkspaceOffsets, -600)

MoveToWorkspace(idx) {
    global CurrentWorkspaceIdx
    fgHwnd := WinExist("A")
    if (fgHwnd && IsWindowFloatingInKomorebi(fgHwnd)) {
        KomorebicWait("toggle-float")
        Sleep(40)
    }
    Komorebic("move-to-workspace " . idx)
    CurrentWorkspaceIdx := idx
    ShowWorkspaceOSD(idx + 1)
    ScheduleLayoutSync(120)
}

CloseFocusedWindow() {
    Komorebic("close")
    ScheduleLayoutSync(120)
}

ToggleFloatFocusedWindow() {
    Komorebic("toggle-float")
    ScheduleLayoutSync(120)
}

FocusLastWorkspace() {
    Komorebic("focus-last-workspace")
    ScheduleLayoutSync(120)
}

ToggleMaximize() {
    Komorebic("toggle-maximize")
    ShowOSD("  [Window: Maximize Toggled]  ", -900)
}

ToggleMonocle() {
    Komorebic("toggle-monocle")
    ShowOSD("  [Window: Monocle Toggled]  ", -900)
    ScheduleLayoutSync(120)
}

ToggleSoloWidth() {
    Komorebic("toggle-window-based-work-area-offset")
    ShowOSD("  [Solo Width: 3440px <-> 5120px]  ", -1100)
}

ToggleUltrawideScrolling() {
    global CurrentWorkspaceIdx, WorkspacePresets
    state := GetKomorebiState()
    info := IsObject(state) ? GetFocusedWorkspaceInfo(state) : ""
    wsIdx := IsObject(info) ? info.wsIdx : CurrentWorkspaceIdx
    isScrolling := (WorkspacePresets.Get(wsIdx, "balanced") == "scrolling") || (IsObject(info) && info.layout == "Scrolling")
    if (!isScrolling) {
        SetUltrawidePreset("scrolling", "Niri Scrolling (3 Centered)")
    } else {
        SetUltrawidePreset("balanced", "25% / 50% / 25% (Balanced)")
    }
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
    Komorebic("retile")
    ScheduleLayoutSync(120)
}

; =====================================================================
; YASB OLED Auto-Hide & 5s Glance Controller (Win + B + Top-Edge Hover)
; YASB's built-in auto_hide hardcodes a 600ms delay that cuts off CLI
; show-bar/toggle-bar calls; AHK owns hover reveal + 5s Win+B peek.
; =====================================================================
StatusBarVisible := false
StatusBarHoldUntil := 0
StatusBarLeaveTick := 0
LastYasbPid := 0

GetYasbcExe() {
    static yasbcExe := FileExist(EnvGet("USERPROFILE") . "\scoop\apps\yasb\current\yasbc.exe")
        ? '"' . EnvGet("USERPROFILE") . '\scoop\apps\yasb\current\yasbc.exe"'
        : "yasbc.exe"
    return yasbcExe
}

ShowStatusBar(holdMs := 0) {
    global StatusBarVisible, StatusBarHoldUntil, StatusBarLeaveTick
    if (!ProcessExist("yasb.exe")) {
        EnsureCompanionDaemons()
        return
    }
    if (!StatusBarVisible) {
        RunHidden(GetYasbcExe() . " show-bar")
        StatusBarVisible := true
    }
    StatusBarLeaveTick := 0
    if (holdMs > 0) {
        target := A_TickCount + holdMs
        if (target > StatusBarHoldUntil)
            StatusBarHoldUntil := target
    }
}

HideStatusBar() {
    global StatusBarVisible, StatusBarHoldUntil, StatusBarLeaveTick
    StatusBarVisible := false
    StatusBarHoldUntil := 0
    StatusBarLeaveTick := 0
    if (ProcessExist("yasb.exe"))
        RunHidden(GetYasbcExe() . " hide-bar")
}

ToggleStatusBar() {
    global StatusBarVisible
    if (!ProcessExist("yasb.exe")) {
        EnsureCompanionDaemons()
        return
    }
    if (StatusBarVisible) {
        HideStatusBar()
    } else {
        ShowStatusBar(5000)
    }
}

IsForegroundFullscreen(monL, monT, monR, monB) {
    try {
        hwnd := WinExist("A")
        if (!hwnd)
            return false
        cls := WinGetClass("ahk_id " . hwnd)
        if (cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd")
            return false
        if (WinGetProcessName("ahk_id " . hwnd) == "yasb.exe")
            return false
        WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " . hwnd)
        return (wx <= monL && wy <= monT && (wx + ww) >= monR && (wy + wh) >= monB)
    } catch {
        return false
    }
}

PollStatusBarHover() {
    global StatusBarVisible, StatusBarHoldUntil, StatusBarLeaveTick, LastYasbPid
    yasbPid := ProcessExist("yasb.exe")
    if (!yasbPid) {
        LastYasbPid := 0
        StatusBarVisible := false
        StatusBarHoldUntil := 0
        StatusBarLeaveTick := 0
        return
    }
    if (yasbPid != LastYasbPid) {
        LastYasbPid := yasbPid
        StatusBarVisible := true
        StatusBarHoldUntil := A_TickCount + 2000
        StatusBarLeaveTick := 0
        return
    }

    pt := Buffer(8, 0)
    if (!DllCall("user32\GetCursorPos", "Ptr", pt, "Int"))
        return
    mx := NumGet(pt, 0, "Int")
    my := NumGet(pt, 4, "Int")

    MonitorGet(, &monL, &monT, &monR, &monB)
    monW := monR - monL
    barW := (monW >= 3440) ? 3440 : monW
    barL := monL + ((monW - barW) // 2)
    barR := barL + barW

    inTrigger := (my <= monT + 2 && my >= monT && mx >= barL && mx <= barR)
    inSafeZone := (my <= monT + 44 && my >= monT && mx >= barL - 8 && mx <= barR + 8)

    if (!StatusBarVisible) {
        if (inTrigger && !IsForegroundFullscreen(monL, monT, monR, monB))
            ShowStatusBar(0)
        return
    }

    yasbFocused := false
    try {
        if (fgHwnd := WinExist("A"))
            yasbFocused := (WinGetProcessName("ahk_id " . fgHwnd) == "yasb.exe")
    }
    yasbUnderCursor := false
    try {
        pt64 := (mx & 0xFFFFFFFF) | ((my & 0xFFFFFFFF) << 32)
        if (hoverHwnd := DllCall("user32\WindowFromPoint", "Int64", pt64, "Ptr")) {
            rootHwnd := DllCall("user32\GetAncestor", "Ptr", hoverHwnd, "UInt", 2, "Ptr")
            targetHwnd := rootHwnd ? rootHwnd : hoverHwnd
            yasbUnderCursor := (WinGetProcessName("ahk_id " . targetHwnd) == "yasb.exe")
        }
    }

    if (inSafeZone || yasbFocused || yasbUnderCursor) {
        StatusBarLeaveTick := 0
        if (StatusBarHoldUntil > 0 && A_TickCount >= StatusBarHoldUntil)
            StatusBarHoldUntil := 0
        return
    }

    now := A_TickCount
    if (StatusBarHoldUntil > 0) {
        if (now >= StatusBarHoldUntil)
            HideStatusBar()
        return
    }

    if (StatusBarLeaveTick == 0) {
        StatusBarLeaveTick := now
    } else if ((now - StatusBarLeaveTick) >= 600) {
        HideStatusBar()
    }
}
SetTimer(PollStatusBarHover, 150)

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
    HUD_Gui.Add("Text", "w780 Center", "⚡ Sovereign AI Mesh & Desktop Cheat Sheet")
    HUD_Gui.SetFont("s9 c6c7086", "Cascadia Code")
    HUD_Gui.Add("Text", "w780 Center", "Press Win + < , Win + \ , or Escape to close`n")

    ; Columns - Row 1
    HUD_Gui.SetFont("s10 bold cfab387", "Cascadia Code")
    HUD_Gui.Add("Text", "w380 Section", "🚀 WORKSPACES & NAVIGATION")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "Win + 1..4        1:web 2:code 3:gaming 4:media`nWin + Shift + 1..4 Move window freely (1-4)`nWin + Ctrl + Arr  Cycle Desktop Left/Right`nWin + Wheel       Cycle Desktop Left/Right`nWin + Arrows      Navigate window focus`nWin + Shift + Arr Move window direction`nWin + Shift + Ret Swap with Center (Master)")

    HUD_Gui.SetFont("s10 bold ca6e3a1", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w380", "🪟 WINDOWS & LAYOUT (49`" 32:9)")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "Win + Shift + F   Solo 3440px <-> Full 5120px`nWin + Shift + L   Ultrawide <-> Niri Scrolling`nWin + M / Win + F Toggle Maximize (Full)`nWin + Shift + M   Toggle Monocle mode`nWin + V / Win + C Toggle Float / Close window`nWin + Shift + R   Retile active workspace`nWin + P           Pause/Resume tiling")

    ; Columns - Row 2
    HUD_Gui.SetFont("s10 bold cf9e2af", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w380", "📐 32:9 PRESETS & RESIZE")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "Win + Alt + Up    Balanced (25% / 50% / 25%)`nWin + Alt + Down  Wide Center (20% / 60% / 20%)`nWin + Alt + Left  Equal Thirds (33/34/33%)`nWin + Alt + Right Dual 1440p (50% / 50%)`nWin + = / -       Fine resize horizontal`nMouse Drag Border Click & drag tile gap")

    HUD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w380", "💻 APPS & SYSTEM")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "Win + Q           Launch Terminal (wt)`nAlt + Space       Quake Dropdown Terminal`nAlt + D           OLED Music Deck (4:media)`nWin + Space       App Search (Flow)`nWin + B           Peek YASB Bar (5s)`nWin + < or \      Toggle this HUD`nWin + O / Shft+O  Reload AHK / Recover WM")

    ; Row 3 - Middle Bottom
    HUD_Gui.SetFont("s10 bold cf38ba8", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w780 Center", "`n🎧 AUDIO & MIXER")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w780 Center", "Win + A: EarTrumpet mixer flyout    •    Win + Ctrl + A: Toggle Headphones/Speakers")

    ; One model guide, in the same HUD as the desktop shortcuts.
    HUD_Gui.SetFont("s10 bold c89b4fa", "Cascadia Code")
    HUD_Gui.Add("Text", "xs Section w380", "`n⚡ LOCAL SILICON MODELS (miniwin)")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "vibe-local         Qwen3 14B (local LM Studio)`nvibe-fast          Qwen3 14B (default client alias)`nvibe-embed         Nomic Embed v1.5 (768-dim)`nLocal Qwen: 24,576-token context")

    HUD_Gui.SetFont("s10 bold ccba6f7", "Cascadia Code")
    HUD_Gui.Add("Text", "ys w380", "`n🌐 RESEARCH & CLOUD SUBSCRIPTION")
    HUD_Gui.SetFont("s9 cCDD6F4", "Cascadia Code")
    HUD_Gui.Add("Text", "w380", "vibe-research      Tavily → Gemma 4 26B-A4B (local)`nResearch context:  16,384 tokens (Q4/Q8 KV-cache)`nCloud:             Google AI Pro (native Antigravity)`nOpenRouter:        Retired ($0 metered gateway)")

    HUD_Gui.SetFont("s9 cA6ADC8", "Cascadia Code")
    HUD_Gui.Add("Text", "xs w780 Center", "`nGateway: 100% local LM Studio (no cloud failover) • Cloud runs natively in Antigravity`nminiwin gateway: 100.96.121.73:4000 • Mac is a client • $0.00 metered credits`nCLI: vibe-ask -m fast <prompt> • Research: vibe-research <topic>")

    HUD_Gui.OnEvent("Escape", (*) => ToggleHUD())
    HUD_Gui.Show("Center AutoSize")
}

; =====================================================================
; Application & Window Operations (Hyprland Defaults)
; =====================================================================
$#c::CloseFocusedWindow()
$#v::ToggleFloatFocusedWindow()
$#m::ToggleMaximize()
$#f::ToggleMaximize()
$#+f::ToggleSoloWidth()
$#+l::ToggleUltrawideScrolling()
$#+m::ToggleMonocle()
$#+r::RetileWorkspace()
$#p::Komorebic("toggle-pause")
$#b::ToggleStatusBar()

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
    return 0
}

QuakeSuppressGuardUntil := 0

PositionQuakeWindow(hwnd, respectMinimizeGuard := false) {
    global QuakeSuppressGuardUntil
    if (!hwnd || !WinExist("ahk_id " . hwnd))
        return
    if (respectMinimizeGuard && A_TickCount < QuakeSuppressGuardUntil)
        return
    try {
        MonitorGetWorkArea(, &monL, &monT, &monR, &monB)
        monW := monR - monL
        monH := monB - monT
        quakeW := (monW >= 3440) ? 2560 : Round(monW * 0.85)
        quakeH := Round(monH * 0.48)
        quakeX := monL + ((monW - quakeW) // 2)
        quakeY := monT
        if (WinGetMinMax("ahk_id " . hwnd) != 0)
            WinRestore("ahk_id " . hwnd)
        WinSetAlwaysOnTop(1, "ahk_id " . hwnd)
        WinMove(quakeX, quakeY, quakeW, quakeH, "ahk_id " . hwnd)
        WinActivate("ahk_id " . hwnd)
    }
}

ToggleQuake() {
    global QuakeSuppressGuardUntil
    quakeHwnd := GetQuakeHwnd()
    if (!quakeHwnd || !WinExist("ahk_id " . quakeHwnd)) {
        QuakeSuppressGuardUntil := 0
        Run('wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle')
        if WinWait("Quake Terminal ahk_class CASCADIA_HOSTING_WINDOW_CLASS",, 3) {
            spawnedHwnd := WinExist("Quake Terminal ahk_class CASCADIA_HOSTING_WINDOW_CLASS")
            PositionQuakeWindow(spawnedHwnd)
            SetTimer(() => PositionQuakeWindow(spawnedHwnd, true), -300)
            SetTimer(() => PositionQuakeWindow(spawnedHwnd, true), -750)
        }
        return
    }

    try {
        if (WinActive("ahk_id " . quakeHwnd)) {
            QuakeSuppressGuardUntil := A_TickCount + 1200
            WinMinimize("ahk_id " . quakeHwnd)
        } else {
            QuakeSuppressGuardUntil := 0
            PositionQuakeWindow(quakeHwnd)
        }
    } catch {
        QuakeSuppressGuardUntil := 0
        Run('wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle')
    }
}

$!Space::ToggleQuake()

; =====================================================================
; One-Key "OLED Music Deck" (Alt+D -> Workspace 4: 4:media Adaptive Layout)
; =====================================================================
SettleMusicDeck() {
    Komorebic("focus-workspace 3")
    ActivateWorkspaceWindows(3)
    RunVibeDeckSettle()
}

RunVibeDeckSettle() {
    RunHidden('pwsh.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\Scripts\vibe-deck.ps1" -SettleOnly')
}

LaunchMusicDeck(*) {
    ShowOSD("  [🎧 OLED Music Deck (4:media)]  ", -1800)
    SwitchWorkspace(3)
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
$#+Enter::Komorebic("promote-swap")

; =====================================================================
; Container Resize & 32:9 Layout Presets
; =====================================================================
SetUltrawidePreset(presetName, desc) {
    ApplyWorkspacePreset(presetName, desc, true)
}

; Quick 32:9 presets (Win + Alt + Arrows)
$#!Up::SetUltrawidePreset("balanced", "25% / 50% / 25% (Balanced)")
$#!Down::SetUltrawidePreset("wide", "20% / 60% / 20% (Wide Center)")
$#!Left::SetUltrawidePreset("thirds", "33% / 34% / 33% (Thirds)")
$#!Right::SetUltrawidePreset("dual", "50% / 50% (Dual 1440p)")

; Smooth axis resizing (Win + = / -)
$#=::Komorebic("resize-axis horizontal increase")
$#-::Komorebic("resize-axis horizontal decrease")
$#+=::Komorebic("resize-axis vertical increase")
$#+-::Komorebic("resize-axis vertical decrease")

; =====================================================================
; Workspaces Navigation (Workspaces 1..4)
; 1: web, 2: code, 3: gaming, 4: media
; =====================================================================
$#1::SwitchWorkspace(0)
$#2::SwitchWorkspace(1)
$#3::SwitchWorkspace(2)
$#4::SwitchWorkspace(3)

$#+1::MoveToWorkspace(0)
$#+2::MoveToWorkspace(1)
$#+3::MoveToWorkspace(2)
$#+4::MoveToWorkspace(3)

; Cycle Workspaces Left / Right with Wraparound (1 <-> 4)
; Mouse: Win + Scroll Wheel
$#WheelDown::CycleWorkspace(1)
$#WheelUp::CycleWorkspace(-1)

; Keyboard: Win + Ctrl + Left / Right
$#^Right::CycleWorkspace(1)
$#^Left::CycleWorkspace(-1)

; PageDown / PageUp
$#Tab::FocusLastWorkspace()
$#PgDn::CycleWorkspace(1)
$#PgUp::CycleWorkspace(-1)

; =====================================================================
; Management / Reload
; =====================================================================
$#o::Reload()
$#+o::LaunchOrRecoverWM()
