#!/usr/bin/env bash
# ==============================================================================
# adapters/os-macos/bootstrap.sh
# Top-level declarative bootstrap entrypoint for macOS AI Gateway nodes.
# Usage:
#   ./bootstrap.sh [--node mac-llm] [--dry-run]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET_NODE="mac-llm"
DRY_RUN=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --node)
            TARGET_NODE="$2"
            shift 2
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        *)
            echo "Unknown option: $1"
            echo "Usage: ./bootstrap.sh [--node <name>] [--dry-run]"
            exit 1
            ;;
    esac
done

echo "===================================================================="
echo "Sovereign AI Mesh Bootstrap - Node: $TARGET_NODE"
echo "===================================================================="

NODE_FILE="$REPO_ROOT/config/profiles/${TARGET_NODE}.yaml"
if [ ! -f "$NODE_FILE" ]; then
    echo "ERROR: Node manifest not found: $NODE_FILE"
    echo "Available nodes in config/profiles/:"
    ls "$REPO_ROOT/config/profiles"
    exit 1
fi

# 1. Render all configurations from inventory
echo "--> Generating mesh configs from inventory..."
if command -v uv >/dev/null 2>&1; then
    uv run --with pyyaml python3 "$REPO_ROOT/scripts/render_configs.py"
else
    python3 "$REPO_ROOT/scripts/render_configs.py"
fi

if [ "$DRY_RUN" = true ]; then
    echo "DRY-RUN enabled. Configs rendered. Skipping system changes."
    exit 0
fi

# 2. Run macOS provisioner
echo "--> Executing macOS system provisioning..."
bash "$SCRIPT_DIR/setup.sh"

echo ""
echo "SUCCESS: Node $TARGET_NODE is bootstrapped and active on the mesh."
