"""Offline migration regression checks; no installed clients or services are changed."""
import importlib.util
import json
import re
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("routing_renderer", ROOT / "scripts/render_configs.py")
renderer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(renderer)
PRIMARY = {"vibe-fast", "vibe-research", "gpt-sol-developer", "gpt-sol-architect", "gemini-developer", "gemini-architect"}
SPECIALISTS = {"vibe-local", "vibe-coding", "vibe-review", "vibe-reasoning"}
PREFIXED = {"subs-gpt-developer", "subs-gpt-architect", "subs-gpt-specialist", "cred-gemini-developer", "cred-gemini-architect"}


class MiniwinMigration(unittest.TestCase):
    def test_all_registry_copies_preserve_six_roles(self):
        source = (ROOT / "config/gateway/litellm-config-miniwin.yaml").read_text()
        models = set(re.findall(r"model_name: ([\w-]+)", source))
        self.assertTrue(PRIMARY <= models)
        self.assertTrue(SPECIALISTS <= models)
        self.assertTrue(PREFIXED <= models)
        self.assertNotIn("vibe-deep", models)
        self.assertNotIn("chatgpt/", source)
        self.assertIn("model: openrouter/perplexity/sonar", source)
        self.assertIn("api_key: os.environ/OPENROUTER_API_KEY", source)
        for relative in ("templates/configs/litellm-config-miniwin.yaml", "templates/configs/litellm-config.yaml", "config/gateway/litellm-config.yaml", "adapters/apps/litellm/litellm-config.yaml"):
            with self.subTest(relative=relative):
                self.assertEqual((ROOT / relative).read_text(), source)

    def test_regeneration_uses_miniwin_for_every_model(self):
        with tempfile.TemporaryDirectory() as tmp:
            configs = Path(tmp) / "configs"
            configs.mkdir()
            with patch.object(renderer, "TEMPLATES_DIR", tmp):
                nodes = renderer.load_inventory()
                renderer.render_continue_config(nodes)
                renderer.render_opencode_config(nodes)
                renderer.render_aichat_config(nodes)
                renderer.render_mods_config(nodes)
            endpoint = "http://100.96.121.73:4000/v1"
            oc = json.loads((configs / "opencode.json").read_text())
            self.assertEqual(oc["provider"]["litellm"]["options"]["baseURL"], endpoint)
            self.assertEqual(oc["model"], "litellm/vibe-fast")
            self.assertTrue((PRIMARY - {"vibe-research"}) <= oc["provider"]["litellm"]["models"].keys())
            self.assertTrue(SPECIALISTS <= oc["provider"]["litellm"]["models"].keys())
            self.assertTrue(PREFIXED <= oc["provider"]["litellm"]["models"].keys())
            self.assertNotIn("vibe-research", oc["provider"]["litellm"]["models"])
            cont = (configs / "continue-config.yaml").read_text()
            self.assertTrue(PRIMARY <= set(re.findall(r"model: ([\w-]+)", cont)))
            self.assertTrue(SPECIALISTS <= set(re.findall(r"model: ([\w-]+)", cont)))
            self.assertTrue(PREFIXED <= set(re.findall(r"model: ([\w-]+)", cont)))
            self.assertEqual(set(re.findall(r"apiBase: (\S+)", cont)), {endpoint})
            ai = (configs / "aichat-config.yaml").read_text()
            self.assertIn("api_base: " + endpoint, ai)
            self.assertTrue(PRIMARY <= set(re.findall(r"name: ([\w-]+)", ai)))
            self.assertTrue(SPECIALISTS <= set(re.findall(r"name: ([\w-]+)", ai)))
            self.assertTrue(PREFIXED <= set(re.findall(r"name: ([\w-]+)", ai)))
            mods = (configs / "mods.yml").read_text()
            self.assertIn("base-url: " + endpoint, mods)
            self.assertTrue(PRIMARY <= set(re.findall(r"^      ([\w-]+):", mods, re.M)))
            self.assertTrue(SPECIALISTS <= set(re.findall(r"^      ([\w-]+):", mods, re.M)))
            self.assertTrue(PREFIXED <= set(re.findall(r"^      ([\w-]+):", mods, re.M)))

    def test_drift_check_does_not_regenerate_files(self):
        with patch.object(sys, "argv", ["render_configs.py", "--check-drift"]), patch.object(renderer, "check_drift", return_value=1), patch.object(renderer, "load_inventory", side_effect=AssertionError("read-only drift check attempted generation")):
            with self.assertRaises(SystemExit) as stopped:
                renderer.main()
            self.assertEqual(stopped.exception.code, 1)
