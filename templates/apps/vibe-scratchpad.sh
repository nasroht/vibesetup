#!/usr/bin/env bash
# ==============================================================================
# vibe-scratchpad — AeroSpace Quake-Style Floating Scratchpad Pocket (Alt + S)
# Summons a persistent floating Ghostty terminal onto the active workspace,
# or stashes it back into hidden workspace 'S' when pressed again.
# ==============================================================================

AERO="/opt/homebrew/bin/aerospace"
CUR_WS=$("$AERO" list-workspaces --focused 2>/dev/null)

# Locate existing Vibe Scratchpad window
MATCH=$("$AERO" list-windows --all --format '%{window-id}|%{workspace}|%{window-title}' 2>/dev/null | grep "Vibe Scratchpad" | head -n 1)

if [ -z "$MATCH" ]; then
  open -na /Applications/Ghostty.app --args \
    --title="Vibe Scratchpad" \
    --window-width=105 \
    --window-height=30 \
    --window-decoration=true \
    -e /bin/zsh -i -c "fastfetch; exec /bin/zsh"
  exit 0
fi

WIN_ID="${MATCH%%|*}"
REST="${MATCH#*|}"
WIN_WS="${REST%%|*}"

if [ "$WIN_WS" = "$CUR_WS" ]; then
  "$AERO" move-node-to-workspace --window-id "$WIN_ID" "S"
else
  "$AERO" move-node-to-workspace --window-id "$WIN_ID" "$CUR_WS"
  "$AERO" focus --window-id "$WIN_ID"
fi
