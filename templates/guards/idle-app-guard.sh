#!/usr/bin/env bash
# ==============================================================================
# Sovereign AI Mesh - Idle Heavy GUI App Reaper for macOS
# Closes memory-intensive apps (Claude.app, Antigravity.app) when the MacBook
# has been idle for >= 30 minutes (1800s) or the console user is logged out.
# This prevents unified memory pressure from causing Metal OOM errors on the AI gateway.
# ==============================================================================

IDLE_THRESHOLD_SECS=1800
TARGET_APPS=("Claude" "Antigravity")

# Check if any target application is currently running
ANY_RUNNING=0
for app in "${TARGET_APPS[@]}"; do
    if pgrep -x "$app" >/dev/null 2>&1; then
        ANY_RUNNING=1
        break
    fi
done

# If none are running, exit immediately with zero overhead
if [ "$ANY_RUNNING" -eq 0 ]; then
    exit 0
fi

# Detect Console User (loginwindow / logged out check)
CONSOLE_USER="$(stat -f '%Su' /dev/console 2>/dev/null || echo "")"
LOGGED_OUT=0
if [ -z "$CONSOLE_USER" ] || [ "$CONSOLE_USER" = "loginwindow" ] || [ "$CONSOLE_USER" = "root" ] || [ "$CONSOLE_USER" = "_mbsetupuser" ]; then
    LOGGED_OUT=1
fi

# Detect HID User Idle Time in nanoseconds
IDLE_NS="$(ioreg -c IOHIDSystem 2>/dev/null | awk '/HIDIdleTime/ {print $NF; exit}' | tr -d '",')"
IDLE_SECS=0
if [ -n "$IDLE_NS" ] && [ "$IDLE_NS" -eq "$IDLE_NS" ] 2>/dev/null; then
    IDLE_SECS=$(( IDLE_NS / 1000000000 ))
fi

# Evaluate whether to reclaim memory
REASON=""
if [ "$LOGGED_OUT" -eq 1 ]; then
    REASON="User is logged out (console: ${CONSOLE_USER})"
elif [ "$IDLE_SECS" -ge "$IDLE_THRESHOLD_SECS" ]; then
    REASON="MacBook idle for ${IDLE_SECS}s (threshold: ${IDLE_THRESHOLD_SECS}s / 30m)"
fi

if [ -n "$REASON" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Reclaiming unified memory: ${REASON}."
    for app in "${TARGET_APPS[@]}"; do
        if pgrep -x "$app" >/dev/null 2>&1; then
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] Gracefully terminating ${app}..."
            killall "$app" 2>/dev/null || true
        fi
    done
fi
