#!/usr/bin/env bash
# ==============================================================================
# iac/macos/setup.sh
# Idempotent provisioning runner for macOS AI Gateway nodes.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "===================================================================="
echo "Sovereign AI Vibe Coding - macOS Provisioning"
echo "===================================================================="

# 1. Homebrew Bundle
if command -v brew >/dev/null 2>&1; then
    echo "--> Installing / updating packages from Brewfile..."
    brew bundle --file="$SCRIPT_DIR/Brewfile" || true
else
    echo "ERROR: Homebrew is not installed. Please install from https://brew.sh first."
    exit 1
fi

# 2. System Defaults
echo "--> Applying system defaults..."
bash "$SCRIPT_DIR/defaults.sh"

# 3. Wired Memory Limit LaunchDaemon (Root)
echo "--> Installing wired memory limit LaunchDaemon (28GB)..."
if [ -f "$SCRIPT_DIR/launchd/com.vibesetup.iogpu-wired-limit.plist" ]; then
    sudo cp "$SCRIPT_DIR/launchd/com.vibesetup.iogpu-wired-limit.plist" /Library/LaunchDaemons/
    sudo chown root:wheel /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
    sudo chmod 644 /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
    sudo launchctl bootstrap system /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist 2>/dev/null || true
fi

# 4. User LaunchAgents & State Directories
echo "--> Installing user LaunchAgents and state directories..."
mkdir -p "$HOME/.local/bin" "$HOME/.local/state" "$HOME/.config/litellm" "$HOME/Library/LaunchAgents"

cp "$REPO_ROOT/templates/start-ai-gateway.sh" "$HOME/start-ai-gateway.sh"
chmod +x "$HOME/start-ai-gateway.sh"

cp "$REPO_ROOT/templates/plan-handoff-runner.sh" "$HOME/.local/bin/plan-handoff-runner.sh"
chmod +x "$HOME/.local/bin/plan-handoff-runner.sh"

cp "$SCRIPT_DIR/launchd/com.vibesetup.ai-gateway.plist" "$HOME/Library/LaunchAgents/"
cp "$SCRIPT_DIR/launchd/com.vibesetup.plan-handoff.plist" "$HOME/Library/LaunchAgents/"

launchctl bootstrap gui/"$(id -u)" "$HOME/Library/LaunchAgents/com.vibesetup.ai-gateway.plist" 2>/dev/null || true
launchctl bootstrap gui/"$(id -u)" "$HOME/Library/LaunchAgents/com.vibesetup.plan-handoff.plist" 2>/dev/null || true

# 5. Git Secrets & Global Pre-commit Protection
echo "--> Configuring machine-wide Git secret protection..."
mkdir -p "$HOME/.config/git/hooks"
cp "$REPO_ROOT/templates/git/ignore" "$HOME/.config/git/ignore"
cp "$REPO_ROOT/templates/git/hooks/pre-commit" "$HOME/.config/git/hooks/pre-commit"
cp "$REPO_ROOT/templates/git/hooks/pre-push" "$HOME/.config/git/hooks/pre-push"
chmod +x "$HOME/.config/git/hooks/pre-commit" "$HOME/.config/git/hooks/pre-push"
git config --global core.hooksPath "$HOME/.config/git/hooks"
git config --global core.excludesFile "$HOME/.config/git/ignore"

echo "=== macOS Provisioning Complete ==="
