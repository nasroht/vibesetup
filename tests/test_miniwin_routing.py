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
LOCAL_MODELS = {"vibe-local", "vibe-fast", "vibe-research", "vibe-embed"}


class MiniwinMigration(unittest.TestCase):
    def test_all_registry_copies_preserve_local_models(self):
        source = (ROOT / "config/gateway/litellm-config-miniwin.yaml").read_text()
        models = set(re.findall(r"model_name: ([\w-]+)", source))
        self.assertEqual(models, LOCAL_MODELS)
        self.assertNotIn("vibe-deep", models)
        self.assertNotIn("chatgpt/", source)
        self.assertNotIn("openrouter/", source)
        self.assertNotIn("OPENROUTER_API_KEY", source)
        self.assertIn("model: openai/gpt-oss-20b", source)
        self.assertIn("model: openai/unsloth/gemma-4-26b-a4b-it", source)
        for relative in ("templates/configs/litellm-config-miniwin.yaml", "templates/configs/litellm-config.yaml", "config/gateway/litellm-config.yaml", "adapters/apps/litellm/litellm-config.yaml"):
            with self.subTest(relative=relative):
                self.assertEqual((ROOT / relative).read_text(), source)

    def test_regeneration_uses_miniwin_for_every_local_model(self):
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
            self.assertEqual(set(oc["provider"]["litellm"]["models"].keys()), {"vibe-local", "vibe-fast"})
            self.assertNotIn("vibe-research", oc["provider"]["litellm"]["models"])
            cont = (configs / "continue-config.yaml").read_text()
            self.assertEqual(set(re.findall(r"model: ([\w-]+)", cont)), LOCAL_MODELS)
            self.assertEqual(set(re.findall(r"apiBase: (\S+)", cont)), {endpoint})
            ai = (configs / "aichat-config.yaml").read_text()
            self.assertIn("api_base: " + endpoint, ai)
            self.assertEqual(set(re.findall(r"name: ([\w-]+)", ai)), {"litellm", "vibe-local", "vibe-fast", "vibe-research"})
            mods = (configs / "mods.yml").read_text()
            self.assertIn("base-url: " + endpoint, mods)
            self.assertEqual(set(re.findall(r"^      ([\w-]+):", mods, re.M)), {"vibe-local", "vibe-fast", "vibe-research"})

    def test_drift_check_does_not_regenerate_files(self):
        with patch.object(sys, "argv", ["render_configs.py", "--check-drift"]), patch.object(renderer, "check_drift", return_value=1), patch.object(renderer, "load_inventory", side_effect=AssertionError("read-only drift check attempted generation")):
            with self.assertRaises(SystemExit) as stopped:
                renderer.main()
            self.assertEqual(stopped.exception.code, 1)
