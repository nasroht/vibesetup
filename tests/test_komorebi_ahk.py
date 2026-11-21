from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
AHK_PATH = ROOT / "templates" / "configs" / "komorebi" / "komorebi.ahk"
VBS_PATH = ROOT / "templates" / "configs" / "windows" / "launch_workspaces.vbs"


class KomorebiAhkTests(unittest.TestCase):
    def test_no_100ms_polling_timer(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertNotIn("SetTimer(MaximizeGamingCompanion, 100)", text)

    def test_uses_foreground_winevent_hook_with_cleanup(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        self.assertIn("user32\\SetWinEventHook", text)
        self.assertRegex(
            text,
            r'SetWinEventHook",\s*"UInt",\s*0x0003,\s*"UInt",\s*0x0003',
        )
        self.assertIn("user32\\UnhookWinEvent", text)
        self.assertIn("OnExit(CleanupGamingCompanionHook)", text)

    def test_maximize_gaming_companion_short_circuits_and_caches_wow_check(self):
        text = AHK_PATH.read_text(encoding="utf-8")
        max_match = re.search(
            r"MaximizeGamingCompanion\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(max_match, "MaximizeGamingCompanion function not found")
        max_body = max_match.group("body")

        handled_idx = max_body.find("GamingCompanionHandledHwnd")
        companion_idx = max_body.find("IsGamingCompanionProcess(hwnd)")
        wow_idx = max_body.find("IsWowRunning()")

        self.assertGreaterEqual(handled_idx, 0)
        self.assertGreaterEqual(companion_idx, 0)
        self.assertGreaterEqual(wow_idx, 0)
        self.assertLess(handled_idx, wow_idx)
        self.assertLess(companion_idx, wow_idx)

        wow_match = re.search(
            r"IsWowRunning\(\)\s*\{(?P<body>.*?)^\}",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(wow_match, "IsWowRunning function not found")
        wow_body = wow_match.group("body")
        self.assertIn("GamingCompanionWowCache", wow_body)
        self.assertIn("GamingCompanionWowCheckedTick", wow_body)
        self.assertIn('ProcessExist("Wow.exe")', wow_body)
        self.assertIn('ProcessExist("WowClassic.exe")', wow_body)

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


if __name__ == "__main__":
    unittest.main()
