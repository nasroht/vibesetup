"""VibeSetup Paseo Adapter — Daemon Config, Tailscale Bind Verifier & 3-Gate Auto-Merge."""
from .config import (
    CANONICAL_PASEO_PROFILES,
    get_expected_daemon_listen,
    sync_paseo_config,
    verify_paseo_bind,
)
from .merge_gate import MergeGateError, MergeGateResult, main, run_auto_merge_gates

__all__ = [
    "CANONICAL_PASEO_PROFILES",
    "MergeGateError",
    "MergeGateResult",
    "get_expected_daemon_listen",
    "main",
    "run_auto_merge_gates",
    "sync_paseo_config",
    "verify_paseo_bind",
]
