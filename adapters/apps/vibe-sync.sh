#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "=== Running VibeSetup vibe-sync for Modular Apps ==="

dirs=("ssh" "ghostty" "vscode" "opencode" "litellm" "paseo" "comfyui" "open-webui")

for dir in "${dirs[@]}"; do
  app_dir="$REPO_ROOT/adapters/apps/$dir"
  if [ -d "$app_dir" ]; then
    echo "--> Processing app adapter: $dir..."
    if [ -f "$app_dir/install.sh" ]; then
      bash "$app_dir/install.sh"
    else
      echo "No install.sh found in $app_dir"
    fi
  else
    echo "Directory not found: $app_dir"
  fi
done

echo "=== vibe-sync complete. All application adapters synced. ==="

