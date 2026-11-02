#!/usr/bin/env bash
# Sovereign AI Mesh - Notification Dispatcher (macOS compatibility shim)
# Delegates to canonical vibesetup.tools.notify module.
exec python3 -m vibesetup.tools.notify "$@"
