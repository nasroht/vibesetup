#!/usr/bin/env bash
# ==============================================================================
# adapters/os-macos/defaults.sh
# Declarative macOS system configuration for always-on clamshell AI gateway.
# ==============================================================================

set -euo pipefail

echo "=== Applying macOS System Defaults ==="

# Prevent display sleep from killing background network tasks
sudo pmset -a tcpkeepalive 1 2>/dev/null || true

# Enable automatic power management wake on AC power
sudo pmset -a womp 1 2>/dev/null || true

# Disable quarantine dialog for downloaded developer binaries
defaults write com.apple.LaunchServices LSQuarantine -bool false

# Show hidden files in Finder
defaults write com.apple.finder AppleShowAllFiles -bool true

# Avoid creating .DS_Store files on network or USB volumes
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

echo "macOS defaults successfully applied."
