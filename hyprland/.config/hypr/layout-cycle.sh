#!/usr/bin/env bash

set -euo pipefail

layouts=(master dwindle scrolling monocle)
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

set_layout() {
    local layout="$1"

    hyprctl eval "hl.config({ general = { layout = '$layout' } })" >/dev/null
    printf '%s\n' "$layout" > "$state_file"
    pkill -RTMIN+8 waybar 2>/dev/null || true
}

find_index() {
    local needle="$1"
    local i
    for i in "${!layouts[@]}"; do
        if [[ "${layouts[$i]}" == "$needle" ]]; then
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
        if [[ "$requested_action" == "prev" ]]; then
            step=-1
        fi

        next_index=$(((current_index + step + ${#layouts[@]}) % ${#layouts[@]}))
        set_layout "${layouts[$next_index]}"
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
