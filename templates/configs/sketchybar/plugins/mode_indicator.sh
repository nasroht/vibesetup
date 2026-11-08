#!/usr/bin/env bash
# AeroSpace Mode Indicator (Main vs Rescue/Service Mode)

if [ "$MODE" = "service" ]; then
  sketchybar --set "$NAME" drawing=on
else
  sketchybar --set "$NAME" drawing=off
fi
