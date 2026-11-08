#!/usr/bin/env bash

CPU_LOAD=$(top -l 1 -n 0 2>/dev/null | awk '/CPU usage:/ {print $3}' | tr -d '%')
BATT=$(pmset -g batt 2>/dev/null | grep -Eo "\d+%" | head -n 1)

if [ -z "$CPU_LOAD" ]; then
    CPU_LOAD="0"
fi

/opt/homebrew/bin/sketchybar --set "$NAME" label="M2 Pro ${CPU_LOAD}%  |  🔋 ${BATT:-100%}"
