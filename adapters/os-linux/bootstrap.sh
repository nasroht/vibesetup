#!/bin/bash
set -euo pipefail

# Check OS type
echo "Checking OS..."
if [ -f /etc/os-release ]; then
  . /etc/os-release
  if [[ "$ID" == "arch" || "$ID" == "cachyos" ]]; then
    echo "OS detected: $PRETTY_NAME"
  else
    echo "Error: Not Arch or CachyOS. Exiting." >&2
    exit 1
  fi
else
  if command -v pacman > /dev/null; then
    echo "OS detected via pacman"
  else
    echo "Error: Not Arch or CachyOS. Exiting." >&2
    exit 1
  fi
fi

echo "Installing base dependencies..."
sudo pacman -S --needed base-devel git || { echo "Package install failed" >&2; exit 1; }

# Install AUR helper
echo "Checking for AUR helper..."
if ! command -v paru > /dev/null; then
  if ! command -v yay > /dev/null; then
    echo "Installing paru..."
    sudo pacman -S --needed paru || { echo "paru install failed" >&2; exit 1; }
  else
    echo "yay detected, using it instead of paru"
  fi
else
  echo "paru detected"
fi

# Install packages from file
echo "Installing required packages..."
sudo pacman -S --needed $(grep -v '^#.*' adapters/os-linux/packages.txt | grep -v '^$' | xargs) || { echo "Package install failed" >&2; exit 1; }

# Enable services
echo "Enabling Docker and Tailscale..."
sudo systemctl enable --now docker tailscaled || { echo "Service enable failed" >&2; exit 1; }

# Add user to docker group
echo "Adding user to docker group..."
sudo usermod -aG docker $USER || { echo "Failed to add to docker group" >&2; exit 1; }

# Configure NVIDIA Container Toolkit
echo "Configuring NVIDIA Container Toolkit..."
if command -v nvidia-ctk > /dev/null 2>&1; then
  sudo nvidia-ctk runtime configure --runtime=docker || { echo "NVIDIA config failed" >&2; exit 1; }
  sudo systemctl reload docker || { echo "Docker reload failed" >&2; exit 1; }
fi

# Step 3: Authenticate / Verify Tailscale
echo "=== Checking Tailscale Authentication ==="
if ! tailscale status > /dev/null 2>&1; then
  echo "Tailscale is not authenticated. Launching 'sudo tailscale up'..."
  echo "Please complete the interactive authentication in your browser if prompted:"
  sudo tailscale up --operator="$USER" || echo "Tailscale setup encountered an issue; you can run 'sudo tailscale up' manually later."
else
  echo "Tailscale is already authenticated. Current IP: $(tailscale ip -4 2>/dev/null || true)"
fi

# Step 4: Run User & Application Setup
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "=== Running User & Application Setup (setup.sh) ==="
if [ -f "$SCRIPT_DIR/setup.sh" ]; then
  bash "$SCRIPT_DIR/setup.sh"
fi

# Step 5: Activate GameMode Hooks
echo "=== Activating GameMode Hooks ==="
mkdir -p "$HOME/.config"
if [ -f "$SCRIPT_DIR/gamemode/gamemode.ini" ]; then
  cp "$SCRIPT_DIR/gamemode/gamemode.ini" "$HOME/.config/gamemode.ini"
  echo "GameMode hooks deployed to $HOME/.config/gamemode.ini"
fi

# Step 6: Configure Hyprland Integration
echo "=== Configuring Hyprland Integration ==="
HYPR_DIR="$HOME/.config/hypr"
mkdir -p "$HYPR_DIR/scripts"
if [ -f "$SCRIPT_DIR/hyprland/scripts/toggle-audio-sink.sh" ]; then
  cp "$SCRIPT_DIR/hyprland/scripts/toggle-audio-sink.sh" "$HYPR_DIR/scripts/toggle-audio-sink.sh"
  chmod +x "$HYPR_DIR/scripts/toggle-audio-sink.sh"
fi
if [ -f "$SCRIPT_DIR/hyprland/vibesetup.conf" ]; then
  cp "$SCRIPT_DIR/hyprland/vibesetup.conf" "$HYPR_DIR/vibesetup.conf"
  # Ensure hyprland.conf sources vibesetup.conf if present
  if [ -f "$HYPR_DIR/hyprland.conf" ]; then
    if ! grep -q "vibesetup.conf" "$HYPR_DIR/hyprland.conf"; then
      echo -e "\n# VibeSetup Additions (Ghostty Alt+Space, Blur, Gaming VRR, Audio)\nsource = ~/.config/hypr/vibesetup.conf" >> "$HYPR_DIR/hyprland.conf"
      echo "Appended vibesetup.conf source directive to $HYPR_DIR/hyprland.conf"
    fi
  else
    echo -e "# Hyprland Configuration with VibeSetup\nsource = ~/.config/hypr/vibesetup.conf" > "$HYPR_DIR/hyprland.conf"
    echo "Created $HYPR_DIR/hyprland.conf sourcing vibesetup.conf"
  fi
fi

echo "=========================================================="
echo " Bootstrap and setup complete!"
echo " Note: Run 'newgrp docker' or log out and back in to apply"
echo " docker group membership without a full system reboot."
echo "=========================================================="
