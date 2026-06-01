#!/usr/bin/env bash

set -euo pipefail

is_floating="$(
    hyprctl -j activewindow 2>/dev/null \
        | sed -n 's/.*"floating"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p'
)"

if [[ "$is_floating" == "true" ]]; then
    hyprctl dispatch settiled active >/dev/null
    exit 0
fi

hyprctl dispatch setfloating active >/dev/null
hyprctl dispatch resizeactive exact 55% 55% >/dev/null
hyprctl dispatch centerwindow 1 >/dev/null
