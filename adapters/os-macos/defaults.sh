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

# AeroSpace & Tiling WM stability defaults
defaults write com.apple.spaces spans-displays -bool true
defaults write com.apple.dock expose-group-apps -bool true

# Hyprland-style window drag anywhere (Ctrl + Cmd + Left-Drag)
defaults write -g NSWindowShouldDragOnGesture -bool true

# Zero-latency window animations and Dock reveal
defaults write -g NSAutomaticWindowAnimationsEnabled -bool false
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock autohide-time-modifier -float 0.15

# Keep stock macOS menu bar visible (Single-bar native mode)
defaults write NSGlobalDomain _HIHideMenuBar -bool false
defaults write -g AppleMenuBarVisibleInFullscreen -bool true
defaults write NSGlobalDomain SLSMenuBarUseBlurredAppearance -bool false
osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to false' 2>/dev/null || true

echo "macOS defaults successfully applied."
