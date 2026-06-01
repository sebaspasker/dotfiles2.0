#!/usr/bin/env bash
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/hypr-ipc.sh"

requested_action="${1:-next}"
state_file="$(hypr_layout_state_file)"
default_layouts=(master dwindle scrolling monocle)

get_layout() {
  local raw layout

  raw="$(hypr_request 'j/getoption general:layout' 2>/dev/null || true)"
  layout="$(printf '%s\n' "$raw" | sed -n 's/.*"str"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"

  if [ -z "$layout" ] && [ -f "$state_file" ]; then
    layout="$(cat "$state_file" 2>/dev/null || true)"
  fi

  printf '%s\n' "${layout:-master}"
}

set_layout() {
  local layout response

  response="$(hypr_request "keyword general:layout $layout" 2>/dev/null || true)"
  case "$response" in
    ok*|"")
      printf '%s\n' "$layout" > "$state_file"
      pkill -RTMIN+8 waybar 2>/dev/null || true
      ;;
    *)
      printf '%s\n' "$response" >&2
      return 1
      ;;
  esac
}

find_index() {
  local needle="$1"
  local i

  for i in "${!default_layouts[@]}"; do
    if [ "${default_layouts[$i]}" = "$needle" ]; then
      printf '%s\n' "$i"
      return 0
    fi
  done

  printf '0\n'
}

current_layout="$(get_layout)"

case "$requested_action" in
  next|prev)
    current_index="$(find_index "$current_layout")"
    step=1
    if [ "$requested_action" = "prev" ]; then
      step=-1
    fi

    next_index=$(((current_index + step + ${#default_layouts[@]}) % ${#default_layouts[@]}))
    set_layout "${default_layouts[$next_index]}"
    ;;
  set)
    target_layout="${2:-master}"
    set_layout "$target_layout"
    ;;
  *)
    printf 'Uso: %s {next|prev|set <layout>}\n' "${0##*/}" >&2
    exit 1
    ;;
esac
