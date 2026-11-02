"""Delegation bridge to scripts/render_configs.py for profile loading and drift verification."""
from __future__ import annotations

import importlib.util
import sys
from typing import Any

from vibesetup.tools.sync import find_repo_root


def _load_render_module():
    root = find_repo_root()
    script_path = root / "scripts" / "render_configs.py"
    spec = importlib.util.spec_from_file_location("vibesetup_scripts_render_configs", script_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {script_path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def load_inventory() -> dict[str, Any]:
    return _load_render_module().load_inventory()


def check_drift() -> int:
    return _load_render_module().check_drift()


def main() -> int:
    return check_drift()


if __name__ == "__main__":
    sys.exit(main())
