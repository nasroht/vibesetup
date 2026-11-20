from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
AHK_PATH = ROOT / "templates" / "configs" / "komorebi" / "komorebi.ahk"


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


if __name__ == "__main__":
    unittest.main()
