#!/bin/bash
set -e

echo "Setting up SSH configuration..."

# Create .ssh directory if it doesn't exist
echo "Creating ~/.ssh directory..."
mkdir -p ~/.ssh
chmod 700 ~/.ssh

echo "Merging SSH config..."
cp -n adapters/apps/ssh/config.template ~/.ssh/config || exit 1
chmod 600 ~/.ssh/config

echo "SSH setup complete."
