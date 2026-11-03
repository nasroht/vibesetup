#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$HOME/.config/ghostty"

echo "Setting up Ghostty terminal adapter..."

mkdir -p "$TARGET_DIR"

# Install Ghostty on Arch/CachyOS if missing and paru/yay available
if ! command -v ghostty >/dev/null 2>&1; then
  echo "Ghostty not found on PATH. Attempting installation via AUR..."
  if command -v paru >/dev/null 2>&1; then
    paru -S --needed --noconfirm ghostty || echo "Could not install ghostty automatically via paru."
  elif command -v yay >/dev/null 2>&1; then
    yay -S --needed --noconfirm ghostty || echo "Could not install ghostty automatically via yay."
  fi
fi

# Link config
ln -sf "$SCRIPT_DIR/config" "$TARGET_DIR/config"
echo "Ghostty configuration linked to $TARGET_DIR/config"
