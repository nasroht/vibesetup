import ast
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class VerifiedClaims(unittest.TestCase):
    def test_native_hud_exposes_the_approved_routing(self):
        hud = (ROOT / 'templates/configs/komorebi/komorebi.ahk').read_text(encoding='utf-8')
        for alias in ('vibe-fast', 'gpt-sol-developer', 'gpt-sol-architect',
                      'gemini-developer', 'gemini-architect', 'vibe-research'):
            self.assertIn(alias, hud)
        self.assertIn('24,576-token context', hud)
        self.assertIn('Qwen → Sol Medium → Gemini Flash → Gemini Argon', hud)
        self.assertIn('Tavily basic → Sol High', hud)
        self.assertIn('$#SC056::ToggleHUD()', hud)
        self.assertIn('HUD_Gui.OnEvent("Escape", (*) => ToggleHUD())', hud)

    def test_only_the_native_hud_owns_the_windows_cheatsheet_shortcut(self):
        whkd = (ROOT / 'templates/configs/komorebi/whkdrc').read_text(encoding='utf-8')
        self.assertNotRegex(whkd, r'(?m)^win\s*\+.*:.*cheatsheet')
        self.assertFalse((ROOT / 'templates/apps/cheatsheet.ps1').exists(), 'cheatsheet.ps1')
        self.assertNotIn('cheatsheet.ps1', (ROOT / 'scripts/render_configs.py').read_text(encoding='utf-8'))
        gui = (ROOT / 'templates/apps/vibe-gui.ps1').read_text(encoding='utf-8')
        self.assertNotIn('BtnCheatsheet', gui)
        self.assertNotIn('cheatsheet.html', gui)

    def test_mac_cheatsheet_python_and_json_parse_without_running_ui(self):
        ast.parse((ROOT / 'templates/apps/cheatsheet-mac.py').read_text(encoding='utf-8'))
        json.loads((ROOT / 'templates/apps/cheatsheet.json').read_text(encoding='utf-8'))


if __name__=='__main__':unittest.main()
