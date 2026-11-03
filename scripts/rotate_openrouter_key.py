#!/usr/bin/env python3
"""
rotate_openrouter_key.py — Standalone CLI script for OpenRouter API key rotation.

Usage:
  # Check status of current keys and expiry:
  python scripts/rotate_openrouter_key.py --check

  # Rotate key immediately with 30-day lifetime and update .env:
  python scripts/rotate_openrouter_key.py --rotate --ttl-days 30 --env-file .env

  # Run automated health check and rotate only if expiring within 24 hours:
  python scripts/rotate_openrouter_key.py --auto --threshold-hours 24 --env-file .env
"""
import sys
from pathlib import Path

# Add src to sys.path so vibesetup packages resolve seamlessly
REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = REPO_ROOT / "src"
if str(SRC_DIR) not in sys.path:
    sys.path.insert(0, str(SRC_DIR))

from vibesetup.tools.openrouter_rotator import main

if __name__ == "__main__":
    sys.exit(main())
