#!/bin/bash
# rollback-pixel.sh - vuelve al estilo NETRUNNER anterior al restyle pixelado de Waybar.
# El cambio de tema del teclado sigue funcionando; el tema de Waybar deja de seguir al fondo.
set -euo pipefail

WAYBAR_REPO_DIR="${WAYBAR_REPO_DIR:-$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)}"
backup="$WAYBAR_REPO_DIR/style.css.pre-pixel"

if [[ ! -f "$backup" ]]; then
    echo "No encuentro la copia de seguridad: $backup" >&2
    exit 1
fi

cp "$backup" "$WAYBAR_REPO_DIR/style.css"
pkill -SIGUSR2 -x waybar || true
echo "Waybar restaurado al estilo anterior."
