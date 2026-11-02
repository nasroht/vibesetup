#!/usr/bin/env bash
# Sovereign AI Mesh - CLI Web Research Tool (macOS compatibility shim)
# Delegates to canonical vibesetup.tools.search module.
set -e
exec python3 -m vibesetup.tools.search "$@"
