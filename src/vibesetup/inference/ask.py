"""Unified CLI and programmatic bridge to scripts/ask_model.py."""
from __future__ import annotations

import importlib.util
import sys
from pathlib import Path
from typing import Any

from vibesetup.tools.sync import find_repo_root


def _load_ask_module():
    root = find_repo_root()
    script_path = root / "scripts" / "ask_model.py"
    spec = importlib.util.spec_from_file_location("vibesetup_scripts_ask_model", script_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {script_path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_mod = _load_ask_module()
MODEL_ALIASES: dict[str, str] = _mod.MODEL_ALIASES
resolve_target = _mod.resolve_target
query_chat_completions = _mod.query_chat_completions


def main() -> Any:
    return _mod.main()


if __name__ == "__main__":
    sys.exit(main() or 0)
