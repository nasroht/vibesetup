"""Validation of the harmonized timeout envelope for local-only miniwin gateway routes."""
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


class TestTimeoutEnvelope(unittest.TestCase):
    def setUp(self):
        self.gateway_text = (REPO_ROOT / "config" / "gateway" / "litellm-config.yaml").read_text(encoding="utf-8")
        with open(REPO_ROOT / "templates" / "configs" / "opencode.json", "r", encoding="utf-8") as f:
            self.opencode_cfg = json.load(f)

    def test_gateway_local_timeouts_and_zero_fallbacks(self):
        models = _parse_gateway_models(self.gateway_text)
        self.assertEqual(set(models), {"vibe-local", "vibe-fast", "vibe-research", "vibe-embed"})
        self.assertEqual(models["vibe-local"]["timeout"], 45)
        self.assertEqual(models["vibe-local"]["stream_timeout"], 15)
        self.assertEqual(models["vibe-fast"]["timeout"], 45)
        self.assertEqual(models["vibe-fast"]["stream_timeout"], 15)
        self.assertEqual(models["vibe-research"]["timeout"], 180)
        self.assertEqual(models["vibe-research"]["stream_timeout"], 45)

        allowed_fails_m = re.search(r"allowed_fails:\s*(\d+)", self.gateway_text)
        self.assertIsNotNone(allowed_fails_m)
        self.assertEqual(int(allowed_fails_m.group(1)), 1)

        cooldown_m = re.search(r"cooldown_time:\s*(\d+)", self.gateway_text)
        self.assertIsNotNone(cooldown_m)
        self.assertEqual(int(cooldown_m.group(1)), 60)

        self.assertNotIn("chatgpt/", self.gateway_text)
        self.assertNotIn("openrouter/", self.gateway_text)
        self.assertNotIn("OPENROUTER_API_KEY", self.gateway_text)
        self.assertIn("fallbacks: []", self.gateway_text)
        self.assertIn("context_window_fallbacks: []", self.gateway_text)
        self.assertIn("content_policy_fallbacks: []", self.gateway_text)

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
