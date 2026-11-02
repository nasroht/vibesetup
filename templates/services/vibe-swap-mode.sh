#!/usr/bin/env bash
# ==============================================================================
# Sovereign AI Mesh - Mac Model Mode Switcher CLI
# Manually pre-warm or toggle between vibe-deep (coding) and vibe-research.
# ==============================================================================

export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$HOME/.cache/lm-studio/bin:/Applications/LM Studio.app/Contents/Resources/app/.webpack:$PATH"

MODE="${1:-status}"

request_mode() {
    local mode="$1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Requesting dispatcher switch to vibe-${mode}..."
    curl --fail --silent --show-error --max-time 300 \
        --request POST "http://127.0.0.1:1235/_control/swap/${mode}" || {
        echo "Dispatcher refused or could not verify the model switch; resident model was not forcibly unloaded." >&2
        return 1
    }
    echo
}

case "$MODE" in
    research|vibe-research)
        request_mode research || exit 1
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Dispatcher verified vibe-research readiness."
        ;;
    coding|vibe-deep|deep|default)
        request_mode deep || exit 1
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] Dispatcher verified vibe-deep readiness (24k context, parallel 1)."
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
