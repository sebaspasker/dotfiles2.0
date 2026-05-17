#!/bin/bash

set -euo pipefail

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta la dependencia '$1'" >&2
    exit 1
  fi
}

require_cmd pacman
require_cmd fzf

run_as_root() {
  if [ "${EUID:-$(id -u)}" -eq 0 ]; then
    "$@"
    return
  fi

  if command -v sudo >/dev/null 2>&1; then
    sudo "$@"
    return
  fi

  if command -v doas >/dev/null 2>&1; then
    doas "$@"
    return
  fi

  echo "Error: necesitas sudo o doas para instalar paquetes." >&2
  exit 1
}


search_packages() {
  local query="${1:-}"

  pacman -Sl 2>/dev/null | awk -v query="$query" '
    BEGIN {
      query = tolower(query)
    }

    {
      repo = $1
      name = $2
      version = $3
      installed = ""

      if (match($0, /\[installed[^]]*\]/)) {
        installed = substr($0, RSTART, RLENGTH)
      }

      if (query != "" && index(tolower(name), query) == 0) {
        next
      }

      status = installed != "" ? installed : "-"
      display = sprintf("%-40s %-18s %-24s %s", name, repo, version, status)
      printf "%s\t%s\n", name, display
    }
  '
}

preview_package() {
  local package_name="$1"

  if pacman -Qi "$package_name" >/dev/null 2>&1; then
    printf '== INSTALADO ==\n'
    pacman -Qi "$package_name"
    printf '\n'
  fi

  printf '== REPOSITORIO ==\n'
  pacman -Si "$package_name" 2>/dev/null || echo "No se pudo obtener informacion del paquete."
}

install_package() {
  local package_name="$1"

  [ -z "$package_name" ] && return 1

  printf 'Instalando %s...\n' "$package_name" >&2
  run_as_root pacman -S --needed "$package_name"
}

print_help() {
  cat <<'EOF2'
Uso:
  pacman-fzf.bash [consulta_inicial]
  pacman-fzf.bash --search <consulta>
  pacman-fzf.bash --preview <paquete>
  pacman-fzf.bash --install <paquete>
  pacman-fzf.bash --help

Flags:
  --search <consulta>   Lista paquetes filtrando solo por nombre
  --preview <paquete>   Muestra informacion detallada del paquete
  --install <paquete>   Instala el paquete con pacman -S --needed
  --help, -h            Muestra esta ayuda

Controles interactivos:
  - Escribe para filtrar dinamicamente por nombre de paquete
  - Enter instala el paquete seleccionado
EOF2
}

if [ "${1:-}" = "--search" ]; then
  search_packages "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--preview" ]; then
  if [ -n "${2:-}" ]; then
    preview_package "$2"
  fi
  exit 0
fi

if [ "${1:-}" = "--install" ]; then
  if [ -n "${2:-}" ]; then
    install_package "$2"
  fi
  exit 0
fi

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  print_help
  exit 0
fi

initial_query="${*:-}"
script_path="$(realpath "$0")"

selected_line="$(
  fzf \
    --ansi \
    --disabled \
    --delimiter=$'\t' \
    --with-nth=2 \
    --nth=1 \
    --prompt='pacman > ' \
    --header='Nombre                                   Repo               Version                  Estado' \
    --bind "start:reload:$script_path --search \"${initial_query//\"/\\\"}\" || true" \
    --bind "change:reload:sleep 0.15; $script_path --search {q} || true" \
    --preview "$script_path --preview {1}" \
    --preview-window=right:65%:wrap \
    --height=85% \
    --border=rounded
)"

[ -z "$selected_line" ] && exit 0

selected_package="$(printf '%s\n' "$selected_line" | cut -f1)"
[ -z "$selected_package" ] && exit 0

install_package "$selected_package"
