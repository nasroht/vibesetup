"""Paseo Daemon Configuration & OpenCode Provider Profile Definitions."""
from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any

CANONICAL_PASEO_PROFILES: list[dict[str, Any]] = [
    {"id": "sol-developer", "name": "Sol Medium", "provider": "opencode", "model": "litellm/gpt-sol-developer", "default": False},
    {"id": "sol-architect", "name": "Sol High", "provider": "opencode", "model": "litellm/gpt-sol-architect", "modeId": "architect", "default": False},
    {"id": "astra-specialist", "name": "Astra Medium (Specialist)", "provider": "opencode", "model": "litellm/gpt-astra-specialist", "modeId": "specialist", "default": False},
    {"id": "research", "name": "Research (Sonar workflow)", "provider": "opencode", "model": "litellm/gpt-sol-developer", "modeId": "research", "notes": "Use the research agent to invoke vibe-research: Sonar, then Tavily basic and Sol High when needed.", "default": False},
    {"id": "gemini-developer", "name": "Gemini Flash", "provider": "opencode", "model": "litellm/gemini-developer", "modeId": "gemini-developer", "default": False},
    {"id": "gemini-architect", "name": "Gemini Argon", "provider": "opencode", "model": "litellm/gemini-architect", "modeId": "gemini-architect", "default": False},
    {
        "id": "vibe-fast",
        "name": "Vibe-Fast (MiniWin RTX 5080 14B)",
        "provider": "opencode",
        "model": "litellm/vibe-fast",
        "default": True,
    },
    {
        "id": "cloud-flash",
        "name": "Cloud-Flash (Gemini 3.8 Flash)",
        "provider": "opencode",
        "model": "litellm/cloud-gemini-flash",
        "default": False,
    },
    {
        "id": "cloud-argon",
        "name": "Cloud-Argon (Gemini 4 Argon)",
        "provider": "opencode",
        "model": "litellm/cloud-gemini-argon",
        "default": False,
    },
]

DEFAULT_TAILSCALE_IPS: dict[str, str] = {
    "miniwin": "100.96.121.73",
    "mac-llm": "100.105.134.125",
}


def get_expected_daemon_listen(node_name: str = "miniwin", port: int = 6767) -> str:
    ip = DEFAULT_TAILSCALE_IPS.get(node_name, "127.0.0.1")
    return f"{ip}:{port}"


def sync_paseo_config(
    config_path: str | Path | None = None,
    *,
    listen_address: str = "100.96.121.73:6767",
) -> dict[str, Any]:
    """Idempotently ensure ~/.paseo/config.json sets daemon.listen while preserving password hashes."""
    if config_path is None:
        config_path = Path(os.path.expanduser("~")) / ".paseo" / "config.json"
    else:
        config_path = Path(config_path)

    config_path.parent.mkdir(parents=True, exist_ok=True)
    data: dict[str, Any] = {
        "$schema": "https://paseo.sh/schemas/paseo.config.v1.json",
        "version": 1,
        "daemon": {},
    }
    if config_path.exists():
        try:
            loaded = json.loads(config_path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                data.update(loaded)
        except Exception:
            pass

    if not isinstance(data.get("daemon"), dict):
        data["daemon"] = {}

    data["$schema"] = "https://paseo.sh/schemas/paseo.config.v1.json"
    data["version"] = data.get("version", 1)
    data["daemon"]["listen"] = listen_address
    if not isinstance(data["daemon"].get("relay"), dict):
        data["daemon"]["relay"] = {}
    data["daemon"]["relay"]["enabled"] = False

    if not isinstance(data.get("features"), dict):
        data["features"] = {}
    if not isinstance(data["features"].get("webUi"), dict):
        data["features"]["webUi"] = {}
    data["features"]["webUi"]["enabled"] = True

    config_path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    return data


def verify_paseo_bind(listen_addresses: list[str], expected_tailscale_ip: str = "100.96.121.73") -> bool:
    """Verify Paseo daemon is NOT bound to 0.0.0.0 or :: and is bound to Tailscale or loopback."""
    if not listen_addresses:
        return False
    for addr in listen_addresses:
        if addr in ("0.0.0.0", "::", "*"):
            return False
    allowed = {expected_tailscale_ip, "127.0.0.1", "::1"}
    return all(addr in allowed for addr in listen_addresses)
