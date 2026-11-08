#!/usr/bin/env bash
if [ "$SENDER" = "volume_change" ]; then
    VOLUME="$INFO"
    sketchybar --set "$NAME" label="${VOLUME}%" icon="󰕾"
fi
