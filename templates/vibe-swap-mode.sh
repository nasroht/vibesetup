#!/usr/bin/env bash
# ==============================================================================
# Sovereign AI Mesh - Mac Model Mode Switcher CLI
# Manually pre-warm or toggle between vibe-deep (coding) and vibe-research.
# ==============================================================================

export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$HOME/.cache/lm-studio/bin:/Applications/LM Studio.app/Contents/Resources/app/.webpack:$PATH"

MODE="${1:-status}"

case "$MODE" in
    research|vibe-research)
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Swapping to vibe-research (BigBang-v1)..."
        lms unload qwen3-coder-30b-a3b-instruct-mlx 2>/dev/null || true
        lms load endless-frontier_bigbang-v1 --gpu max -y
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] BigBang-v1 is active for deep research."
        ;;
    coding|vibe-deep|deep|default)
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Swapping to vibe-deep (Qwen3-Coder-30B-MoE)..."
        lms unload endless-frontier_bigbang-v1 2>/dev/null || true
        lms load qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 24576 -y
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Qwen3-Coder-30B is active for coding (24k context)."
        ;;
    status)
        echo "=== Active Model in LM Studio ==="
        lms ps
        ;;
    *)
        echo "Usage: vibe-swap-mode [coding | research | status]"
        exit 1
        ;;
esac
