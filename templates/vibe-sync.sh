#!/usr/bin/env bash
# Sovereign AI Mesh Synchronization Utility (macOS compatibility shim)
# Delegates to canonical vibesetup.tools.sync module.
set -euo pipefail
exec python3 -m vibesetup.tools.sync "$@"
