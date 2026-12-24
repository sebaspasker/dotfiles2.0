#!/bin/bash

set -euo pipefail

DOWNLOADS_DIR="${XDG_DOWNLOAD_DIR:-$HOME/Descargas}"

usage() {
  cat <<'EOF'
Uso:
  organize-downloads-types.bash [directorio]

Descripcion:
  Ordena los archivos sueltos de ~/Descargas (o del directorio indicado)
  dentro de la propia carpeta. Se ejecuta en cada inicio de sesion de
  Hyprland mediante organize-downloads.service.

  compressed/  tar/ (tar, tar.gz, tgz, tar.xz...), zip/, other/ (7z, rar...)
  imgs/        png/ jpg/ jpeg/ webp/ ...
  videos/      mp4/ mkv/ webm/ ...
  audio/       mp3/ flac/ ...
  code/        txt/ md/ py/ sh/ json/ ...
  <extension>/ el resto, directamente en Descargas: pdf/ exe/ csv/ ...
  sin-extension/
  dirs/        carpetas sueltas, movidas enteras (su contenido no se toca)

Notas:
  - Las carpetas que crea el organizador llevan un archivo oculto .organizado
    y nunca se mueven a dirs/. Borrarlo convierte esa carpeta en "del usuario".
  - Ignora ocultos y descargas a medias (.part, .crdownload, .tmp, .download).
  - No sobrescribe: si un nombre ya existe, crea un sufijo numerado.
EOF
}

MARKER=".organizado"

# $2 = "whole": el sufijo va al final del nombre completo (carpetas con puntos).
ensure_unique_path() {
  local target_path="$1" mode="${2:-}"
  local dir base name ext candidate counter

  if [ ! -e "$target_path" ]; then
    printf '%s\n' "$target_path"
    return 0
  fi

  dir="$(dirname "$target_path")"
  base="$(basename "$target_path")"
  name="$base"
  ext=""
  if [ "$mode" != whole ] && [[ "$base" == *.* ]]; then
    name="${base%.*}"
    ext=".${base##*.}"
  fi

  counter=1
  while :; do
    candidate="${dir}/${name}-${counter}${ext}"
    if [ ! -e "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
    counter=$((counter + 1))
  done
}

# Imprime la ruta relativa de destino o nada si el archivo debe quedarse donde
# esta.
destination_for() {
  local lower ext

  lower="${1,,}"
  case "$lower" in
    .*|*.part|*.crdownload|*.tmp|*.download) return 0 ;;
  esac

  if [[ "$lower" != *.* ]]; then
    printf 'sin-extension\n'
    return 0
  fi

  case "$lower" in
    *.tar|*.tar.*|*.tgz|*.tbz|*.tbz2|*.txz|*.tzst)
      printf 'compressed/tar\n'
      return 0
      ;;
  esac

  ext="${lower##*.}"
  case "$ext" in
    zip) printf 'compressed/zip\n' ;;
    7z|rar|gz|bz2|xz|zst|lz|lz4|lzma|z|cab|iso)
      printf 'compressed/other\n' ;;
    png|jpg|jpeg|gif|webp|bmp|svg|tif|tiff|avif|heic|ico)
      printf 'imgs/%s\n' "$ext" ;;
    mp4|mkv|avi|mov|webm|m4v|wmv|flv)
      printf 'videos/%s\n' "$ext" ;;
    mp3|flac|wav|ogg|m4a|aac|opus)
      printf 'audio/%s\n' "$ext" ;;
    txt|md|rst|log|py|sh|bash|zsh|fish|js|ts|tsx|jsx|java|c|h|cpp|hpp|rs|go|php|lua|html|css|scss|json|yaml|yml|toml|xml|sql|ini|conf)
      printf 'code/%s\n' "$ext" ;;
    *)
      printf '%s\n' "$ext" ;;
  esac
}

# Crea el destino y marca su carpeta raíz como propia del organizador.
prepare_destination() {
  local base="$1" rel="$2"
  mkdir -p "${base}/${rel}"
  : > "${base}/${rel%%/*}/${MARKER}"
}

main() {
  local base="${1:-$DOWNLOADS_DIR}"
  local path name rel dest moved=0 moved_dirs=0

  case "$base" in
    -h|--help) usage; exit 0 ;;
  esac

  if [ ! -d "$base" ]; then
    printf 'Error: no existe el directorio "%s".\n' "$base" >&2
    exit 1
  fi

  while IFS= read -r -d '' path; do
    rel="$(destination_for "$(basename "$path")")"
    [ -n "$rel" ] || continue
    prepare_destination "$base" "$rel"
    dest="$(ensure_unique_path "${base}/${rel}/$(basename "$path")")"
    mv -- "$path" "$dest"
    moved=$((moved + 1))
  done < <(find "$base" -mindepth 1 -maxdepth 1 -type f -print0)

  while IFS= read -r -d '' path; do
    name="$(basename "$path")"
    [[ "$name" == .* ]] && continue
    [ -e "${path}/${MARKER}" ] && continue
    prepare_destination "$base" dirs
    dest="$(ensure_unique_path "${base}/dirs/${name}" whole)"
    mv -- "$path" "$dest"
    moved_dirs=$((moved_dirs + 1))
  done < <(find "$base" -mindepth 1 -maxdepth 1 -type d -print0)

  printf 'Organizados %d archivo(s) y %d carpeta(s) en %s\n' "$moved" "$moved_dirs" "$base"
}

main "$@"
