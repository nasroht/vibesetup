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
sudo nvidia-ctk runtime configure --runtime=docker || { echo "NVIDIA config failed" >&2; exit 1; }
sudo systemctl reload docker || { echo "Docker reload failed" >&2; exit 1; }

echo "Bootstrap complete! Reboot recommended for group changes."