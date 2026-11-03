"""OpenRouter API key rotation and lifecycle management.

Provides automated inspection, provisioning, and rotation of OpenRouter API keys
prior to expiry, with synchronization for environment variables and LiteLLM configs.
"""
from __future__ import annotations

import argparse
import datetime
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional


OPENROUTER_API_BASE = "https://openrouter.ai/api/v1"
DEFAULT_EXPIRY_THRESHOLD_HOURS = 24
DEFAULT_KEY_TTL_DAYS = 30


@dataclass
class KeyMetadata:
    hash_id: str
    name: Optional[str]
    label: Optional[str]
    disabled: bool
    limit: Optional[float]
    limit_remaining: Optional[float]
    usage: float
    created_at: Optional[str]
    expires_at: Optional[str]

    @property
    def expiry_datetime(self) -> Optional[datetime.datetime]:
        if not self.expires_at:
            return None
        # Normalize ISO string with Z to UTC datetime
        iso_str = self.expires_at.replace("Z", "+00:00")
        try:
            return datetime.datetime.fromisoformat(iso_str)
        except ValueError:
            return None

    def hours_until_expiry(self, now: Optional[datetime.datetime] = None) -> Optional[float]:
        expiry = self.expiry_datetime
        if not expiry:
            return None
        if now is None:
            now = datetime.datetime.now(datetime.timezone.utc)
        return (expiry - now).total_seconds() / 3600.0

    def is_expired(self, now: Optional[datetime.datetime] = None) -> bool:
        hours = self.hours_until_expiry(now)
        if hours is None:
            return False
        return hours <= 0

    def is_expiring_soon(self, threshold_hours: float = DEFAULT_EXPIRY_THRESHOLD_HOURS, now: Optional[datetime.datetime] = None) -> bool:
        hours = self.hours_until_expiry(now)
        if hours is None:
            return False
        return hours <= threshold_hours


class OpenRouterClient:
    """Client for OpenRouter Management / Provisioning API (/api/v1/keys)."""

    def __init__(self, management_key: Optional[str] = None, api_base: str = OPENROUTER_API_BASE, timeout: int = 30):
        self.management_key = management_key or os.environ.get("OPENROUTER_MANAGEMENT_KEY") or os.environ.get("OPENROUTER_API_KEY")
        self.api_base = api_base.rstrip("/")
        self.timeout = timeout

    def _headers(self) -> Dict[str, str]:
        if not self.management_key:
            raise ValueError("OpenRouter management key is required. Set OPENROUTER_MANAGEMENT_KEY in environment.")
        return {
            "Authorization": f"Bearer {self.management_key}",
            "Content-Type": "application/json",
            "User-Agent": "VibeSetup-KeyRotator/1.0",
        }

    def _request(self, method: str, path: str, payload: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        url = f"{self.api_base}{path}"
        data = json.dumps(payload).encode("utf-8") if payload is not None else None
        req = urllib.request.Request(url, data=data, headers=self._headers(), method=method)
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                resp_text = resp.read().decode("utf-8")
                return json.loads(resp_text) if resp_text else {}
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"OpenRouter API error {exc.code} {exc.reason} on {method} {path}: {body}") from exc
        except urllib.error.URLError as exc:
            raise RuntimeError(f"Failed to connect to OpenRouter API at {url}: {exc.reason}") from exc

    def list_keys(self, include_disabled: bool = False, workspace_id: Optional[str] = None) -> List[KeyMetadata]:
        params = []
        if include_disabled:
            params.append("include_disabled=true")
        if workspace_id:
            params.append(f"workspace_id={urllib.parse.quote(workspace_id)}")
        qs = f"?{'&'.join(params)}" if params else ""

        res = self._request("GET", f"/keys{qs}")
        data = res.get("data", [])
        keys = []
        for item in data:
            keys.append(
                KeyMetadata(
                    hash_id=item.get("hash", ""),
                    name=item.get("name"),
                    label=item.get("label"),
                    disabled=bool(item.get("disabled", False)),
                    limit=item.get("limit"),
                    limit_remaining=item.get("limit_remaining"),
                    usage=float(item.get("usage", 0.0) or 0.0),
                    created_at=item.get("created_at"),
                    expires_at=item.get("expires_at"),
                )
            )
        return keys

    def get_key(self, hash_id: str) -> KeyMetadata:
        res = self._request("GET", f"/keys/{hash_id}")
        item = res.get("data", res)
        return KeyMetadata(
            hash_id=item.get("hash", hash_id),
            name=item.get("name"),
            label=item.get("label"),
            disabled=bool(item.get("disabled", False)),
            limit=item.get("limit"),
            limit_remaining=item.get("limit_remaining"),
            usage=float(item.get("usage", 0.0) or 0.0),
            created_at=item.get("created_at"),
            expires_at=item.get("expires_at"),
        )

    def create_key(
        self,
        name: str,
        limit: Optional[float] = None,
        limit_reset: Optional[str] = None,
        expires_at: Optional[str] = None,
        expires_in_days: Optional[int] = None,
        workspace_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Creates a new API key.
        
        OpenRouter requires expires_at in ISO 8601 UTC format with seconds: YYYY-MM-DDTHH:MM:SSZ.
        Returns dictionary containing key object including plaintext 'key'.
        """
        if expires_in_days is not None and expires_at is None:
            future = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=expires_in_days)
            expires_at = future.strftime("%Y-%m-%dT%H:%M:%SZ")

        payload: Dict[str, Any] = {"name": name}
        if limit is not None:
            payload["limit"] = limit
        if limit_reset is not None:
            payload["limit_reset"] = limit_reset
        if expires_at is not None:
            payload["expires_at"] = expires_at
        if workspace_id is not None:
            payload["workspace_id"] = workspace_id

        res = self._request("POST", "/keys", payload)
        # Result can have format {"data": {"key": "sk-...", "hash": ...}} or top-level {"key": ...}
        if "data" in res and isinstance(res["data"], dict) and "key" in res["data"]:
            return res["data"]
        return res

    def disable_key(self, hash_id: str) -> Dict[str, Any]:
        return self._request("PATCH", f"/keys/{hash_id}", {"disabled": True})

    def delete_key(self, hash_id: str) -> Dict[str, Any]:
        return self._request("DELETE", f"/keys/{hash_id}")


class OpenRouterKeyRotator:
    """Orchestrates OpenRouter key rotation on expiry."""

    def __init__(self, client: Optional[OpenRouterClient] = None):
        self.client = client or OpenRouterClient()

    def check_active_keys(self, threshold_hours: float = DEFAULT_EXPIRY_THRESHOLD_HOURS) -> List[Dict[str, Any]]:
        """List active keys and their expiry health."""
        keys = self.client.list_keys(include_disabled=False)
        report = []
        now = datetime.datetime.now(datetime.timezone.utc)
        for k in keys:
            hours_left = k.hours_until_expiry(now)
            report.append({
                "hash": k.hash_id,
                "name": k.name,
                "disabled": k.disabled,
                "limit": k.limit,
                "usage": k.usage,
                "expires_at": k.expires_at,
                "hours_remaining": round(hours_left, 1) if hours_left is not None else None,
                "is_expired": k.is_expired(now),
                "is_expiring_soon": k.is_expiring_soon(threshold_hours, now),
            })
        return report

    def rotate_key(
        self,
        name: str = "vibesetup-openrouter-key",
        ttl_days: int = DEFAULT_KEY_TTL_DAYS,
        limit: Optional[float] = None,
        old_hash: Optional[str] = None,
        disable_old: bool = True,
        delete_old: bool = False,
    ) -> Dict[str, Any]:
        """Provisions a new key and retires the old one."""
        timestamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d-%H%M%S")
        full_name = f"{name}-{timestamp}"
        
        created = self.client.create_key(
            name=full_name,
            limit=limit,
            expires_in_days=ttl_days,
        )
        new_key = created.get("key")
        new_hash = created.get("hash")

        old_status = "none"
        if old_hash:
            try:
                if delete_old:
                    self.client.delete_key(old_hash)
                    old_status = "deleted"
                elif disable_old:
                    self.client.disable_key(old_hash)
                    old_status = "disabled"
            except Exception as e:
                old_status = f"error: {e}"

        return {
            "key": new_key,
            "hash": new_hash,
            "name": full_name,
            "expires_at": created.get("expires_at"),
            "old_hash": old_hash,
            "old_status": old_status,
        }

    @staticmethod
    def update_env_file(env_path: Path | str, new_key: str, key_var: str = "OPENROUTER_API_KEY") -> bool:
        """Safely updates or adds the key variable in an environment file."""
        path = Path(env_path)
        if not path.exists():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(f"{key_var}={new_key}\n", encoding="utf-8")
            return True

        content = path.read_text(encoding="utf-8")
        pattern = rf"^(\s*{re.escape(key_var)}\s*=)(.*)$"
        if re.search(pattern, content, flags=re.MULTILINE):
            updated = re.sub(pattern, rf"\g<1>{new_key}", content, flags=re.MULTILINE)
        else:
            updated = content.rstrip() + f"\n{key_var}={new_key}\n"

        path.write_text(updated, encoding="utf-8")
        return True

    @staticmethod
    def update_litellm_config_key(config_path: Path | str, new_key: str, target_models: Optional[List[str]] = None) -> bool:
        """Updates LiteLLM gateway YAML configuration to inject or update OpenRouter key."""
        path = Path(config_path)
        if not path.exists():
            return False

        content = path.read_text(encoding="utf-8")
        # In litellm configs, OpenRouter entries use:
        #   - model_name: ...
        #     litellm_params:
        #       model: openrouter/...
        #       api_key: ...
        # If openrouter models exist, update their api_key; otherwise preserve
        # If os.environ/OPENROUTER_API_KEY is referenced, env updates suffice.
        # But if raw keys are written, replace sk-or-v1-.*
        updated = re.sub(r"(api_key:\s*)sk-or-v1-[A-Za-z0-9_-]+", rf"\g<1>{new_key}", content)
        if updated != content:
            path.write_text(updated, encoding="utf-8")
            return True
        return False


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="OpenRouter API Key Rotation on Expiry")
    parser.add_argument("--check", action="store_true", help="Check active OpenRouter keys and expiry status")
    parser.add_argument("--rotate", action="store_true", help="Rotate OpenRouter API key now")
    parser.add_argument("--threshold-hours", type=float, default=DEFAULT_EXPIRY_THRESHOLD_HOURS, help="Threshold hours for expiry check (default: 24)")
    parser.add_argument("--ttl-days", type=int, default=DEFAULT_KEY_TTL_DAYS, help="New key lifetime in days (default: 30)")
    parser.add_argument("--limit", type=float, default=None, help="Optional credit limit in USD for new key")
    parser.add_argument("--env-file", type=str, default=None, help="Path to .env file to update with new key")
    parser.add_argument("--litellm-config", type=str, default=None, help="Path to LiteLLM YAML config to update")
    parser.add_argument("--disable-old", action="store_true", default=True, help="Disable previous key on rotation")
    parser.add_argument("--delete-old", action="store_true", default=False, help="Delete previous key permanently on rotation")
    parser.add_argument("--auto", action="store_true", help="Auto-rotate only if active key is expiring soon or expired")

    args = parser.parse_args(argv)

    rotator = OpenRouterKeyRotator()

    if args.check or (not args.rotate and not args.auto):
        try:
            status = rotator.check_active_keys(threshold_hours=args.threshold_hours)
            print(json.dumps({"keys": status, "checked_at": datetime.datetime.now(datetime.timezone.utc).isoformat()}, indent=2))
        except Exception as exc:
            sys.stderr.write(f"Error checking keys: {exc}\n")
            return 1
        if not args.rotate and not args.auto:
            return 0

    if args.auto:
        status = rotator.check_active_keys(threshold_hours=args.threshold_hours)
        needs_rotation = False
        old_hash = None
        for k in status:
            if k["is_expiring_soon"] or k["is_expired"]:
                needs_rotation = True
                old_hash = k["hash"]
                break
        
        if not needs_rotation:
            print("All OpenRouter keys are healthy and within valid lifetime. No rotation needed.")
            return 0
        print(f"Key {old_hash} is expiring or expired. Initiating automatic rotation...")
    else:
        old_hash = None

    try:
        result = rotator.rotate_key(
            ttl_days=args.ttl_days,
            limit=args.limit,
            old_hash=old_hash,
            disable_old=args.disable_old,
            delete_old=args.delete_old,
        )
        print(f"Successfully rotated OpenRouter key! New Key Hash: {result.get('hash')}")
        print(f"Expires at: {result.get('expires_at')}")
        
        if args.env_file:
            rotator.update_env_file(args.env_file, result["key"])
            print(f"Updated environment file: {args.env_file}")
            
        if args.litellm_config:
            updated = rotator.update_litellm_config_key(args.litellm_config, result["key"])
            print(f"Updated LiteLLM config ({args.litellm_config}): {updated}")

        return 0
    except Exception as exc:
        sys.stderr.write(f"Rotation failed: {exc}\n")
        return 1


if __name__ == "__main__":
    sys.exit(main())
