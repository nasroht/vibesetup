#!/bin/bash
set -euo pipefail

echo "Setting up ComfyUI..."

cd $(dirname $0)

# Create directories if needed
MODELS_DIR="~/.cache/comfyui/models"
if [ ! -d "$MODELS_DIR" ]; then
  mkdir -p $MODELS_DIR
fi

docker-compose up -d

echo "ComfyUI setup complete."
