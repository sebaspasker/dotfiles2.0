#!/usr/bin/env bash
set -eu

if [ "$#" -lt 2 ]; then
  printf 'Uso: %s <lock-name> [--size <width> <height>] <command> [args...]\n' "${0##*/}" >&2
  exit 1
fi

lock_name="$1"
shift

width="35%"
height="35%"

if [ "${1-}" = "--size" ]; then
  if [ "$#" -lt 4 ]; then
    printf 'Faltan argumentos para --size\n' >&2
    exit 1
  fi

  width="$2"
  height="$3"
  shift 3
fi

if [ "$#" -lt 1 ]; then
  printf 'Falta el comando a ejecutar\n' >&2
  exit 1
fi

resolve_monitor_dims() {
  local cursor_json monitors_json

  cursor_json="$(hyprctl -j cursorpos 2>/dev/null || true)"
  monitors_json="$(hyprctl -j monitors 2>/dev/null || true)"

  python - <<'PY' "$cursor_json" "$monitors_json"
import json
import sys

cursor_raw, monitors_raw = sys.argv[1], sys.argv[2]

try:
    cursor = json.loads(cursor_raw)
    monitors = json.loads(monitors_raw)
except Exception:
    raise SystemExit(1)

target = None
x = cursor.get("x")
y = cursor.get("y")

if x is not None and y is not None:
    for mon in monitors:
        mx = mon.get("x", 0)
        my = mon.get("y", 0)
        mw = mon.get("width", 0)
        mh = mon.get("height", 0)
        if mx <= x < mx + mw and my <= y < my + mh:
            target = mon
            break

if target is None:
    for mon in monitors:
        if mon.get("focused"):
            target = mon
            break

if target is None and monitors:
    target = monitors[0]

if target is None:
    raise SystemExit(1)

print(f"{target['width']} {target['height']}")
PY
}

resolve_axis_px() {
  local spec="$1"
  local total="$2"

  if [[ "$spec" == *% ]]; then
    python - <<'PY' "$spec" "$total"
import sys

spec = sys.argv[1]
total = int(sys.argv[2])
pct = float(spec[:-1])
print(max(1, round(total * pct / 100)))
PY
  else
    printf '%s\n' "$spec"
  fi
}

lock_file="/tmp/waybar-${lock_name}.lock"
stamp_file="/tmp/waybar-${lock_name}.stamp"
now="$(date +%s)"

exec 9>"$lock_file"
flock -n 9 || exit 0

if [ -f "$stamp_file" ]; then
  last_run="$(cat "$stamp_file" 2>/dev/null || printf '0')"
  if [ $((now - last_run)) -lt 1 ]; then
    exit 0
  fi
fi

printf '%s\n' "$now" > "$stamp_file"

app_id="waybar-${lock_name}-${now}"
title="$app_id"
monitor_dims="$(resolve_monitor_dims || printf '')"
monitor_width="${monitor_dims%% *}"
monitor_height="${monitor_dims##* }"

if [ -z "$monitor_width" ] || [ -z "$monitor_height" ]; then
  monitor_width=1920
  monitor_height=1080
fi

width_px="$(resolve_axis_px "$width" "$monitor_width")"
height_px="$(resolve_axis_px "$height" "$monitor_height")"

cmd=(
  foot
  -a "$app_id"
  -T "$title"
  "$@"
)

quoted_cmd="$(printf '%q ' "${cmd[@]}")"
hyprctl dispatch exec "[float; size ${width_px} ${height_px}; center] ${quoted_cmd% }" >/dev/null
