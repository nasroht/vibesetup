#!/usr/bin/env bash

export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$HOME/.cache/lm-studio/bin:/Applications/LM Studio.app/Contents/Resources/app/.webpack:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export PYTHONPATH="$HOME/.local/bin:$PYTHONPATH"

echo "===================================================================="
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting AI Gateway (Boot Time: $(sysctl -n kern.boottime))"

# Wired limit is set automatically at boot by /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
# Only attempt sudo non-interactively if not already set to 28672
if [ "$(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null)" != "28672" ]; then
    sudo -n /usr/sbin/sysctl iogpu.wired_limit_mb=28672 2>/dev/null || true
fi
echo "[$(date '+%Y-%m-%d %H:%M:%S')] iogpu.wired_limit_mb = $(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null)"

# Load secrets securely from untracked XDG user config file if present
if [ -f "$HOME/.config/vibesetup/secrets.env" ]; then
    set -a
    source "$HOME/.config/vibesetup/secrets.env"
    set +a
fi

# Load GEMINI_API_KEY from Keychain if not already set from secrets.env
if [ -z "$GEMINI_API_KEY" ]; then
    export GEMINI_API_KEY="$(security find-generic-password -a "$USER" -s "GEMINI_API_KEY" -w 2>/dev/null)"
fi
if [ -z "$GEMINI_API_KEY" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: GEMINI_API_KEY not found in Keychain or ~/.config/vibesetup/secrets.env."
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] GEMINI_API_KEY loaded successfully."
fi

# Load OPENROUTER_API_KEY from Keychain if not already set from secrets.env
if [ -z "$OPENROUTER_API_KEY" ]; then
    export OPENROUTER_API_KEY="$(security find-generic-password -a "$USER" -s "OPENROUTER_API_KEY" -w 2>/dev/null)"
fi
if [ -z "$OPENROUTER_API_KEY" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] INFO: OPENROUTER_API_KEY not configured."
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] OPENROUTER_API_KEY loaded successfully."
fi

# Ensure LM Studio server is running and the 30B MLX + Nomic Embedding models are loaded
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Ensuring LM Studio server is running..."
lms server start
# LLM residency belongs to the dispatcher; gateway restarts must not load/swap it.
if ! lms ps 2>/dev/null | grep -q "text-embedding-nomic-embed-text-v1.5"; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Loading text-embedding-nomic-embed-text-v1.5..."
    lms load text-embedding-nomic-embed-text-v1.5 --gpu max -y
fi

# Determine Tailscale IPv4 address to bind LiteLLM exclusively to Tailscale mesh interface
TS_IP="$(/Applications/Tailscale.app/Contents/MacOS/Tailscale ip -4 2>/dev/null || tailscale ip -4 2>/dev/null || true)"
if [ -z "$TS_IP" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Tailscale IP not detected yet, retrying for up to 10s..."
    for i in {1..10}; do
        sleep 1
        TS_IP="$(/Applications/Tailscale.app/Contents/MacOS/Tailscale ip -4 2>/dev/null || tailscale ip -4 2>/dev/null || true)"
        if [ -n "$TS_IP" ]; then
            break
        fi
    done
fi

if [ -z "$TS_IP" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Falling back to 100.105.134.125"
    TS_IP="100.105.134.125"
fi

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Launching LiteLLM proxy on ${TS_IP}:4000 (Tailscale interface only)..."
export PYTHONPATH="$HOME/.config/litellm${PYTHONPATH:+:$PYTHONPATH}"
exec caffeinate -s /Users/nasroht/.local/bin/litellm --config /Users/nasroht/.config/litellm/config.yaml --host "$TS_IP" --port 4000
