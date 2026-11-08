#!/usr/bin/env bash
# ==============================================================================
# vibe-deck — One-Key "Coffee Shop Cyberdeck" Layout for AeroSpace (Alt + D)
# Builds a 3-pane tiled layout on Workspace 6:music:
#   - Left (50%):         Safari
#   - Top-Right (25%):    cliamp (Omarchy Linux Retro Coffee Shop Vibe Playlist)
#   - Bottom-Right (25%): cava (Catppuccin Mocha 60fps Audio Spectrum Visualizer)
# ==============================================================================

AERO="/opt/homebrew/bin/aerospace"
TARGET_WS="6:music"

# 1. Close any stale Cyberdeck terminal windows so we get a fresh layout
OLD_CLIAMP=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep "Cyberdeck Cliamp" | cut -d'|' -f1)
for wid in $OLD_CLIAMP; do "$AERO" close --window-id "$wid" 2>/dev/null || true; done

OLD_CAVA=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep "Cyberdeck Cava" | cut -d'|' -f1)
for wid in $OLD_CAVA; do "$AERO" close --window-id "$wid" 2>/dev/null || true; done
pkill -f "cliamp --playlist Omarchy" 2>/dev/null || true

# 2. Ensure Safari is open with at least one window
osascript -e 'tell application "Safari"
  activate
  if (count of windows) is 0 then
    make new document
  end if
end tell' >/dev/null 2>&1 || open -a Safari

# Wait up to 2s for Safari window to register in AeroSpace
SAFARI_WID=""
for _ in {1..20}; do
  SAFARI_WID=$("$AERO" list-windows --all --format '%{window-id}|%{app-name}' 2>/dev/null | grep "|Safari$" | head -n 1 | cut -d'|' -f1)
  [ -n "$SAFARI_WID" ] && break
  sleep 0.1
done

# 3. Launch Top-Right (cliamp with Omarchy playlist) and Bottom-Right (cava)
open -na /Applications/Ghostty.app --args \
  --title="Cyberdeck Cliamp" \
  -e /opt/homebrew/bin/cliamp --playlist Omarchy --start-theme catppuccin --auto-play --expanded

open -na /Applications/Ghostty.app --args \
  --title="Cyberdeck Cava" \
  -e /opt/homebrew/bin/cava

# Wait up to 3s for both Ghostty windows to register
CLIAMP_WID=""
CAVA_WID=""
for _ in {1..30}; do
  [ -z "$CLIAMP_WID" ] && CLIAMP_WID=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep "Cyberdeck Cliamp" | head -n 1 | cut -d'|' -f1)
  [ -z "$CAVA_WID" ] && CAVA_WID=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep "Cyberdeck Cava" | head -n 1 | cut -d'|' -f1)
  if [ -n "$CLIAMP_WID" ] && [ -n "$CAVA_WID" ]; then
    break
  fi
  sleep 0.1
done

# 4. Assemble the 3-pane tree on 6:Misc (Left: Safari, Top-Right: cliamp, Bottom-Right: cava)
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree

if [ -n "$SAFARI_WID" ]; then
  "$AERO" move-node-to-workspace --window-id "$SAFARI_WID" "$TARGET_WS"
fi
if [ -n "$CLIAMP_WID" ]; then
  "$AERO" move-node-to-workspace --window-id "$CLIAMP_WID" "$TARGET_WS"
fi
if [ -n "$CAVA_WID" ]; then
  "$AERO" move-node-to-workspace --window-id "$CAVA_WID" "$TARGET_WS"
fi

sleep 0.15
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree
"$AERO" layout tiles horizontal

# Ensure Safari is far-left, and Cava is joined vertically below Cliamp on the right
if [ -n "$SAFARI_WID" ]; then
  "$AERO" focus --window-id "$SAFARI_WID"
  "$AERO" move left 2>/dev/null || true
  "$AERO" move left 2>/dev/null || true
fi

if [ -n "$CAVA_WID" ]; then
  "$AERO" focus --window-id "$CAVA_WID"
  "$AERO" move right 2>/dev/null || true
  "$AERO" join-with left 2>/dev/null || true
fi

if [ -n "$CLIAMP_WID" ]; then
  "$AERO" focus --window-id "$CLIAMP_WID"
fi
