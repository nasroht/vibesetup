#!/bin/bash
set -e

echo "Setting up OpenCode configuration..."

# Create config directory if it doesn't exist
mkdir -p ~/.config/opencode

echo "Creating symlink for opencode.json..."
ln -sf $(realpath adapters/apps/opencode/opencode.json) ~/.config/opencode/opencode.json

echo "OpenCode setup complete."
