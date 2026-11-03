#!/bin/bash
set -e

echo "Installing VS Code extensions..."

if command -v code &> /dev/null; then
  while IFS= read -r ext; do
    echo "Installing $ext..."
    code --install-extension "$ext" --force || {
      echo "Failed to install $ext" >&2
      exit 1
    }
  done < adapters/apps/vscode/extensions.txt
else
  echo "VS Code not found on PATH. Skipping extension installation."
fi

echo "Creating settings symlink..."
mkdir -p ~/.config/Code/User
ln -sf $(realpath adapters/apps/vscode/settings.json) ~/.config/Code/User/settings.json

echo "VS Code setup complete."
