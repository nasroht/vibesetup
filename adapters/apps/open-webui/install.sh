#!/bin/bash
set -euo pipefail

echo "Setting up Open WebUI..."

cd $(dirname $0)

# Create persistent data directory if needed
WEBUI_DIR="~/.local/share/open-webui"
if [ ! -d "$WEBUI_DIR" ]; then
  mkdir -p $WEBUI_DIR
fi

docker-compose up -d

echo "Open WebUI setup complete."
