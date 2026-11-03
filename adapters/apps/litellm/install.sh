#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$HOME/.config/litellm"

echo "Setting up LiteLLM gateway adapter..."

mkdir -p "$CONFIG_DIR"
cp "$SCRIPT_DIR/litellm-config.yaml" "$CONFIG_DIR/config.yaml"

# If docker is installed, verify container compose can run
if command -v docker >/dev/null 2>&1; then
  echo "Docker detected: LiteLLM can be run via docker compose in $SCRIPT_DIR"
fi

echo "LiteLLM gateway adapter configured successfully."
