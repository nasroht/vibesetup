#!/bin/bash
set -euo pipefail

LOG_DIR="$HOME/.local/state/vibesetup"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/gpu-guard.log"

echo "$(date -Iseconds) [GameMode] Event: GameMode ended" >> "$LOG_FILE"

# Wait for game to completely exit and release VRAM (up to 30 seconds max)
TIMEOUT=30
ELAPSED=0
while [ $ELAPSED -lt $TIMEOUT ]; do
  USED_VRAM=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null | awk '{sum+=$1} END {print sum}')
  if [ -n "$USED_VRAM" ] && [ "$USED_VRAM" -lt 3000 ]; then
    echo "$(date -Iseconds) [GameMode] VRAM clear (${USED_VRAM} MB used). Resuming background inference." >> "$LOG_FILE"
    break
  fi
  sleep 2
  ELAPSED=$((ELAPSED + 2))
done

# Restart local inference engine (ComfyUI is strictly ON-DEMAND and is NOT restarted)
if systemctl --user list-unit-files vibe-fast.service 2>/dev/null | grep -q vibe-fast.service; then
  echo "$(date -Iseconds) [GameMode] Starting vibe-fast service" >> "$LOG_FILE"
  systemctl --user start vibe-fast 2>/dev/null || true
fi
