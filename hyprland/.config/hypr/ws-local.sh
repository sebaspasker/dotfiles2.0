#!/usr/bin/env bash
set -euo pipefail

action="${1:-goto}" # goto | move | movefollow
slot="${2:-1}"      # 1..10

focused_monitor="$(hyprctl monitors -j | jq -r '
  .[] | select(.focused == true) |
  if .description == "BNQ BenQ GL2580 73K03865SL0" then "BNQ-GL2580" else .name end
')"

case "$focused_monitor" in
"eDP-2")       base=0  ;;
"HDMI-A-1")    base=10 ;;
"BNQ-GL2580")  base=20 ;;
*) exit 1 ;;
esac

target=$((base + slot))

case "$action" in
goto)
  hyprctl dispatch "hl.dsp.focus({ workspace = $target })"
  ;;
move)
  hyprctl dispatch "hl.dsp.window.move({ workspace = $target })"
  ;;
movefollow)
  hyprctl dispatch "hl.dsp.window.move({ workspace = $target })"
  hyprctl dispatch "hl.dsp.focus({ workspace = $target })"
  ;;
*)
  exit 1
  ;;
esac
