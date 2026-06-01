#!/usr/bin/env bash

set -euo pipefail

requested_action="${1:-next}"
state_file="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/waybar-hypr-layout"

get_layout() {
    local layout

    layout="$(
        hyprctl -j getoption general:layout 2>/dev/null \
            | sed -n 's/.*"str"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
    )"

    if [[ -z "$layout" && -f "$state_file" ]]; then
        layout="$(cat "$state_file" 2>/dev/null || true)"
    fi

    printf '%s\n' "${layout:-master}"
}

dispatch() {
    hyprctl dispatch "$@" >/dev/null
}

current_layout="$(get_layout)"

case "$requested_action" in
    next)
        if [[ "$current_layout" == "monocle" ]]; then
            dispatch layoutmsg cyclenext
        else
            dispatch movefocus d
        fi
        ;;
    prev)
        if [[ "$current_layout" == "monocle" ]]; then
            dispatch layoutmsg cycleprev
        else
            dispatch movefocus u
        fi
        ;;
    *)
        printf 'Uso: %s {next|prev}\n' "${0##*/}" >&2
        exit 1
        ;;
esac
