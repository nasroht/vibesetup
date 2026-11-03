#!/bin/bash
set -euo pipefail

LOG_DIR="$HOME/.local/state/vibesetup"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/gpu-guard.log"

GAME_PATTERN="wine64-preloader|proton|steam_app|gamescope|Wow\.exe|Roblox|Minecraft"

echo "$(date -Iseconds) [vibe-gpu-guard] Daemon started" >> "$LOG_FILE"

STATE="idle"

while true; do
  # 1. Fast process check (pgrep has virtually zero CPU impact)
  GAME_RUNNING=0
  if pgrep -f -i "$GAME_PATTERN" >/dev/null 2>&1; then
    GAME_RUNNING=1
  fi

  if [ "$GAME_RUNNING" -eq 1 ]; then
    if [ "$STATE" != "gaming" ]; then
      echo "$(date -Iseconds) [vibe-gpu-guard] Unmanaged game detected. Offloading models..." >> "$LOG_FILE"
      # Offload vibe-fast and stop ComfyUI
      curl -s -f -X POST http://localhost:1234/v1/models/vibe-fast/unload >/dev/null 2>&1 || true
      systemctl --user stop vibe-fast 2>/dev/null || true
      docker stop -t 5 comfyui 2>/dev/null || true
      STATE="gaming"
    fi
  else
    if [ "$STATE" == "gaming" ]; then
      echo "$(date -Iseconds) [vibe-gpu-guard] Game process exited. Waiting for VRAM release..." >> "$LOG_FILE"
      sleep 5
      # Restart vibe-fast only (ComfyUI remains manual/on-demand)
      systemctl --user start vibe-fast 2>/dev/null || true
      echo "$(date -Iseconds) [vibe-gpu-guard] Resumed vibe-fast." >> "$LOG_FILE"
      STATE="idle"
    fi
  fi

  sleep 5
done
