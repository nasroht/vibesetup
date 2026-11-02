"""Offline bundle/regeneration checks; never import or execute deployment code."""
import ast
import os
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class GuardBundleTests(unittest.TestCase):
    def test_generated_miniwin_wrapper_delegates_and_fails_closed(self):
        tree = ast.parse((ROOT / 'scripts/render_configs.py').read_text(encoding='utf-8'))
        fn = next(n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name == 'render_vram_guard')
        with tempfile.TemporaryDirectory(dir=ROOT / 'archive/overnight/architecture-confidence/evidence') as tmp:
            ns = {'os': os, 'TEMPLATES_DIR': tmp}
            exec(compile(ast.Module(body=[fn], type_ignores=[]), 'isolated-guard-renderer', 'exec'), ns)
            ns['render_vram_guard']({'name': 'miniwin'})
            text = Path(tmp, 'vram-guard-miniwin.ps1').read_text()
            self.assertIn('$ErrorActionPreference = "Stop"', text)
            self.assertIn('& "$PSScriptRoot/gpu-guard.ps1"', text)
            self.assertNotIn('lms ', text)
            with self.assertRaises(ValueError):
                ns['render_vram_guard']({'name': 'archived-other'})

    def test_both_deployment_paths_include_complete_bundle(self):
        tree = ast.parse((ROOT / 'scripts/render_configs.py').read_text(encoding='utf-8'))
        bundle = next(ast.literal_eval(n.value) for n in ast.walk(tree)
                      if isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'win_files' for t in n.targets))
        required = {'gpu-guard.ps1', 'guard-lifecycle.ps1', 'guard.miniwin.json', 'vram-guard.ps1'}
        self.assertTrue(required <= set(bundle))
        setup = (ROOT / 'adapters/os-windows/setup.ps1').read_text(encoding='utf-8')
        for name in required:
            self.assertIn("'" + name + "'", setup)
            self.assertTrue((ROOT / 'templates/guards' / name).is_file())

    def test_compatibility_paths_cannot_restore_old_loop(self):
        for name in ('vram-guard.ps1', 'vram-guard-miniwin.ps1'):
            text = (ROOT / 'templates/guards' / name).read_text(encoding='utf-8')
            self.assertIn('& "$PSScriptRoot/gpu-guard.ps1"', text)
            self.assertNotIn('lms ', text)
            self.assertNotIn('while (', text)
            self.assertNotIn('Invoke-Expression', text)


if __name__ == '__main__':
    unittest.main()
