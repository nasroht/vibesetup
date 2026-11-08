#!/usr/bin/env bash
# ==============================================================================
# vibe-deck — One-Key "Coffee Shop Music Deck" for AeroSpace (Alt + D)
# Builds a Top / Bottom vertical split on Workspace 6:music (leaving 1:web untouched):
#   - Top (~65% height):    Spotify.app (Spicetify Catppuccin Mocha + StreamBeats Lofi)
#   - Bottom (~35% height): cava (Full-width Catppuccin Mocha 60fps Spectrum Visualizer)
# ==============================================================================

AERO="/opt/homebrew/bin/aerospace"
TARGET_WS="6:music"
PLAYLIST_URI="${1:-spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO}" # StreamBeats - Lofi by Harris Heller

# 1. Clean up any stale Cyberdeck Cava windows so we get a fresh layout
pkill -x cava 2>/dev/null || true
OLD_CAVA=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep -iE "Cyberdeck Cava|^[^|]+\|cava$" | cut -d'|' -f1)
for wid in $OLD_CAVA; do "$AERO" close --window-id "$wid" 2>/dev/null || true; done

# 2. Launch official Spotify.app (Spicetify Catppuccin Mocha) & auto-play StreamBeats Lofi
open -a Spotify
for _ in {1..30}; do
  if pgrep -x "Spotify" >/dev/null 2>&1; then
    break
  fi
  sleep 0.15
done
osascript -e "tell application \"Spotify\" to play track \"$PLAYLIST_URI\"" >/dev/null 2>&1 || true

# 3. Launch Bottom pane (cava in Ghostty)
open -na /Applications/Ghostty.app --args \
  --title="Cyberdeck Cava" \
  -e /opt/homebrew/bin/cava

# 4. Wait up to 4s for Spotify and Cava windows to register in AeroSpace
SPOTIFY_WID=""
CAVA_WID=""
for _ in {1..40}; do
  [ -z "$SPOTIFY_WID" ] && SPOTIFY_WID=$("$AERO" list-windows --all --format '%{window-id}|%{app-name}' 2>/dev/null | grep "|Spotify$" | head -n 1 | cut -d'|' -f1)
  [ -z "$CAVA_WID" ]    && CAVA_WID=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep -iE "Cyberdeck Cava|cava" | head -n 1 | cut -d'|' -f1)
  if [ -n "$SPOTIFY_WID" ] && [ -n "$CAVA_WID" ]; then
    break
  fi
  sleep 0.1
done

# Re-trigger playlist playback once Spotify window is fully initialized
osascript -e "tell application \"Spotify\" to play track \"$PLAYLIST_URI\"" >/dev/null 2>&1 || true

# 5. Assemble Top (Spotify ~65%) / Bottom (Cava ~35%) split on 6:music
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree

[ -n "$SPOTIFY_WID" ] && "$AERO" move-node-to-workspace --window-id "$SPOTIFY_WID" "$TARGET_WS" 2>/dev/null || true
[ -n "$CAVA_WID" ]    && "$AERO" move-node-to-workspace --window-id "$CAVA_WID" "$TARGET_WS" 2>/dev/null || true

sleep 0.2
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree
"$AERO" layout tiles vertical

if [ -n "$SPOTIFY_WID" ]; then
  "$AERO" focus --window-id "$SPOTIFY_WID"
  "$AERO" move up 2>/dev/null || true
  "$AERO" resize smart +140 2>/dev/null || true
fi
