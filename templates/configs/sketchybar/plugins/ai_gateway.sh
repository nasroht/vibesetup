#!/usr/bin/env bash

GREEN="0xffa6e3a1"
PEACH="0xfffab387"
RED="0xfff38ba8"

GW_OK=$(curl -s -m 1 http://127.0.0.1:4000/health/liveliness 2>/dev/null)
LMS_OK=$(curl -s -m 1 http://127.0.0.1:1234/v1/models 2>/dev/null)

if [ -n "$GW_OK" ] && [ -n "$LMS_OK" ]; then
    /opt/homebrew/bin/sketchybar --set "$NAME" \
        icon="⚡" \
        icon.color="$GREEN" \
        label="vibe-deep :4000" \
        label.color="$GREEN"
elif [ -n "$GW_OK" ]; then
    /opt/homebrew/bin/sketchybar --set "$NAME" \
        icon="⚡" \
        icon.color="$PEACH" \
        label="gateway :4000" \
        label.color="$PEACH"
else
    /opt/homebrew/bin/sketchybar --set "$NAME" \
        icon="○" \
        icon.color="$RED" \
        label="mesh offline" \
        label.color="$RED"
fi
