#!/usr/bin/env bash
# ==============================================================================
# SketchyBar Right-Hand System Telemetry Plugin (clock | battery | load)
# ==============================================================================

MODE="${1:-load}"

case "$MODE" in
  clock)
    TIME_LABEL=$(date '+%a %d %b  %H:%M')
    /opt/homebrew/bin/sketchybar --set "$NAME" label="$TIME_LABEL"
    ;;
  battery)
    BATT_INFO=$(pmset -g batt 2>/dev/null)
    BATT_PCT=$(echo "$BATT_INFO" | grep -Eo "[0-9]+%" | head -n 1)
    if echo "$BATT_INFO" | grep -q "AC Power"; then
      ICON="󰂄"
    else
      ICON="󰁹"
    fi
    /opt/homebrew/bin/sketchybar --set "$NAME" icon="$ICON" label="${BATT_PCT:-100%}"
    ;;
  load|*)
    CPU_LOAD=$(top -l 1 -n 0 2>/dev/null | awk '/CPU usage:/ {printf "%.0f", $3 + $5}')
    [ -z "$CPU_LOAD" ] && CPU_LOAD="0"
    MEM_USED=$(memory_pressure 2>/dev/null | awk '/System-wide memory free percentage:/ {printf "%.0f", 100 - $5}')
    if [ -n "$MEM_USED" ]; then
      /opt/homebrew/bin/sketchybar --set "$NAME" label="M2 ${CPU_LOAD}% · RAM ${MEM_USED}%"
    else
      /opt/homebrew/bin/sketchybar --set "$NAME" label="M2 ${CPU_LOAD}%"
    fi
    ;;
esac
