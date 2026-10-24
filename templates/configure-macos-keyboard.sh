#!/usr/bin/env bash
# ==============================================================================
# configure-macos-keyboard.sh
# Synchronizes macOS keyboard timing & typing behavior to match Windows 11:
# - Delay Until Repeat: 33 ticks (~495 ms, matching Windows KeyboardDelay = 1 / 500ms)
# - Key Repeat Rate: 2 ticks (~30 ms, matching Windows KeyboardSpeed = 31 / 30 chars/sec)
# - Disable iOS-style Press-and-Hold accent bubble so keys repeat smoothly on hold
# - Disable intrusive auto-correction, auto-capitalization, and period substitution
# - Enable full keyboard dialog navigation (Tab navigates all modal buttons)
# ==============================================================================

set -euo pipefail

echo "==> Configuring macOS keyboard timing to match Windows 11..."

# 1. Delay until repeat (InitialKeyRepeat: 33 ticks = ~495ms; Windows default is 500ms)
defaults write -g InitialKeyRepeat -int 33

# 2. Key repeat speed (KeyRepeat: 2 ticks = ~30ms interval; Windows Speed 31 is ~33ms)
defaults write -g KeyRepeat -int 2

# 3. Disable Press-and-Hold accent popup so holding a key repeats natively like Windows
defaults write -g ApplePressAndHoldEnabled -bool false

# 4. Disable text substitutions that cause typing lag or unwanted code changes
defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
defaults write -g NSAutomaticCapitalizationEnabled -bool false
defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false

# 5. Enable Full Keyboard Access (Tab navigates all buttons in dialogs/modals)
defaults write -g AppleKeyboardUIMode -int 2

# Flush preferences cache
killall cfprefsd 2>/dev/null || true

echo "==> Keyboard settings successfully applied!"
echo "NOTE: Log out and log back in (or restart) for all running applications to inherit the new key repeat speed."
