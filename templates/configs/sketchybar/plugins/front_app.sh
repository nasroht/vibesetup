#!/usr/bin/env bash

if [ "$SENDER" = "front_app_switched" ]; then
    /opt/homebrew/bin/sketchybar --set "$NAME" label="$INFO"
fi
