#Requires AutoHotkey v2.0
#SingleInstance Force
InstallKeybdHook()
KeyHistory(0)

; Prevent Start Menu from activating when releasing the Windows key
A_MenuMaskKey := "vkE8"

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
; Workspace OSD (Transient Waybar-style indicator on workspace switch)
; =====================================================================
WorkspaceNames := ["1:web", "2:code", "3:term", "4:gaming", "5:discord", "6:spotify"]
OSD_Gui := ""

ShowWorkspaceOSD(activeIdx) {
    global OSD_Gui, WorkspaceNames
    displayText := "  "
    for idx, name in WorkspaceNames {
        if (idx == activeIdx)
            displayText .= "[" . name . "]  "
        else
            displayText .= " " . name . "   "
    }
    try {
        if (OSD_Gui != "")
            OSD_Gui.Destroy()
    }
    OSD_Gui := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20")
    OSD_Gui.BackColor := "181825"
    OSD_Gui.MarginX := 16
    OSD_Gui.MarginY := 8
    OSD_Gui.SetFont("s11 bold c89b4fa", "Cascadia Code")
    OSD_Gui.Add("Text",, displayText)
    OSD_Gui.Show("y12 NoActivate AutoSize Center")
    SetTimer(HideWorkspaceOSD, -1200)
}

HideWorkspaceOSD() {
    global OSD_Gui
    try {
        if (OSD_Gui != "")
            OSD_Gui.Hide()
    }
}

SwitchWorkspace(idx) {
    Komorebic("focus-workspace " . idx)
    ShowWorkspaceOSD(idx + 1)
}

MoveToWorkspace(idx) {
    Komorebic("move-to-workspace " . idx)
    ShowWorkspaceOSD(idx + 1)
}

; =====================================================================
; Application & Window Operations (Hyprland Defaults)
; =====================================================================
#c::Komorebic("close")
#v::Komorebic("toggle-float")
#m::Komorebic("toggle-monocle")
#+r::Komorebic("retile")
#p::Komorebic("toggle-pause")

; Launch Terminal (Hyprland default: Super+Q)
#q::Run("wt.exe")

; Launch App Search (Hyprland default: Super+Space)
#Space::{
    flowExe := EnvGet("LOCALAPPDATA") . "\FlowLauncher\Flow.Launcher.exe"
    if FileExist(flowExe)
        Run(flowExe)
}

; Dropdown Quick Terminal (Alt+Space matches Linux Ghostty dropdown)
!Space::Run('wt.exe -w _quake --title "Quake Terminal" --suppressApplicationTitle')

; Cheatsheet & Keybinds HUD (Norwegian < / \ and US \)
#SC056::Run('wt.exe -w cheatsheet-hud --title "Cheatsheet HUD" --suppressApplicationTitle -p "PowerShell 7" pwsh.exe -NoExit -Command "cheatsheet"')
#vkE2::Run('wt.exe -w cheatsheet-hud --title "Cheatsheet HUD" --suppressApplicationTitle -p "PowerShell 7" pwsh.exe -NoExit -Command "cheatsheet"')
#vkDB::Run('wt.exe -w cheatsheet-hud --title "Cheatsheet HUD" --suppressApplicationTitle -p "PowerShell 7" pwsh.exe -NoExit -Command "cheatsheet"')
#\::Run('wt.exe -w cheatsheet-hud --title "Cheatsheet HUD" --suppressApplicationTitle -p "PowerShell 7" pwsh.exe -NoExit -Command "cheatsheet"')

; =====================================================================
; Audio Controls (EarTrumpet + Device Toggle)
; =====================================================================
; Win + A: EarTrumpet per-app volume mixer flyout
#a::RunHidden('"C:\Scripts\vibe-audio.exe" toggle-flyout')

; Win + Ctrl + A: Toggle audio playback device (Headphones / Speakers)
#^a::RunHidden('"C:\Scripts\vibe-audio.exe" toggle-sink')

; =====================================================================
; Window Navigation (Hyprland Arrow Defaults)
; =====================================================================
#Left::Komorebic("focus left")
#Down::Komorebic("focus down")
#Up::Komorebic("focus up")
#Right::Komorebic("focus right")

#+Left::Komorebic("move left")
#+Down::Komorebic("move down")
#+Up::Komorebic("move up")
#+Right::Komorebic("move right")
#+Enter::Komorebic("promote")

; =====================================================================
; Container Resize
; =====================================================================
#=::Komorebic("resize-axis horizontal increase")
#-::Komorebic("resize-axis horizontal decrease")
#+=::Komorebic("resize-axis vertical increase")
#+-::Komorebic("resize-axis vertical decrease")

; =====================================================================
; Workspaces Navigation (Workspaces 1..6)
; 1: web, 2: code, 3: term, 4: gaming, 5: discord, 6: spotify
; =====================================================================
#1::SwitchWorkspace(0)
#2::SwitchWorkspace(1)
#3::SwitchWorkspace(2)
#4::SwitchWorkspace(3)
#5::SwitchWorkspace(4)
#6::SwitchWorkspace(5)

#+1::MoveToWorkspace(0)
#+2::MoveToWorkspace(1)
#+3::MoveToWorkspace(2)
#+4::MoveToWorkspace(3)
#+5::MoveToWorkspace(4)
#+6::MoveToWorkspace(5)

#PgDn::{
    Komorebic("cycle-workspace next")
}
#PgUp::{
    Komorebic("cycle-workspace previous")
}

; =====================================================================
; Management / Reload
; =====================================================================
#o::Reload()
#+o::RunHidden('schtasks /run /tn "VibeSetup-Launch-WM"')
