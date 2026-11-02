#!/usr/bin/env bash
# ==============================================================================
# adapters/os-macos/setup.sh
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

cp "$REPO_ROOT/templates/services/start-ai-gateway.sh" "$HOME/start-ai-gateway.sh"
chmod +x "$HOME/start-ai-gateway.sh"

cp "$SCRIPT_DIR/launchd/com.vibesetup.ai-gateway.plist" "$HOME/Library/LaunchAgents/"
launchctl bootstrap gui/"$(id -u)" "$HOME/Library/LaunchAgents/com.vibesetup.ai-gateway.plist" 2>/dev/null || true

# 5. Git Secrets & Global Pre-commit Protection
echo "--> Configuring machine-wide Git secret protection..."
mkdir -p "$HOME/.config/git/hooks"
cp "$REPO_ROOT/templates/configs/git/ignore" "$HOME/.config/git/ignore"
cp "$REPO_ROOT/templates/configs/git/hooks/pre-commit" "$HOME/.config/git/hooks/pre-commit"
cp "$REPO_ROOT/templates/configs/git/hooks/pre-push" "$HOME/.config/git/hooks/pre-push"
chmod +x "$HOME/.config/git/hooks/pre-commit" "$HOME/.config/git/hooks/pre-push"
git config --global core.hooksPath "$HOME/.config/git/hooks"
git config --global core.excludesFile "$HOME/.config/git/ignore"

# 6. OpenCode MCP Server Tools
echo "--> Ensuring OpenCode MCP server tools..."
if command -v uv >/dev/null 2>&1; then
    uv tool install mcp-server-git 2>/dev/null || true
    uv tool install mcp-server-fetch 2>/dev/null || true
    uv tool install --with "mcp<2" mcp-server-sqlite 2>/dev/null || true
fi

# 7. Deprecated Peripherals Cleanup (Deskflow & KDE Connect)
echo "--> Cleaning deprecated peripherals & login items..."
pkill -9 -f Deskflow 2>/dev/null || true
pkill -9 -f kdeconnect 2>/dev/null || true
brew uninstall --cask kde-connect 2>/dev/null || true
rm -rf "/Applications/Deskflow.app" "/Applications/KDE Connect.app"
rm -rf "$HOME/Library/Application Support/Deskflow" "$HOME/.config/deskflow" "$HOME/.config/kdeconnect"

# Remove from macOS Login Items
osascript -e 'tell application "System Events" to repeat with item_name in {"Deskflow", "KDE Connect"}
    try
        delete login item item_name
    end try
end repeat' 2>/dev/null || true

echo "=== macOS Provisioning Complete ==="
