#!/usr/bin/env bash

hypr_runtime_dir() {
  printf '%s\n' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr"
}

hypr_instance_dir() {
  local runtime_dir candidate

  runtime_dir="$(hypr_runtime_dir)"

  if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -d "$runtime_dir/$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    printf '%s\n' "$runtime_dir/$HYPRLAND_INSTANCE_SIGNATURE"
    return 0
  fi

  candidate="$(
    find "$runtime_dir" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' 2>/dev/null \
      | sort -nr \
      | head -n1 \
      | cut -d' ' -f2-
  )"

  if [ -n "$candidate" ] && [ -d "$candidate" ]; then
    printf '%s\n' "$candidate"
    return 0
  fi

  return 1
}

hypr_request() {
  local request socket

  request="$1"
  socket="$(hypr_instance_dir)/.socket.sock"

  printf '%s' "$request" | socat -t 1 - UNIX-CONNECT:"$socket"
}

hypr_layout_state_file() {
  printf '%s\n' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/waybar-hypr-layout"
}
