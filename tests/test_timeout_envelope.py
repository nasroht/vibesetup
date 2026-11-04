"""Validation of the harmonized timeout envelope and anti-DDoS failover hierarchy."""
from __future__ import annotations

import json
from pathlib import Path
import re
import unittest

REPO_ROOT = Path(__file__).resolve().parents[1]


def _parse_gateway_models(text: str) -> dict[str, dict[str, int | None]]:
    models: dict[str, dict[str, int | None]] = {}
    for block in re.split(r"\n\s*-\s*model_name:\s*", text)[1:]:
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
        self.assertEqual(int(allowed_fails_m.group(1)), 3)

        cooldown_m = re.search(r"cooldown_time:\s*(\d+)", self.gateway_text)
        self.assertIsNotNone(cooldown_m)
        self.assertEqual(int(cooldown_m.group(1)), 15)

        self.assertIn("gpt-sol-developer", models)
        self.assertIn("gpt-sol-architect", models)
        self.assertIn("gpt-astra-specialist", models)
        self.assertIn("gemini-developer", models)
        self.assertIn("gemini-architect", models)

        fallbacks = _parse_router_fallbacks(self.gateway_text)
        self.assertEqual(fallbacks["vibe-fast"], ["vibe-deep", "gemini-developer", "gpt-sol-developer", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-deep"], ["gemini-developer", "gpt-sol-developer", "gemini-architect"])
        self.assertEqual(fallbacks["vibe-research"], ["gemini-developer", "gpt-sol-developer", "gemini-architect"])
        self.assertEqual(fallbacks["gemini-developer"], ["gpt-sol-developer", "gemini-architect"])
        self.assertEqual(fallbacks["gpt-sol-developer"], ["gemini-architect"])

    def test_monotonic_timeout_hierarchy(self):
        opencode_timeout_sec = self.opencode_cfg["provider"]["litellm"]["options"]["timeout"] / 1000
        self.assertEqual(opencode_timeout_sec, 600)

        models = _parse_gateway_models(self.gateway_text)
        gateway_deep_timeout = models["vibe-deep"]["timeout"]
        gateway_deep_stream = models["vibe-deep"]["stream_timeout"]
        gateway_argon_timeout = models["cloud-gemini-argon"]["timeout"]
        gateway_flash_timeout = models["cloud-gemini-flash"]["timeout"]

        lease_match = re.search(r"LEASE_ACQUIRE_TIMEOUT\s*=\s*(\d+)", self.dispatcher_py)
        self.assertIsNotNone(lease_match)
        lease_timeout = int(lease_match.group(1))

        sock_match = re.search(r"UPSTREAM_SOCK_READ_TIMEOUT\s*=\s*(\d+)", self.dispatcher_py)
        self.assertIsNotNone(sock_match)
        sock_timeout = int(sock_match.group(1))

        # Monotonicity checks:
        # 1. Caller timeout (600s) > Gateway vibe-deep timeout (360s)
        self.assertGreater(opencode_timeout_sec, gateway_deep_timeout)
        # 2. Gateway vibe-deep timeout (360s) > Gateway stream timeout (270s)
        self.assertGreater(gateway_deep_timeout, gateway_deep_stream)
        # 3. Gateway stream timeout (270s) > Dispatcher socket read timeout (260s)
        self.assertGreater(gateway_deep_stream, sock_timeout)
        # 4. Dispatcher socket read timeout (260s) > Cold JIT swap timeout (180s)
        self.assertGreater(sock_timeout, 180)
        # 5. Cold swap (180s) > Busy lease wait (15s)
        self.assertGreater(180, lease_timeout)
        self.assertEqual(lease_timeout, 15)

        # Cloud hierarchy checks:
        self.assertGreater(opencode_timeout_sec, gateway_argon_timeout)
        self.assertGreater(gateway_argon_timeout, gateway_flash_timeout)


if __name__ == "__main__":
    unittest.main()
