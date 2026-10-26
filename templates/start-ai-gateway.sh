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

# Load GEMINI_API_KEY securely from Keychain or untracked XDG user config file
if [ -z "$GEMINI_API_KEY" ]; then
    export GEMINI_API_KEY="$(security find-generic-password -a "$USER" -s "GEMINI_API_KEY" -w 2>/dev/null)"
fi
if [ -z "$GEMINI_API_KEY" ] && [ -f "$HOME/.config/vibesetup/secrets.env" ]; then
    set -a
    source "$HOME/.config/vibesetup/secrets.env"
    set +a
fi
if [ -z "$GEMINI_API_KEY" ]; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: GEMINI_API_KEY not found in Keychain or ~/.config/vibesetup/secrets.env."
else
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] GEMINI_API_KEY loaded successfully."
fi

# Ensure LM Studio server is running and the 30B MLX + Nomic Embedding models are loaded
echo "[$(date '+%Y-%m-%d %H:%M:%S')] Ensuring LM Studio server is running..."
lms server start
if ! lms ps 2>/dev/null | grep -q "qwen3-coder-30b-a3b-instruct-mlx"; then
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Loading qwen3-coder-30b-a3b-instruct-mlx (32k context)..."
    lms load qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 32768 -y
fi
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
exec caffeinate -s /Users/nasroht/.local/bin/litellm --config /Users/nasroht/.config/litellm/config.yaml --host "$TS_IP" --port 4000
