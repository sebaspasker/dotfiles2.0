#!/bin/bash

set -euo pipefail

DOWNLOADS_DIR="${XDG_DOWNLOAD_DIR:-$HOME/Descargas}"

usage() {
  cat <<'EOF'
Uso:
  organize-downloads-types.bash
  organize-downloads-types.bash <directorio-base>
  organize-downloads-types.bash <subcarpeta1> [subcarpeta2 ...]

Descripcion:
  Ordena archivos por tipo dentro de ~/Descargas. Si se ejecuta sin
  argumentos, organiza primero la raiz de ~/Descargas y despues el contenido
  de sus subcarpetas inmediatas. Tambien admite un directorio base concreto
  o una lista de subcarpetas para ordenar.

Notas:
  - Las carpetas se mueven a folders/.
  - Los tipos no reconocidos terminan en others/.
  - No sobrescribe: si un nombre ya existe, crea un sufijo numerado.
EOF
}

log() {
  printf '%s\n' "$1"
}

ensure_unique_path() {
  local target_path="$1"
  local dir base name ext candidate counter

  if [ ! -e "$target_path" ]; then
    printf '%s\n' "$target_path"
    return 0
  fi

  dir="$(dirname "$target_path")"
  base="$(basename "$target_path")"
  name="$base"
  ext=""

  if [[ "$base" == *.* && "$base" != .* ]]; then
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

category_for_file() {
  local item_name="$1"
  local lower_name extension

  lower_name="$(printf '%s' "$item_name" | tr '[:upper:]' '[:lower:]')"

  if [[ "$lower_name" != *.* || "$lower_name" == .* ]]; then
    printf 'others\n'
    return 0
  fi

  extension="${lower_name##*.}"

  case "$extension" in
    zip|rar|7z|tar|gz|tgz|bz2|xz|zst|lz|lz4)
      printf 'compressed\n'
      ;;
    txt|md|rst|log|nfo)
      printf 'txt\n'
      ;;
    pdf)
      printf 'pdf\n'
      ;;
    jpg|jpeg|png|gif|webp|bmp|svg|tif|tiff|avif|heic)
      printf 'images\n'
      ;;
    mp3|flac|wav|ogg|m4a|aac|opus)
      printf 'audio\n'
      ;;
    mp4|mkv|avi|mov|webm|m4v|wmv|flv)
      printf 'video\n'
      ;;
    doc|docx|odt|rtf|xls|xlsx|ods|ppt|pptx|epub|csv)
      printf 'documents\n'
      ;;
    sh|bash|zsh|fish|py|js|ts|tsx|jsx|java|c|h|cpp|hpp|rs|go|php|html|css|scss|json|yaml|yml|toml|xml|sql)
      printf 'code\n'
      ;;
    *)
      printf 'others\n'
      ;;
  esac
}

move_entry() {
  local source_path="$1"
  local destination_dir="$2"
  local destination_path

  mkdir -p "$destination_dir"
  destination_path="$(ensure_unique_path "${destination_dir}/$(basename "$source_path")")"
  mv -- "$source_path" "$destination_path"
}

is_category_dir() {
  case "$1" in
    folders|compressed|txt|pdf|images|audio|video|code|documents|others)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

organize_dir() {
  local subdir="$1"
  local move_directories="${2:-1}"
  local entry_path entry_name category moved_any

  [ -d "$subdir" ] || return 0

  moved_any=0
  while IFS= read -r -d '' entry_path; do
    entry_name="$(basename "$entry_path")"

    if is_category_dir "$entry_name"; then
      continue
    fi

    if [ -d "$entry_path" ]; then
      if [ "$move_directories" -ne 1 ]; then
        continue
      fi
      category="folders"
    else
      category="$(category_for_file "$entry_name")"
    fi

    move_entry "$entry_path" "${subdir}/${category}"
    moved_any=1
  done < <(find "$subdir" -mindepth 1 -maxdepth 1 -print0)

  if [ "$moved_any" -eq 1 ]; then
    log "Organizado: $subdir"
  fi
}

collect_subdirs() {
  find "$1" -mindepth 1 -maxdepth 1 -type d -print0
}

main() {
  local -a targets=()
  local -a child_targets=()
  local candidate

  if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
    usage
    exit 0
  fi

  if [ "$#" -eq 0 ]; then
    if [ ! -d "$DOWNLOADS_DIR" ]; then
      printf 'Error: no existe el directorio "%s".\n' "$DOWNLOADS_DIR" >&2
      exit 1
    fi
    targets+=("$DOWNLOADS_DIR")
    while IFS= read -r -d '' candidate; do
      child_targets+=("$candidate")
    done < <(collect_subdirs "$DOWNLOADS_DIR")
  elif [ "$#" -eq 1 ] && [ -d "$1" ]; then
    targets+=("$1")
    while IFS= read -r -d '' candidate; do
      child_targets+=("$candidate")
    done < <(collect_subdirs "$1")
  else
    for candidate in "$@"; do
      if [ ! -d "$candidate" ]; then
        printf 'Error: "%s" no es una subcarpeta valida.\n' "$candidate" >&2
        exit 1
      fi
      targets+=("$candidate")
    done
  fi

  if [ "${#targets[@]}" -eq 0 ]; then
    log "No se encontraron carpetas para organizar."
    exit 0
  fi

  for candidate in "${targets[@]}"; do
    organize_dir "$candidate" 0
  done

  for candidate in "${child_targets[@]}"; do
    organize_dir "$candidate" 1
  done
}

main "$@"
