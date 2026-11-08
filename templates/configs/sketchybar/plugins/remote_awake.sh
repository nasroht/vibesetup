#!/usr/bin/env bash
# Remote Awake Guard
# Prevents sleep if:
# 1. Feature is toggled ON (state file exists)
# 2. AC Charger is connected
# 3. Time is between 07:00 and 03:00 (i.e. not between 03:00 and 06:59)
# 4. Only prevents sleep if already awake (uses caffeinate in background detached)

export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

STATE_FILE="$HOME/.config/vibesetup/remote_awake.state"
PID_FILE="$HOME/.config/vibesetup/remote_awake.pid"

mkdir -p "$HOME/.config/vibesetup"

if [ "$1" = "toggle" ]; then
    if [ -f "$STATE_FILE" ]; then
        rm -f "$STATE_FILE"
    else
        touch "$STATE_FILE"
    fi
fi

# Default enabled if first run
if [ ! -f "$STATE_FILE" ] && [ "$1" != "toggle" ] && [ ! -f "$HOME/.config/vibesetup/remote_awake.disabled" ]; then
    touch "$STATE_FILE"
fi

stop_caffeinate() {
    if [ -f "$PID_FILE" ]; then
        PID=$(cat "$PID_FILE")
        if kill -0 "$PID" 2>/dev/null; then
            kill "$PID" 2>/dev/null
        fi
        rm -f "$PID_FILE"
    fi
}

start_caffeinate() {
    if [ -f "$PID_FILE" ]; then
        PID=$(cat "$PID_FILE")
        if kill -0 "$PID" 2>/dev/null; then
            return 0
        fi
    fi
    # Run fully detached with nohup
    nohup caffeinate -s -d -i -m >/dev/null 2>&1 &
    echo $! > "$PID_FILE"
}

update_bar() {
    if command -v sketchybar >/dev/null 2>&1; then
        sketchybar --set remote_awake "$@" 2>/dev/null || true
    fi
}

# If disabled manually
if [ ! -f "$STATE_FILE" ]; then
    stop_caffeinate
    update_bar icon="󰒲" icon.color=0xff6c7086 label="Off" label.color=0xff6c7086
    exit 0
fi

# Check charger status
CHARGER_ATTACHED=$(pmset -g batt | grep -i "AC Power")

# Check time (07:00 to 03:00 means hours 0, 1, 2 or >= 7)
HOUR=$(date '+%-H')
TIME_ELIGIBLE=0
if [ "$HOUR" -ge 7 ] || [ "$HOUR" -lt 3 ]; then
    TIME_ELIGIBLE=1
fi

if [ -n "$CHARGER_ATTACHED" ] && [ "$TIME_ELIGIBLE" -eq 1 ]; then
    start_caffeinate
    update_bar icon="󰅶" icon.color=0xffa6e3a1 label="Awake (AC)" label.color=0xffa6e3a1
else
    stop_caffeinate
    if [ -z "$CHARGER_ATTACHED" ]; then
        update_bar icon="󰁹" icon.color=0xfff9e2af label="Batt Idle" label.color=0xfff9e2af
    else
        update_bar icon="󰒲" icon.color=0xffa6adc8 label="Night" label.color=0xffa6adc8
    fi
fi
