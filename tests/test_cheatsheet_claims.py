import ast
import json
from pathlib import Path
import re
import unittest

ROOT=Path(__file__).resolve().parents[1]


class VerifiedClaims(unittest.TestCase):
    def test_all_views_use_current_context_without_false_fallback_or_eviction(self):
        for name in ['cheatsheet-mac.py','cheatsheet.ps1','cheatsheet.json','cheatsheet.html']:
            text=(ROOT/'templates/apps'/name).read_text(encoding='utf-8')
            with self.subTest(name=name):
                self.assertIn('24,576-token context',text)
                self.assertNotRegex(text,r'(?i)(?:16k|32k) context|~\d+(?:\.\d+)? tok/s|automatic Gemini|falls back to Gemini|cloud parachute|Evicts Qwen|60s lazy recovery')
                self.assertIn('no automatic cloud fallback' if name!='cheatsheet.json' else 'no cloud fallback',text)
    def test_python_and_json_parse_without_running_ui(self):
        ast.parse((ROOT/'templates/apps/cheatsheet-mac.py').read_text())
        json.loads((ROOT/'templates/apps/cheatsheet.json').read_text())


if __name__=='__main__':unittest.main()
