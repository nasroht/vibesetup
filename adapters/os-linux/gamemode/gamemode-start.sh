#!/bin/bash
set -euo pipefail

LOG_DIR="$HOME/.local/state/vibesetup"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/gpu-guard.log"

echo "$(date -Iseconds) [GameMode] Event: GameMode started" >> "$LOG_FILE"

# 1. Unload model or stop vibe-fast service
if curl -s -f -X POST http://localhost:1234/v1/models/vibe-fast/unload >/dev/null 2>&1; then
  echo "$(date -Iseconds) [GameMode] Successfully evicted model via API" >> "$LOG_FILE"
fi

if systemctl --user is-active --quiet vibe-fast; then
  echo "$(date -Iseconds) [GameMode] Stopping vibe-fast systemd user service" >> "$LOG_FILE"
  systemctl --user stop vibe-fast 2>/dev/null || true
fi

# 2. Stop ComfyUI container if running (on-demand only, will not auto-restart)
if command -v docker >/dev/null 2>&1; then
  if docker ps -q --filter "name=comfyui" | grep -q .; then
    echo "$(date -Iseconds) [GameMode] Stopping ComfyUI container to release VRAM" >> "$LOG_FILE"
    docker stop -t 5 comfyui 2>/dev/null || true
  fi
fi
