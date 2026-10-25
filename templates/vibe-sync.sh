#!/usr/bin/env bash
# ==============================================================================
# Sovereign AI Mesh Synchronization Utility (macOS)
# Renders templates, deploys configs locally, and syncs with Windows speed node.
# ==============================================================================
set -euo pipefail

REPO_ROOT="$HOME/Projects/vibesetup"
if [ ! -d "$REPO_ROOT" ]; then
    echo "❌ Error: Repository not found at $REPO_ROOT"
    exit 1
fi

echo "🔄 [vibe-sync] Synchronizing Sovereign AI Mesh from macOS..."
cd "$REPO_ROOT"

if [ "${1:-}" = "--local-only" ]; then
    python3 scripts/render_configs.py --deploy
else
    python3 scripts/render_configs.py --deploy --sync-mesh
fi

echo "✨ [vibe-sync] Mesh is fully synchronized!"
