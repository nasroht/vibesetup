#!/usr/bin/env bash
# Sovereign AI Mesh Health & Mode Pill (mac-llm M2 Pro + miniwin RTX 5080)

GW_OK=0
if curl -s -m 0.5 http://127.0.0.1:4000/health/liveliness >/dev/null 2>&1; then
  GW_OK=1
fi

MAC_MODE="CODE"
if [ -f "$HOME/.local/state/vibe_mac_mode" ]; then
  RAW_MODE=$(cat "$HOME/.local/state/vibe_mac_mode" 2>/dev/null | tr '[:lower:]' '[:upper:]')
  [ "$RAW_MODE" = "RESEARCH" ] && MAC_MODE="DEEP"
fi

WIN_STATUS="OFF"
if curl -s -m 0.4 http://100.121.236.57:1234/v1/models >/dev/null 2>&1; then
  WIN_STATUS="5080"
fi

if [ "$GW_OK" -eq 1 ]; then
  if [ "$WIN_STATUS" = "5080" ]; then
    sketchybar --set "$NAME" \
      icon="󰚩" \
      icon.color=0xffa6e3a1 \
      label="M2:${MAC_MODE} · ⚡5080" \
      background.border_color=0xffa6e3a1
  else
    sketchybar --set "$NAME" \
      icon="󰚩" \
      icon.color=0xff89b4fa \
      label="M2:${MAC_MODE} · GW:ON" \
      background.border_color=0xff89b4fa
  fi
else
  sketchybar --set "$NAME" \
    icon="󰚩" \
    icon.color=0xfff38ba8 \
    label="AI GW: IDLE" \
    background.border_color=0xfff38ba8
fi
