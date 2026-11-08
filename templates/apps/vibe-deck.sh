#!/usr/bin/env bash
# ==============================================================================
# vibe-deck — One-Key "Coffee Shop Cyberdeck" Layout for AeroSpace (Alt + D)
# Builds a 3-pane tiled layout on Workspace 6:music:
#   - Left (50%):         Safari
#   - Top-Right (25%):    Spotify.app (Spicetify Catppuccin Mocha + StreamBeats Lofi)
#   - Bottom-Right (25%): cava (Catppuccin Mocha 60fps Audio Spectrum Visualizer)
# ==============================================================================

AERO="/opt/homebrew/bin/aerospace"
TARGET_WS="6:music"
PLAYLIST_URI="${1:-spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO}" # StreamBeats - Lofi by Harris Heller

# 1. Clean up any stale Cyberdeck Cava windows so we get a fresh layout
pkill -x cava 2>/dev/null || true
OLD_CAVA=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep -iE "Cyberdeck Cava|^[^|]+\|cava$" | cut -d'|' -f1)
for wid in $OLD_CAVA; do "$AERO" close --window-id "$wid" 2>/dev/null || true; done

# 2. Ensure Safari is open with at least one window
osascript -e 'tell application "Safari"
  activate
  if (count of windows) is 0 then
    make new document
  end if
end tell' >/dev/null 2>&1 || open -a Safari

# 3. Launch official Spotify.app (Spicetify Catppuccin Mocha) & auto-play StreamBeats Lofi
open -a Spotify
for _ in {1..30}; do
  if pgrep -x "Spotify" >/dev/null 2>&1; then
    break
  fi
  sleep 0.15
done
osascript -e "tell application \"Spotify\" to play track \"$PLAYLIST_URI\"" >/dev/null 2>&1 || true

# 4. Launch Bottom-Right (cava in Ghostty)
open -na /Applications/Ghostty.app --args \
  --title="Cyberdeck Cava" \
  -e /opt/homebrew/bin/cava

# 5. Wait up to 4s for Safari, Spotify, and Cava windows to register in AeroSpace
SAFARI_WID=""
SPOTIFY_WID=""
CAVA_WID=""
for _ in {1..40}; do
  [ -z "$SAFARI_WID" ]  && SAFARI_WID=$("$AERO" list-windows --all --format '%{window-id}|%{app-name}' 2>/dev/null | grep "|Safari$" | head -n 1 | cut -d'|' -f1)
  [ -z "$SPOTIFY_WID" ] && SPOTIFY_WID=$("$AERO" list-windows --all --format '%{window-id}|%{app-name}' 2>/dev/null | grep "|Spotify$" | head -n 1 | cut -d'|' -f1)
  [ -z "$CAVA_WID" ]    && CAVA_WID=$("$AERO" list-windows --all --format '%{window-id}|%{window-title}' 2>/dev/null | grep "Cyberdeck Cava" | head -n 1 | cut -d'|' -f1)
  if [ -n "$SAFARI_WID" ] && [ -n "$SPOTIFY_WID" ] && [ -n "$CAVA_WID" ]; then
    break
  fi
  sleep 0.1
done

# Re-trigger playlist playback once Spotify window is fully initialized
osascript -e "tell application \"Spotify\" to play track \"$PLAYLIST_URI\"" >/dev/null 2>&1 || true

# 6. Assemble the 3-pane tree on 6:music (Left: Safari, Top-Right: Spotify, Bottom-Right: Cava)
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree

[ -n "$SAFARI_WID" ]  && "$AERO" move-node-to-workspace --window-id "$SAFARI_WID" "$TARGET_WS" 2>/dev/null || true
[ -n "$SPOTIFY_WID" ] && "$AERO" move-node-to-workspace --window-id "$SPOTIFY_WID" "$TARGET_WS" 2>/dev/null || true
[ -n "$CAVA_WID" ]    && "$AERO" move-node-to-workspace --window-id "$CAVA_WID" "$TARGET_WS" 2>/dev/null || true

sleep 0.2
"$AERO" workspace "$TARGET_WS"
"$AERO" flatten-workspace-tree
"$AERO" layout tiles horizontal

# Place Safari on the Left, Spotify on the Right, and join Cava vertically under Spotify
if [ -n "$SAFARI_WID" ]; then
  "$AERO" focus --window-id "$SAFARI_WID"
  "$AERO" move left 2>/dev/null || true
  "$AERO" move left 2>/dev/null || true
fi

if [ -n "$SPOTIFY_WID" ]; then
  "$AERO" focus --window-id "$SPOTIFY_WID"
  "$AERO" move right 2>/dev/null || true
fi

if [ -n "$CAVA_WID" ]; then
  "$AERO" focus --window-id "$CAVA_WID"
  "$AERO" move right 2>/dev/null || true
  "$AERO" join-with left 2>/dev/null || true
fi

if [ -n "$SPOTIFY_WID" ]; then
  "$AERO" focus --window-id "$SPOTIFY_WID"
fi
