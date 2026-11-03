#!/bin/bash
set -euo pipefail

# Constants
color_red='\e[31m'
color_green='\e[32m'
color_yellow='\e[33m'
color_blue='\e[34m'
color_reset='\e[0m'

# Create config directories
echo -e "${color_blue}Creating configuration directories...${color_reset}"
mkdir -p ~/.config/systemd/user ~/.config/gamemode.ini.d ~/.config/opencode ~/.config/Code/User

echo -e "${color_blue}Setting up systemd user units...${color_reset}"
# Enable user units if present
echo -e "${color_yellow}Checking for systemd unit files...${color_reset}"
for unit in adapters/os-linux/systemd/*.service; do
  if [ -f "$unit" ]; then
    echo -e "${color_green}Enabling $unit...${color_reset}"
systemctl --user enable $(basename "$unit") || { echo -e "${color_red}Failed to enable $unit" >&2; exit 1; }
  fi
done

# Validate Tailscale status
echo -e "${color_blue}Verifying Tailscale...${color_reset}"
if ! tailscale status > /dev/null 2>&1; then
  echo -e "${color_red}Tailscale not running. Starting...${color_reset}"
sudo systemctl start tailscaled || { echo "Tailscale startup failed" >&2; exit 1; }
fi

echo -e "${color_green}Tailscale IP: $(tailscale ip -4)${color_reset}"
# Invoke app install scripts via vibe-sync
echo -e "${color_blue}Setting up modular applications...${color_reset}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

if [ -f "$REPO_ROOT/adapters/apps/vibe-sync.sh" ]; then
  bash "$REPO_ROOT/adapters/apps/vibe-sync.sh"
fi

echo -e "${color_green}Setup complete!${color_reset}"