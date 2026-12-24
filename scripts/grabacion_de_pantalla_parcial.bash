#!/bin/bash

set -uo pipefail

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    dunstify -u critical "Grabación" "Falta dependencia: $1"
    exit 1
  fi
}

require_cmd slurp
require_cmd wf-recorder
require_cmd dunstify

PID_FILE="${XDG_RUNTIME_DIR:-/tmp}/wf-recorder.pid"
OUT_FILE_STORE="${XDG_RUNTIME_DIR:-/tmp}/wf-recorder.outfile"
DUNST_ID=9271

# --- Toggle: stop if already recording ---
if [[ -f "$PID_FILE" ]]; then
  pid=$(cat "$PID_FILE")
  output_file=$(cat "$OUT_FILE_STORE" 2>/dev/null || echo "desconocido")

  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    # Wait up to 3s for wf-recorder to finalize the file
    for _ in $(seq 10); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.3
    done
  fi

  rm -f "$PID_FILE" "$OUT_FILE_STORE"
  dunstify -r "$DUNST_ID" -u normal "Grabación guardada" "$output_file"
  exit 0
fi

# --- Start recording ---
# XDG_VIDEOS_DIR vive en user-dirs.dirs (~/Vídeos) y no se exporta a la sesión: se pregunta a xdg-user-dir.
output_dir="$(xdg-user-dir VIDEOS 2>/dev/null || echo "$HOME/Videos")/Capturas de pantalla"
mkdir -p "$output_dir"

geometry="$(slurp 2>/dev/null)" || exit 0
[[ -z "$geometry" ]] && exit 0

output_file="$output_dir/grabacion_$(date +"%Y_%m_%d_%H_%M_%S").mkv"
echo "$output_file" > "$OUT_FILE_STORE"

dunstify -r "$DUNST_ID" -u low -t 0 "Grabando..." "Área seleccionada. Ejecuta de nuevo para detener."

wf-recorder -g "$geometry" -f "$output_file" &
echo $! > "$PID_FILE"
