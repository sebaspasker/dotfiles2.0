#!/bin/bash

EXTENSIONS="jpg|jpeg|png|gif|webp|bmp|tiff|png"

NO_ASK=false
USE_FZF=false
WALLPAPER_ARG=""

for arg in "$@"; do
  case "$arg" in
  --no-ask) NO_ASK=true ;;
  --fzf) USE_FZF=true ;;
  *) WALLPAPER_ARG="$arg" ;;
  esac
done

if [ "$USE_FZF" = true ]; then
  DIR="${WALLPAPER_ARG:-.}"

  SELECTED=$(
    find "$DIR" -maxdepth 1 -type f |
      grep -iE "\.($EXTENSIONS)$" |
      sort |
      fzf \
        --preview 'chafa --size=$(printf "%sx%s" "$FZF_PREVIEW_COLUMNS" "$FZF_PREVIEW_LINES") {}' \
        --preview-window=right:35% \
        --prompt='wallpaper > ' \
        --border=rounded \
        --height=30%
  )

  [ -z "$SELECTED" ] && exit 0
  WALLPAPER_PATH=$(realpath "$SELECTED")

else
  if [ -z "$WALLPAPER_ARG" ]; then
    echo "Usage: $0 <path_to_wallpaper> [--no-ask] [--fzf [dir]]"
    exit 1
  fi

  WALLPAPER_PATH=$(realpath "$WALLPAPER_ARG")

  if [ ! -f "$WALLPAPER_PATH" ]; then
    echo "Error: File not found at $WALLPAPER_PATH"
    exit 1
  fi

  if [ "$NO_ASK" = false ]; then
    chafa --size=80x40 "$WALLPAPER_PATH"
    read -p "¿Aplicar este wallpaper? [s/N] " confirm
    [[ "$confirm" == "s" ]] || exit 0
  fi
fi

HYPRLAND_CONFIG="$HOME/.config/hypr/hyprpaper.conf"
sed -i "s|^\([[:space:]]*\)path = .*|\1path = $WALLPAPER_PATH|g" "$HYPRLAND_CONFIG"

hyprctl hyprpaper preload "$WALLPAPER_PATH"

hyprctl monitors -j | jq -r '.[].name' | while read -r MONITOR; do
  hyprctl hyprpaper wallpaper "$MONITOR,$WALLPAPER_PATH"
done

hyprctl hyprpaper unload all

wallust run "$WALLPAPER_PATH"
echo "Wallpaper aplicado: $WALLPAPER_PATH"
