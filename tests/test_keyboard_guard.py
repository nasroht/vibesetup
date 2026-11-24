from pathlib import Path
import re
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUARD_PS1 = ROOT / "templates" / "apps" / "fix-keyboard-and-accessibility.ps1"
TASK_PS1 = ROOT / "templates" / "services" / "register-keyboard-guard-task.ps1"
VBS_PATH = ROOT / "templates" / "configs" / "windows" / "launch_workspaces.vbs"
RENDER_PATH = ROOT / "scripts" / "render_configs.py"
WIN_PS51 = Path(r"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe")


class KeyboardGuardTests(unittest.TestCase):
    def test_powershell_ast_syntax_valid_on_windows_ps51(self):
        if sys.platform != "win32":
            self.skipTest("Windows PowerShell AST validation runs only on Windows")
        if not WIN_PS51.is_file():
            self.skipTest(f"Windows PowerShell 5.1 not found at {WIN_PS51}")

        for script in (GUARD_PS1, TASK_PS1):
            with self.subTest(script=script.name):
                ps_cmd = (
                    f"$errors = $null; $tokens = $null; "
                    f"[void][System.Management.Automation.Language.Parser]::ParseFile('{script}', [ref]$tokens, [ref]$errors); "
                    f"if ($errors -and $errors.Count -gt 0) {{ "
                    f"  $errors | ForEach-Object {{ Write-Error $_.ToString() }}; exit 1 "
                    f"}}"
                )
                proc = subprocess.run(
                    [str(WIN_PS51), "-NoProfile", "-Command", ps_cmd],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(
                    proc.returncode,
                    0,
                    f"PowerShell 5.1 AST parse failed for {script}: {proc.stdout}\n{proc.stderr}",
                )

    def test_fix_keyboard_script_invariants(self):
        text = GUARD_PS1.read_text(encoding="utf-8")
        for required in (
            "[switch]$UserOnly",
            "[switch]$SystemOnly",
            "[switch]$ApplySystem",
            "[switch]$RestartLogonUI",
            "[switch]$CheckOnly",
            "[switch]$Quiet",
            "Registry::HKEY_CURRENT_USER",
            "Registry::HKEY_USERS\\.DEFAULT",
            "Keyboard Layout\\Preload",
            "Keyboard Layout\\Substitutes",
            "Control Panel\\International\\User Profile System Backup",
            "Software\\Microsoft\\CTF\\Assemblies",
            "Software\\Microsoft\\CTF\\SortOrder\\AssemblyItem",
            "0x04140414",
            "0414:00000414",
            "Copy-UserInternationalSettingsToSystem -WelcomeScreen $true -NewUser $true",
            "UnloadKeyboardLayout",
            "Stop-Process -Name \"LogonUI\"",
            '"00000010", "00000011", "00000012", "00000070", "00000071", "00000072"',
            '"506"',
            '"122"',
            '"58"',
        ):
            self.assertIn(required, text)

        # Preserve WindowsOverride (e.g., en-GB) without ever writing/overwriting it.
        self.assertNotRegex(
            text,
            r'Set-ItemProperty[^\n]*WindowsOverride',
            "fix-keyboard-and-accessibility.ps1 must preserve WindowsOverride untouched",
        )

    def test_register_keyboard_guard_task_invariants(self):
        text = TASK_PS1.read_text(encoding="utf-8")
        for required in (
            "#Requires -RunAsAdministrator",
            r"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe",
            "VibeSetup-Keyboard-Guard",
            "NT AUTHORITY\\SYSTEM",
            "-ApplySystem -RestartLogonUI",
            "-SystemOnly -RestartLogonUI",
            "-AtStartup",
            "MSFT_TaskEventTrigger",
            "Microsoft-Windows-WindowsUpdateClient",
            "EventID=19",
            "-CheckOnly",
        ):
            self.assertIn(required, text)

    def test_launch_workspaces_vbs_invokes_keyboard_guard_and_validates(self):
        vbs = VBS_PATH.read_text(encoding="utf-8")
        self.assertIn(r'C:\Scripts\fix-keyboard-and-accessibility.ps1', vbs)
        self.assertIn("-UserOnly -Quiet", vbs)
        self.assertIn(r"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe", vbs)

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

    def test_render_configs_deploys_and_drift_checks_keyboard_guard_scripts(self):
        text = RENDER_PATH.read_text(encoding="utf-8")
        deploy_match = re.search(
            r"def deploy_configs\(\):(?P<body>.*?)^def ",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        drift_match = re.search(
            r"def check_drift\(\):(?P<body>.*?)^def ",
            text,
            flags=re.MULTILINE | re.DOTALL,
        )
        self.assertIsNotNone(deploy_match)
        self.assertIsNotNone(drift_match)

        for name in ("fix-keyboard-and-accessibility.ps1", "register-keyboard-guard-task.ps1"):
            self.assertIn(name, deploy_match.group("body"))
            self.assertIn(name, drift_match.group("body"))


if __name__ == "__main__":
    unittest.main()
