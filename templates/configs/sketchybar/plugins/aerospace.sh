#!/usr/bin/env bash
# AeroSpace Workspace Pill Updater with Dynamic App Vector Glyphs

TARGET_WS="$1"
FOCUSED="${FOCUSED_WORKSPACE:-$(/opt/homebrew/bin/aerospace list-workspaces --focused 2>/dev/null)}"
BASE_NAME="${TARGET_WS#*:}"

# Query open apps in this workspace and map to Nerd Font glyphs
APPS=$(/opt/homebrew/bin/aerospace list-windows --workspace "$TARGET_WS" --format '%{app-name}' 2>/dev/null | sort -u)
GLYPHS=""
if [ -n "$APPS" ]; then
  while IFS= read -r app; do
    case "$app" in
      *Ghostty*|*Terminal*|*iTerm*|*Alacritty*|*WezTerm*) GLYPHS+=" " ;;
      *Code*|*Antigravity*|*Cursor*|*Zed*|*Xcode*)        GLYPHS+=" 󰨞" ;;
      *Safari*)                                           GLYPHS+=" 󰀹" ;;
      *Chrome*|*Brave*|*Arc*|*Firefox*)                   GLYPHS+=" 󰊯" ;;
      *LM\ Studio*|*Codex*|*Ollama*|*ChatGPT*)            GLYPHS+=" 󰚩" ;;
      *Spotify*|*Music*)                                  GLYPHS+=" 󰓇" ;;
      *Finder*)                                           GLYPHS+=" 󰀶" ;;
      *Discord*|*Slack*|*Messages*)                       GLYPHS+=" 󰙯" ;;
      *System\ Settings*)                                 GLYPHS+=" 󰒓" ;;
      *Paseo*)                                            GLYPHS+=" 󰆍" ;;
      ?*)                                                 GLYPHS+=" 󰣆" ;;
    esac
  done <<< "$APPS"
fi

LABEL="${BASE_NAME}${GLYPHS}"

if [ "$TARGET_WS" = "$FOCUSED" ]; then
  sketchybar --set "$NAME" \
    label="$LABEL" \
    background.color=0xffcba6f7 \
    background.border_color=0xffcba6f7 \
    icon.color=0xff11111b \
    label.color=0xff11111b
elif [ -n "$APPS" ]; then
  sketchybar --set "$NAME" \
    label="$LABEL" \
    background.color=0xf01e1e2e \
    background.border_color=0xff585b70 \
    icon.color=0xffcba6f7 \
    label.color=0xffcdd6f4
else
  sketchybar --set "$NAME" \
    label="$BASE_NAME" \
    background.color=0xf0181825 \
    background.border_color=0xff313244 \
    icon.color=0xff6c7086 \
    label.color=0xff6c7086
fi
