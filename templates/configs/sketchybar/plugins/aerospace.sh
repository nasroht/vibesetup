#!/usr/bin/env bash

# Catppuccin Mocha palette
MAUVE="0xffcba6f7"
CRUST="0xff11111b"
SURFACE0="0xff313244"
TEXT="0xffcdd6f4"

FOCUSED="${FOCUSED_WORKSPACE:-$(/opt/homebrew/bin/aerospace list-workspaces --focused 2>/dev/null)}"

if [ "$1" = "$FOCUSED" ]; then
    /opt/homebrew/bin/sketchybar --set "$NAME" \
        background.drawing=on \
        background.color="$MAUVE" \
        label.color="$CRUST" \
        icon.color="$CRUST"
else
    /opt/homebrew/bin/sketchybar --set "$NAME" \
        background.drawing=on \
        background.color="$SURFACE0" \
        label.color="$TEXT" \
        icon.color="$TEXT"
fi
