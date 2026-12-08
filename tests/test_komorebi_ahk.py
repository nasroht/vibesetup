import json
from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
AHK_PATH = ROOT / "templates" / "configs" / "komorebi" / "komorebi.ahk"
KOMOBI_JSON_PATH = ROOT / "templates" / "configs" / "komorebi" / "komorebi.json"
VBS_PATH = ROOT / "templates" / "configs" / "windows" / "launch_workspaces.vbs"
VIBE_DECK_PATH = ROOT / "templates" / "apps" / "vibe-deck.ps1"
YASB_CFG_PATH = ROOT / "templates" / "configs" / "yasb" / "config.yaml"
YASB_CSS_PATH = ROOT / "templates" / "configs" / "yasb" / "styles.css"


class KomorebiAhkTests(unittest.TestCase):
    def test_maximize_gaming_companion_is_retired(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertNotIn("SetTimer(MaximizeGamingCompanion", text)
        self.assertNotIn("MaximizeGamingCompanion(", text)

    def test_komorebi_json_ultrawide_4_workspaces_and_defaults(self):
        cfg = json.loads(KOMOBI_JSON_PATH.read_text(encoding="utf-8"))

        layout_defaults = cfg["layout_defaults"]
        self.assertEqual(
            layout_defaults["UltrawideVerticalStack"]["layout_options"]["column_ratios"],
            [0.5, 0.25],
        )
        self.assertEqual(
            layout_defaults["Scrolling"]["layout_options"]["scrolling"],
            {"columns": 3, "center_focused_column": True},
        )

        monitor = cfg["monitors"][0]
        self.assertEqual(monitor["window_based_work_area_offset_limit"], 1)
        self.assertEqual(
            monitor["window_based_work_area_offset"],
            {"left": 840, "top": 0, "right": 1680, "bottom": 0},
        )

        workspaces = monitor["workspaces"]
        self.assertEqual([w["name"] for w in workspaces], ["web", "code", "gaming", "media"])
        for ws in workspaces:
            self.assertNotIn("workspace_rules", ws)
            self.assertEqual(ws["layout"], "UltrawideVerticalStack")
            self.assertNotIn("work_area_offset_rules", ws)
            self.assertNotIn("layout_options_rules", ws)
            if ws["name"] == "gaming":
                self.assertFalse(ws["tile"])
                self.assertTrue(ws["float_override"])
                self.assertFalse(ws["apply_window_based_work_area_offset"])
            else:
                self.assertTrue(ws["apply_window_based_work_area_offset"])

        floating_ids = {entry["id"] for entry in cfg["floating_applications"]}
        for launcher_id in (
            "steam.exe",
            "steamwebhelper.exe",
            "SDL_app",
            "Battle.net.exe",
            "Playnite.DesktopApp.exe",
            "XboxPcApp.exe",
            "EpicGamesLauncher.exe",
            "upc.exe",
            "UbisoftConnect.exe",
            "CurseForge.exe",
            "XboxPcAppFT.exe",
            "EADesktop.exe",
        ):
            self.assertNotIn(launcher_id, floating_ids)
        for game_id in ("wow.exe", "WowClassic.exe", "exefile.exe"):
            self.assertIn(game_id, floating_ids)

        gaming_rules = workspaces[2]["initial_workspace_rules"]
        for expected_rule in (
            {"kind": "Exe", "id": "Playnite.DesktopApp.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "XboxPcApp.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EpicGamesLauncher.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "upc.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "UbisoftConnect.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "exefile.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "CurseForge.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "XboxPcAppFT.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EADesktop.exe", "matching_strategy": "Equals"},
        ):
            self.assertIn(expected_rule, gaming_rules)

        for tray_rule in (
            {"kind": "Exe", "id": "Playnite.DesktopApp.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EpicGamesLauncher.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "upc.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "CurseForge.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EADesktop.exe", "matching_strategy": "Equals"},
        ):
            self.assertIn(tray_rule, cfg["tray_and_multi_window_applications"])

        self.assertEqual(
            cfg["manage_rules"],
            [
                [
                    {"kind": "Exe", "id": "Spotify.exe", "matching_strategy": "Equals"},
                    {"kind": "Class", "id": "Chrome_WidgetWin_1", "matching_strategy": "Equals"},
                ]
            ],
        )
        for ignore_rule in (
            {"kind": "Class", "id": "IME", "matching_strategy": "Equals"},
            {"kind": "Class", "id": "MSCTFIME UI", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "PlayniteAchievementsHelper.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "SeleneHelper.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "XboxPcTray.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EOSOverlayRenderer-Win64-Shipping.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EOSOverlayRenderer-Win32-Shipping.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "EpicOnlineServicesUIHelper.exe", "matching_strategy": "Equals"},
            {"kind": "Exe", "id": "UniPlaySongVisualizer.exe", "matching_strategy": "Equals"},
        ):
            self.assertIn(ignore_rule, cfg["ignore_rules"])

    def test_komorebi_ahk_ultrawide_workspaces_hotkeys_and_hud(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertIn('WorkspaceNames := ["1:web", "2:code", "3:gaming", "4:media"]', text)
        self.assertIn(
            '["Playnite.DesktopApp.exe", "Battle.net.exe", "steam.exe", "XboxPcApp.exe", "XboxPcAppFT.exe", "EpicGamesLauncher.exe", "upc.exe", "EADesktop.exe", "CurseForge.exe", "wow.exe", "WowClassic.exe", "exefile.exe"]',
            text,
        )
        self.assertIn("$#+f::ToggleSoloWidth()", text)
        self.assertIn("$#+l::ToggleUltrawideScrolling()", text)
        self.assertIn("$#b::ToggleStatusBar()", text)
        self.assertIn('$#+Enter::Komorebic("promote-swap")', text)
        self.assertNotIn('$#+Enter::Komorebic("promote")', text)
        self.assertNotRegex(text, r"(?m)^\$#\+s::")

        toggle_bar_match = re.search(
            r"ToggleStatusBar\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(toggle_bar_match, "ToggleStatusBar function not found")
        toggle_bar_body = toggle_bar_match.group("body")
        self.assertIn("ShowStatusBar(5000)", toggle_bar_body)
        self.assertIn("HideStatusBar()", toggle_bar_body)
        self.assertIn("ShowStatusBar(", text)
        self.assertIn("HideStatusBar(", text)
        self.assertIn("PollStatusBarHover(", text)
        self.assertIn("show-bar", text)
        self.assertIn("hide-bar", text)
        self.assertIn("SetTimer(PollStatusBarHover, 150)", text)

        move_ws_match = re.search(
            r"MoveToWorkspace\(idx\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(move_ws_match, "MoveToWorkspace function not found")
        move_ws_body = move_ws_match.group("body")
        self.assertIn("IsWindowFloatingInKomorebi(fgHwnd)", move_ws_body)
        self.assertIn('KomorebicWait("toggle-float")', move_ws_body)
        self.assertIn('Komorebic("move-to-workspace " . idx)', move_ws_body)
        self.assertIn("CurrentWorkspaceIdx := idx", move_ws_body)

        capture_match = re.search(
            r"RunCommandCapture\(cmdLine\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(capture_match, "RunCommandCapture function not found")
        self.assertIn("0x08000000", capture_match.group("body"))

        float_detect_match = re.search(
            r"IsWindowFloatingInKomorebi\(hwnd\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(float_detect_match, "IsWindowFloatingInKomorebi function not found")
        self.assertIn('"floating_windows"', float_detect_match.group("body"))

        for preset_binding in (
            '$#!Up::SetUltrawidePreset("balanced"',
            '$#!Down::SetUltrawidePreset("wide"',
            '$#!Left::SetUltrawidePreset("thirds"',
            '$#!Right::SetUltrawidePreset("dual"',
        ):
            self.assertIn(preset_binding, text)

        for helper_token in (
            "GetUltrawidePresetSpec(",
            "ApplyWorkspacePreset(",
            "SyncFocusedWorkspaceLayout(",
            "JsonParse(",
            "SetWinEventHook",
            "workspace-work-area-offset",
            "KomorebicWait(",
        ):
            self.assertIn(helper_token, text)

        self.assertNotIn('Komorebic("change-layout', text)
        self.assertNotIn('Komorebic("layout-ratios', text)
        self.assertNotIn('Komorebic("scrolling-layout-columns', text)

        quake_hwnd_match = re.search(
            r"GetQuakeHwnd\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(quake_hwnd_match, "GetQuakeHwnd function not found")
        self.assertNotIn("winY <= 20", quake_hwnd_match.group("body"))

        toggle_quake_match = re.search(
            r"ToggleQuake\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(toggle_quake_match, "ToggleQuake function not found")
        toggle_quake_body = toggle_quake_match.group("body")
        self.assertIn('WinWait("Quake Terminal ahk_class CASCADIA_HOSTING_WINDOW_CLASS"', toggle_quake_body)
        self.assertIn("PositionQuakeWindow(", toggle_quake_body)

        retile_match = re.search(
            r"RetileWorkspace\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(retile_match, "RetileWorkspace function not found")
        self.assertNotIn("enforce-workspace-rules", retile_match.group("body"))

        hud_match = re.search(
            r"ToggleHUD\(\*\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(hud_match, "ToggleHUD function not found")
        hud_body = hud_match.group("body")
        self.assertIn("Win + 1..4", hud_body)
        self.assertIn("Win + Shift + F", hud_body)
        self.assertIn("Win + Shift + L", hud_body)
        self.assertIn("Win + B", hud_body)
        self.assertIn("Peek YASB Bar (5s)", hud_body)
        self.assertIn("Swap with Center (Master)", hud_body)

    def test_vibe_deck_and_yasb_ultrawide_config(self):
        deck = VIBE_DECK_PATH.read_text(encoding="utf-8")
        self.assertIn("focus-workspace 3", deck)
        self.assertNotIn("focus-workspace 5", deck)
        self.assertNotIn("enforce-workspace-rules", deck)

        yasb = YASB_CFG_PATH.read_text(encoding="utf-8")
        self.assertIn('left: ["komorebi_workspaces", "komorebi_layout", "komorebi_animation"]', yasb)
        self.assertRegex(yasb, r"(?m)^\s+width:\s*3440\s*$")
        self.assertRegex(yasb, r"(?m)^\s+always_on_top:\s*true\s*$")
        self.assertRegex(yasb, r"(?m)^\s+windows_app_bar:\s*false\s*$")
        self.assertRegex(yasb, r"(?m)^\s+hide_on_fullscreen:\s*true\s*$")
        self.assertRegex(yasb, r"(?m)^\s+auto_hide:\s*false\s*$")
        self.assertRegex(yasb, r'(?m)^\s+border_color:\s*"None"\s*$')
        self.assertRegex(yasb, r'(?m)^\s+type:\s*"fade"\s*$')
        self.assertIn("mouse_battery", yasb)
        self.assertIn("keyboard_battery", yasb)
        self.assertIn('type: "yasb.custom.CustomWidget"', yasb)
        self.assertIn("vibe-mouse-battery.exe", yasb)
        self.assertIn("vibe-keyboard-battery.exe", yasb)
        self.assertIn('label: "󰕾 {level}"', yasb)
        self.assertIn('label_alt: "󰕾 {level}"', yasb)
        self.assertNotIn("{level}%", yasb)

        anim_match = re.search(
            r"(?ms)^  komorebi_animation:\s*\n(?P<body>.*?)(?=^\s{2}[a-zA-Z0-9_]+:|\Z)",
            yasb,
        )
        self.assertIsNotNone(anim_match, "komorebi_animation widget block not found")
        anim_body = anim_match.group("body")
        self.assertIn('type: "yasb.home.HomeWidget"', anim_body)
        self.assertRegex(anim_body, r"(?m)^\s+system_menu:\s*false\s*$")
        self.assertRegex(anim_body, r"(?m)^\s+power_menu:\s*false\s*$")
        self.assertRegex(anim_body, r'(?m)^\s+border_color:\s*"None"\s*$')
        for preset_id in ("none", "snappy", "lgug2z", "springy"):
            entry_pattern = (
                rf'command:\s*"C:/Scripts/vibe-komorebi-anim\.exe"\s*\n'
                rf'\s+args:\s*\["set",\s*"{preset_id}"\]\s*\n'
                rf'\s+shell:\s*false\s*\n'
                rf'\s+show_window:\s*false'
            )
            self.assertRegex(anim_body, entry_pattern)

        css = YASB_CSS_PATH.read_text(encoding="utf-8")
        bar_match = re.search(r"\.yasb-bar\s*\{(?P<body>.*?)\}", css, flags=re.DOTALL)
        self.assertIsNotNone(bar_match, ".yasb-bar rule not found")
        self.assertIn("border: none;", bar_match.group("body"))
        self.assertIn(".keyboard-battery-widget", css)
        self.assertIn(".mouse-battery-widget", css)
        self.assertIn(".home-widget", css)
        self.assertIn(".home-menu", css)
        active_ws_match = re.search(r"\.ws-btn\.active\s*\{(?P<body>.*?)\}", css, flags=re.DOTALL)
        self.assertIsNotNone(active_ws_match, ".ws-btn.active rule not found")
        self.assertNotIn("background-color: #89b4fa;", active_ws_match.group("body"))

    def test_komorebic_check_when_installed_on_windows(self):
        if sys.platform != "win32":
            self.skipTest("komorebic check runs only on Windows")
        komorebic = Path(r"C:\Program Files\komorebi\bin\komorebic.exe")
        if not komorebic.is_file():
            self.skipTest(f"komorebic.exe not installed at {komorebic}")
        proc = subprocess.run(
            [str(komorebic), "check", "-k", str(KOMOBI_JSON_PATH)],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(
            proc.returncode,
            0,
            f"komorebic check failed (exit {proc.returncode}): {proc.stdout}\n{proc.stderr}",
        )

    def test_autohotkey_validate_when_installed_on_windows(self):
        if sys.platform != "win32":
            self.skipTest("AutoHotkey64.exe validation runs only on Windows")
        ahk_exe = Path.home() / "scoop" / "apps" / "autohotkey" / "current" / "v2" / "AutoHotkey64.exe"
        if not ahk_exe.is_file():
            self.skipTest(f"AutoHotkey64.exe not installed at {ahk_exe}")
        proc = subprocess.run(
            [str(ahk_exe), "/validate", str(AHK_PATH)],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(
            proc.returncode,
            0,
            f"AutoHotkey /validate failed (exit {proc.returncode}): {proc.stdout}\n{proc.stderr}",
        )

    def test_win_shift_o_uses_in_process_recovery_without_schtasks(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertIn("$#+o::LaunchOrRecoverWM()", text)
        self.assertNotIn('schtasks /run /tn "VibeSetup-Launch-WM"', text)

    def test_ensure_komorebi_running_foreground_handoff_and_stale_socket_cleanup(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        match = re.search(
            r"EnsureKomorebiRunning\(isManual := false\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(match, "EnsureKomorebiRunning function not found")
        body = match.group("body")
        self.assertIn("komorebi.sock", body)
        self.assertIn("FileDelete(sockPath)", body)
        self.assertIn("VibeKomorebiBootstrap", body)
        self.assertIn("user32\\AllowSetForegroundWindow", body)
        self.assertIn('Run(\'"\' . komoExe . \'" --clean-state', body)
        self.assertNotIn("cmd.exe", body)

    def test_bootstrap_uses_bounded_one_shot_backoff(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        match = re.search(
            r"BootstrapKomorebiOnStartup\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(match, "BootstrapKomorebiOnStartup function not found")
        body = match.group("body")
        self.assertIn("delays := [2000, 4000, 8000, 15000]", body)
        self.assertIn("SetTimer(BootstrapKomorebiOnStartup, -delays[attempt])", body)
        self.assertIn("SetTimer(BootstrapKomorebiOnStartup, -800)", text)

    def test_launch_workspaces_vbs_hardening_and_validation(self):
        vbs = VBS_PATH.read_text(encoding="utf-8")
        self.assertIn('komoSock = localAppData & "\\komorebi\\komorebi.sock"', vbs)
        self.assertIn("fso.DeleteFile komoSock, True", vbs)
        self.assertIn("If ahkLaunched And startupAttempt <= 4 Then", vbs)
        self.assertIn('start --clean-state --config', vbs)
        self.assertIn("vibe-komorebi-anim.exe", vbs)
        self.assertIn('apply"', vbs)
        self.assertIn('nitshiftExe = "C:\\Scripts\\nitshift.exe"', vbs)
        self.assertIn("nitshift.exe", vbs)
        if sys.platform != "win32":
            self.skipTest("cscript VBScript validation runs only on Windows")
        proc = subprocess.run(
            ["cscript", "//Nologo", str(VBS_PATH), "/validate"],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(
            proc.returncode,
            0,
            f"cscript /validate failed (exit {proc.returncode}): {proc.stdout}\n{proc.stderr}",
        )

    def test_komorebi_ahk_animation_osd_startup_and_hover_safety(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertIn("ApplySavedAnimationPreset()", text)
        self.assertIn("OnMessage(0x8003, HandleAnimationPresetOSD)", text)
        self.assertIn("OnMessage(0x8004, HandleNitshiftOSD)", text)
        self.assertIn('nitshiftExe := "C:\\Scripts\\nitshift.exe"', text)
        self.assertIn("SetTimer(EnsureCompanionDaemons, -1000)", text)
        self.assertIn("user32\\WindowFromPoint", text)


if __name__ == "__main__":
    unittest.main()
