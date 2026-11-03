"""Unit tests for OpenRouter API key rotation module."""
import datetime
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

REPO_ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = REPO_ROOT / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from vibesetup.tools.openrouter_rotator import (
    KeyMetadata,
    OpenRouterClient,
    OpenRouterKeyRotator,
    main,
)


class TestKeyMetadata(unittest.TestCase):
    def test_expiry_calculations(self):
        fixed_now = datetime.datetime(2026, 11, 2, 20, 0, 0, tzinfo=datetime.timezone.utc)

        # Key expiring in 10 hours
        exp_soon = KeyMetadata(
            hash_id="key1",
            name="soon-key",
            label=None,
            disabled=False,
            limit=10.0,
            limit_remaining=5.0,
            usage=5.0,
            created_at="2026-10-01T00:00:00Z",
            expires_at="2026-11-03T06:00:00Z",
        )
        self.assertAlmostEqual(exp_soon.hours_until_expiry(fixed_now), 10.0)
        self.assertFalse(exp_soon.is_expired(fixed_now))
        self.assertTrue(exp_soon.is_expiring_soon(threshold_hours=24, now=fixed_now))
        self.assertFalse(exp_soon.is_expiring_soon(threshold_hours=5, now=fixed_now))

        # Already expired key
        exp_past = KeyMetadata(
            hash_id="key2",
            name="past-key",
            label=None,
            disabled=False,
            limit=None,
            limit_remaining=None,
            usage=0.0,
            created_at="2026-10-01T00:00:00Z",
            expires_at="2026-11-02T19:00:00Z",
        )
        self.assertTrue(exp_past.is_expired(fixed_now))
        self.assertTrue(exp_past.is_expiring_soon(threshold_hours=24, now=fixed_now))

        # Key with no expiration
        exp_never = KeyMetadata(
            hash_id="key3",
            name="permanent-key",
            label=None,
            disabled=False,
            limit=None,
            limit_remaining=None,
            usage=0.0,
            created_at="2026-10-01T00:00:00Z",
            expires_at=None,
        )
        self.assertIsNone(exp_never.hours_until_expiry(fixed_now))
        self.assertFalse(exp_never.is_expired(fixed_now))
        self.assertFalse(exp_never.is_expiring_soon(threshold_hours=24, now=fixed_now))


class TestOpenRouterClient(unittest.TestCase):
    @patch("urllib.request.urlopen")
    def test_list_keys(self, mock_urlopen):
        mock_response = MagicMock()
        mock_response.read.return_value = json.dumps({
            "data": [
                {
                    "hash": "hash_abc123",
                    "name": "primary-key",
                    "disabled": False,
                    "limit": 50.0,
                    "limit_remaining": 42.5,
                    "usage": 7.5,
                    "created_at": "2026-10-15T12:00:00Z",
                    "expires_at": "2026-11-15T12:00:00Z",
                }
            ]
        }).encode("utf-8")
        mock_response.__enter__.return_value = mock_response
        mock_urlopen.return_value = mock_response

        client = OpenRouterClient(management_key="test-mgmt-key")
        keys = client.list_keys()
        self.assertEqual(len(keys), 1)
        self.assertEqual(keys[0].hash_id, "hash_abc123")
        self.assertEqual(keys[0].limit, 50.0)
        self.assertFalse(keys[0].disabled)

    @patch("urllib.request.urlopen")
    def test_create_key_formats_iso_utc_seconds(self, mock_urlopen):
        captured_requests = []

        def fake_urlopen(req, timeout=30):
            captured_requests.append(req)
            resp = MagicMock()
            resp.read.return_value = json.dumps({
                "data": {
                    "hash": "hash_new456",
                    "key": "sk-or-v1-newsecretkey456",  # gitleaks:allow
                    "name": "rot-key",
                    "expires_at": "2026-12-02T20:00:00Z",
                }
            }).encode("utf-8")
            resp.__enter__.return_value = resp
            return resp

        mock_urlopen.side_effect = fake_urlopen

        client = OpenRouterClient(management_key="test-mgmt-key")
        result = client.create_key(
            name="rot-key",
            limit=25.0,
            expires_at="2026-12-02T20:00:00Z",
        )

        self.assertEqual(result["key"], "sk-or-v1-newsecretkey456")  # gitleaks:allow
        self.assertEqual(len(captured_requests), 1)
        sent_body = json.loads(captured_requests[0].data.decode("utf-8"))
        self.assertEqual(sent_body["name"], "rot-key")
        self.assertEqual(sent_body["limit"], 25.0)
        self.assertEqual(sent_body["expires_at"], "2026-12-02T20:00:00Z")


class TestOpenRouterKeyRotator(unittest.TestCase):
    def test_rotate_key_orchestration(self):
        client = MagicMock()
        client.create_key.return_value = {
            "key": "sk-or-v1-fresh123",  # gitleaks:allow
            "hash": "hash_fresh123",
            "expires_at": "2026-12-02T00:00:00Z",
        }
        client.disable_key.return_value = {"success": True}

        rotator = OpenRouterKeyRotator(client=client)
        res = rotator.rotate_key(
            name="vibe-cloud",
            ttl_days=30,
            limit=15.0,
            old_hash="hash_old789",
            disable_old=True,
        )

        self.assertEqual(res["key"], "sk-or-v1-fresh123")  # gitleaks:allow
        self.assertEqual(res["hash"], "hash_fresh123")
        self.assertEqual(res["old_status"], "disabled")
        client.disable_key.assert_called_once_with("hash_old789")

    def test_update_env_file(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            env_file = Path(tmpdir) / ".env"
            env_file.write_text("SOME_VAR=hello\nOPENROUTER_API_KEY=old-key-val\nOTHER_VAR=world\n", encoding="utf-8")

            OpenRouterKeyRotator.update_env_file(env_file, "sk-or-v1-newrotatedsecret")  # gitleaks:allow

            content = env_file.read_text(encoding="utf-8")
            self.assertIn("OPENROUTER_API_KEY=sk-or-v1-newrotatedsecret", content)  # gitleaks:allow
            self.assertIn("SOME_VAR=hello", content)
            self.assertIn("OTHER_VAR=world", content)

    def test_update_litellm_config_key(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            cfg_file = Path(tmpdir) / "litellm-config.yaml"
            cfg_file.write_text(
                "model_list:\n"
                "  - model_name: cloud-openrouter\n"
                "    litellm_params:\n"
                "      model: openrouter/anthropic/claude-3.5-sonnet\n"
                "      api_key: sk-or-v1-oldkey123456789\n",  # gitleaks:allow
                encoding="utf-8",
            )

            updated = OpenRouterKeyRotator.update_litellm_config_key(cfg_file, "sk-or-v1-brandnewkey999")  # gitleaks:allow
            self.assertTrue(updated)
            content = cfg_file.read_text(encoding="utf-8")
            self.assertIn("api_key: sk-or-v1-brandnewkey999", content)  # gitleaks:allow


class TestCLI(unittest.TestCase):
    @patch.object(OpenRouterKeyRotator, "check_active_keys")
    def test_cli_check(self, mock_check):
        mock_check.return_value = [
            {
                "hash": "hash_1",
                "name": "test-key",
                "disabled": False,
                "limit": 10.0,
                "usage": 2.0,
                "expires_at": "2026-11-20T00:00:00Z",
                "hours_remaining": 400.0,
                "is_expired": False,
                "is_expiring_soon": False,
            }
        ]
        ret = main(["--check"])
        self.assertEqual(ret, 0)
        mock_check.assert_called_once()


if __name__ == "__main__":
    unittest.main()
