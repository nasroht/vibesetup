#!/usr/bin/env bash

export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$HOME/.cache/lm-studio/bin:/Applications/LM Studio.app/Contents/Resources/app/.webpack:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# Wired limit is set automatically at boot by /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
# Only attempt sudo non-interactively if not already set to 28672
if [ "$(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null)" != "28672" ]; then
    sudo -n /usr/sbin/sysctl iogpu.wired_limit_mb=28672 2>/dev/null || true
fi

export GEMINI_API_KEY="your_gemini_api_key_here"

# Ensure LM Studio server is running and the 30B MLX + Nomic Embedding models are loaded
lms server start
if ! lms ps 2>/dev/null | grep -q "qwen3-coder-30b-a3b-instruct-mlx"; then
    lms load qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 32768 -y
fi
if ! lms ps 2>/dev/null | grep -q "text-embedding-nomic-embed-text-v1.5"; then
    lms load text-embedding-nomic-embed-text-v1.5 --gpu max -y
fi

exec caffeinate -s /Users/nasroht/.local/bin/litellm --config /Users/nasroht/.config/litellm/config.yaml --host 0.0.0.0 --port 4000
