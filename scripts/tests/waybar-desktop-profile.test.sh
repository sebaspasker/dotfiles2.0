#!/bin/bash
# Behavior test for waybar/scripts/desktop-profile-status.sh: JSON with the active desktop profile.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/../.." && pwd)/waybar/.config/waybar/scripts/desktop-profile-status.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FALLO: $*" >&2; exit 1; }
status() { DESKTOP_PROFILE_FILE="$tmp/desktop-profile" bash "$SCRIPT"; }

for pair in gaming:JUEGO portable:PORTÁTIL desktop:ESCRITORIO; do
  profile="${pair%%:*}" label="${pair#*:}"
  echo "$profile" > "$tmp/desktop-profile"
  out="$(status)"
  jq -e . >/dev/null <<< "$out" || fail "salida no es JSON: $out"
  [[ "$(jq -r .class <<< "$out")" == "$profile" ]] || fail "clase incorrecta para $profile: $out"
  jq -r .tooltip <<< "$out" | grep -qi "$label" || fail "el tooltip no dice $label: $out"
  text="$(jq -r .text <<< "$out")"
  [[ -n "$text" && "$text" != *[A-Za-z]* ]] || fail "el módulo debe ser solo el icono: $text"
done

# Sin perfil aplicado todavía (recién iniciada la sesión), Hyprland arranca con el diseño de escritorio.
rm -f "$tmp/desktop-profile"
out="$(status)"
[[ "$(jq -r .class <<< "$out")" == desktop ]] || fail "sin perfil debe mostrar escritorio: $out"

echo "OK waybar-desktop-profile"
