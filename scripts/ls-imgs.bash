#!/bin/bash

RESET="\033[0m"
BOLD="\033[1m"
DIM="\033[2m"
CYAN="\033[36m"
YELLOW="\033[33m"
GREEN="\033[32m"
GRAY="\033[90m"
WHITE="\033[97m"

EXTENSIONS="jpg|jpeg|png|gif|webp|bmp|tiff|svg"

# Sin argumentos → directorio actual
# Un argumento directorio → listar ese directorio
# Cualquier otra cosa → tratar como lista de archivos (glob)
if [ $# -eq 0 ]; then
  IMAGES=$(find "." -maxdepth 1 -type f | grep -iE "\.($EXTENSIONS)$" | sort)
  LOCATION="."
elif [ $# -eq 1 ] && [ -d "$1" ]; then
  IMAGES=$(find "$1" -maxdepth 1 -type f | grep -iE "\.($EXTENSIONS)$" | sort)
  LOCATION="$1"
else
  IMAGES=$(printf '%s\n' "$@" | grep -iE "\.($EXTENSIONS)$" | sort)
  LOCATION="."
fi

if [ -z "$IMAGES" ]; then
  echo -e "${GRAY}no images${RESET}"
  exit 0
fi

ABS_PATH=$(realpath "$LOCATION")
HOME_PATH="${ABS_PATH/#$HOME/~}"
SHORT_PATH=$(echo "$HOME_PATH" | awk -F'/' '{
  n=NF
  if (n > 2) print "…/" $(n-1) "/" $n
  else print $0
}')
TIME=$(date +"%H:%M:%S")
COUNT=$(echo "$IMAGES" | wc -l)

echo ""
echo -e "  ${GRAY}${SHORT_PATH}  ${COUNT} image(s)${RESET}"
echo ""

while IFS= read -r IMG; do
  NAME=$(basename "$IMG")
  EXT="${NAME##*.}"
  BASE="${NAME%.*}"
  SIZE=$(du -sh "$IMG" 2>/dev/null | cut -f1)
  DIMS=$(identify -format "%wx%h" "$IMG" 2>/dev/null || echo "")

  chafa --size=32x16 "$IMG" | sed 's/^/  /'

  if [ -n "$DIMS" ]; then
    echo -e "  ${BOLD}${WHITE}${BASE}${RESET}${GRAY}.${EXT,,}${RESET}  ${DIM}${SIZE}  ${DIMS}${RESET}"
  else
    echo -e "  ${BOLD}${WHITE}${BASE}${RESET}${GRAY}.${EXT,,}${RESET}  ${DIM}${SIZE}${RESET}"
  fi
  echo ""

done <<<"$IMAGES"
