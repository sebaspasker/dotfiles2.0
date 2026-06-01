#!/usr/bin/env bash
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/hypr-ipc.sh"

get_layout() {
  local raw layout
  local state_file

  state_file="$(hypr_layout_state_file)"

  raw="$(hypr_request 'j/getoption general:layout' 2>/dev/null || true)"
  layout="$(printf '%s\n' "$raw" | sed -n 's/.*"str"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"

  if [ -z "$layout" ]; then
    raw="$(hyprctl -j getoption general:layout 2>/dev/null || true)"
    layout="$(printf '%s\n' "$raw" | sed -n 's/.*"str"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)"
  fi

  if [ -z "$layout" ]; then
    raw="$(hyprctl getoption general:layout 2>/dev/null || true)"
    layout="$(printf '%s\n' "$raw" | sed -n 's/.*str:[[:space:]]*\([^[:space:]]*\).*/\1/p' | head -n1)"
  fi

  if [ -z "$layout" ] && [ -f "$state_file" ]; then
    layout="$(cat "$state_file" 2>/dev/null || true)"
  fi

  printf '%s\n' "${layout:-unknown}"
}

layout="$(get_layout)"

case "$layout" in
master)
  icon="="
  label="master"
  class="master"
  ;;
dwindle)
  icon="/"
  label="dwindle"
  class="dwindle"
  ;;
scrolling)
  icon="~"
  label="scroll"
  class="scrolling"
  ;;
monocle)
  icon="o"
  label="monocle"
  class="monocle"
  ;;
unknown)
  icon="?"
  label="unknown"
  class="unknown"
  ;;
*)
  icon="::"
  label="$layout"
  class="custom"
  ;;
esac

printf '{"text":"%s %s","alt":"%s","tooltip":"Layout actual de Hyprland: %s\\nClick: siguiente layout\\nScroll: navegar layouts","class":"%s"}\n' \
  "$icon" "$label" "$layout" "$label" "$class"
