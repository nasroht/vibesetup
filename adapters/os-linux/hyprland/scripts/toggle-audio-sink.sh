#!/usr/bin/env bash
# Headless audio sink toggle script for Hyprland / CachyOS (PipeWire/WirePlumber)
# Matches Windows SoundSwitch behavior on SUPER + CTRL + A

set -euo pipefail

CURRENT_SINK=$(pactl get-default-sink 2>/dev/null || wpctl inspect @DEFAULT_AUDIO_SINK@ | grep "node.name" | awk -F'"' '{print $2}')
SINKS=($(pactl list short sinks | awk '{print $2}'))

if [ ${#SINKS[@]} -le 1 ]; then
    notify-send -t 1500 -i audio-speakers "Audio Output" "Only one audio device available"
    exit 0
fi

for i in "${!SINKS[@]}"; do
    if [[ "${SINKS[$i]}" == "$CURRENT_SINK" ]]; then
        NEXT_INDEX=$(( (i + 1) % ${#SINKS[@]} ))
        TARGET_SINK="${SINKS[$NEXT_INDEX]}"
        pactl set-default-sink "$TARGET_SINK"
        
        # Friendly device name extraction for notification
        CLEAN_NAME=$(echo "$TARGET_SINK" | awk -F'.' '{print $NF}' | sed 's/_/ /g')
        notify-send -t 1500 -i audio-speakers "Audio Output" "Switched to: $CLEAN_NAME"
        break
    fi
done
