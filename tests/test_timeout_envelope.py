"""Validation of the harmonized timeout envelope and anti-DDoS failover hierarchy."""
from __future__ import annotations

import json
from pathlib import Path
import re
import unittest

REPO_ROOT = Path(__file__).resolve().parents[1]


def _parse_gateway_models(text: str) -> dict[str, dict[str, int | None]]:
    models: dict[str, dict[str, int | None]] = {}
    for block in re.split(r"\n\s*-\s*model_name:\s*", text.split("\ngeneral_settings:")[0])[1:]:
        lines = block.strip().splitlines()
        name = lines[0].strip()
        timeout_m = re.search(r"(?<!stream_)timeout:\s*(\d+)", block)
        stream_m = re.search(r"stream_timeout:\s*(\d+)", block)
        models[name] = {
            "timeout": int(timeout_m.group(1)) if timeout_m else None,
            "stream_timeout": int(stream_m.group(1)) if stream_m else None,
        }
    return models


def _parse_router_fallbacks(text: str) -> dict[str, list[str]]:
    fallbacks: dict[str, list[str]] = {}
    fb_section = text.split("fallbacks:")[1].split("context_window_fallbacks:")[0]
    for m in re.finditer(r"-\s*([a-zA-Z0-9_-]+):\s*\[(.*?)\]", fb_section):
        k = m.group(1)
        raw_items = m.group(2)
        items = [s.strip().strip("\"'") for s in raw_items.split(",") if s.strip()]
        fallbacks[k] = items
    return fallbacks


class TestTimeoutEnvelope(unittest.TestCase):
    def setUp(self):
        self.gateway_text = (REPO_ROOT / "config" / "gateway" / "litellm-config.yaml").read_text(encoding="utf-8")
        with open(REPO_ROOT / "templates" / "configs" / "opencode.json", "r", encoding="utf-8") as f:
            self.opencode_cfg = json.load(f)
        self.dispatcher_py = (REPO_ROOT / "templates" / "services" / "mac-model-dispatcher.py").read_text(encoding="utf-8")

    def test_gateway_cloud_timeouts_and_fallbacks(self):
        models = _parse_gateway_models(self.gateway_text)
        self.assertIn("cloud-gemini-flash", models)
        self.assertIn("cloud-gemini-argon", models)
        self.assertNotIn("cloud-gemini-flash-37", models)
        self.assertNotIn("cloud-gemini-flash-36", models)
        self.assertNotIn("cloud-gemini-flash-35", models)

        self.assertEqual(models["cloud-gemini-flash"]["timeout"], 90)
        self.assertEqual(models["cloud-gemini-argon"]["timeout"], 180)

        allowed_fails_m = re.search(r"allowed_fails:\s*(\d+)", self.gateway_text)
        self.assertIsNotNone(allowed_fails_m)
        self.assertEqual(int(allowed_fails_m.group(1)), 1)

        cooldown_m = re.search(r"cooldown_time:\s*(\d+)", self.gateway_text)
        self.assertIsNotNone(cooldown_m)
        self.assertEqual(int(cooldown_m.group(1)), 60)

        self.assertIn("vibe-local", models)
        self.assertIn("vibe-fast", models)
        self.assertIn("vibe-coding", models)
        self.assertIn("vibe-review", models)
        self.assertIn("vibe-reasoning", models)
        self.assertIn("gpt-sol-developer", models)
        self.assertIn("gpt-sol-architect", models)
        self.assertIn("gpt-astra-specialist", models)
        self.assertIn("gemini-developer", models)
        self.assertIn("gemini-architect", models)
        self.assertNotIn("chatgpt/", self.gateway_text)

        fallbacks = _parse_router_fallbacks(self.gateway_text)
        self.assertEqual(fallbacks["vibe-local"], ["gemini-developer", "vibe-coding", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-fast"], ["gemini-developer", "vibe-coding", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-coding"], ["gemini-developer", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-review"], ["vibe-coding", "gemini-developer", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-reasoning"], ["vibe-review", "vibe-coding", "gemini-developer", "gemini-architect"])
        self.assertNotIn("vibe-deep", models)
        self.assertIn("vibe-research", models)
        self.assertNotIn("vibe-research", fallbacks)
        self.assertEqual(fallbacks["gemini-developer"], ["gemini-architect"])
        self.assertEqual(fallbacks["gpt-sol-developer"], ["gemini-developer", "gemini-architect"])
        def visit(node, path):
            self.assertNotIn(node, path, "Fallback cycle: " + str(path + [node]))
            for target in fallbacks.get(node, []):
                self.assertIn(target, models)
                visit(target, path + [node])
        for node in fallbacks:
            visit(node, [])

    def test_monotonic_timeout_hierarchy(self):
        caller = self.opencode_cfg["provider"]["litellm"]["options"]["timeout"] / 1000
        models = _parse_gateway_models(self.gateway_text)
        gateway_timeout = int(re.search(r"request_timeout:\s*(\d+)", self.gateway_text).group(1))
        self.assertGreater(caller, gateway_timeout)
        for alias, values in models.items():
            if values["timeout"] is not None:
                self.assertGreater(gateway_timeout, values["timeout"], alias)
            if values["stream_timeout"] is not None:
                self.assertGreater(values["timeout"], values["stream_timeout"], alias)


if __name__ == "__main__":
    unittest.main()
