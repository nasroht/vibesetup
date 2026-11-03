#!/bin/bash
set -euo pipefail

echo "Setting up Paseo configuration..."

cd $(dirname $0)

# Create config directory if needed
CONFIG_DIR="~/.config/paseo"
if [ ! -d "$CONFIG_DIR" ]; then
  mkdir -p $CONFIG_DIR
fi

cp paseo.config.json $CONFIG_DIR/config.json

echo "Paseo configured successfully."
