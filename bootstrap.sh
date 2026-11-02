#!/usr/bin/env bash
# ==============================================================================
# bootstrap.sh
# Top-level delegation wrapper for adapters/os-macos/bootstrap.sh.
# Usage:
#   ./bootstrap.sh [--node mac-llm] [--dry-run]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/adapters/os-macos/bootstrap.sh" "$@"
