#!/usr/bin/env bash
# ==============================================================================
# Sovereign AI Mesh - Cross-Device Notification Dispatcher (macOS)
# ==============================================================================

TITLE="${1:-Sovereign AI Mesh}"
MESSAGE="${2:-Notification}"
SOUND="${3:-Glass}"
SYNC="${4:-1}"  # 1 = forward to Windows, 0 = local only

# 1. Local macOS Notification (Banner + Chime)
osascript -e "display notification \"$MESSAGE\" with title \"$TITLE\" sound name \"$SOUND\"" 2>/dev/null || true

# 2. Forward to Windows Speed Node if reachable via Tailscale SSH
if [ "$SYNC" = "1" ]; then
    ssh -o ConnectTimeout=2 -o BatchMode=yes miniwin "powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\\Scripts\\vibe-notify.ps1' -Title '$TITLE' -Message '$MESSAGE' -Sync 0" >/dev/null 2>&1 &
fi
