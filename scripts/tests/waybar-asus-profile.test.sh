#!/bin/bash
# Behavior test for waybar/scripts/asus-profile-status.sh: JSON with the asusctl profile for Waybar.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/../.." && pwd)/waybar/.config/waybar/scripts/asus-profile-status.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
cat > "$tmp/bin/asusctl" <<'EOF'
#!/bin/bash
[ -n "${FAKE_FAIL:-}" ] && exit 1
printf 'Active profile: %s\n\nAC profile Performance\nBattery profile Quiet\n' "$FAKE_PROFILE"
EOF
chmod +x "$tmp/bin/asusctl"
fail() { echo "FALLO: $*" >&2; exit 1; }
status() { ASUSCTL_BIN="$tmp/bin/asusctl" bash "$SCRIPT"; }

for profile in Quiet Balanced Performance; do
  out="$(FAKE_PROFILE=$profile status)"
  jq -e . >/dev/null <<< "$out" || fail "salida no es JSON: $out"
  lower="$(tr '[:upper:]' '[:lower:]' <<< "$profile")"
  [[ "$(jq -r .class <<< "$out")" == "$lower" ]] || fail "clase incorrecta para $profile: $out"
  jq -r .tooltip <<< "$out" | grep -q "$profile" || fail "el tooltip no nombra $profile"
  text="$(jq -r .text <<< "$out")"
  [[ -n "$text" ]] || fail "texto vacío para $profile"
  [[ "$text" != *[A-Za-z]* ]] || fail "el módulo debe ser solo el icono, sin texto: $text"
done

out="$(FAKE_FAIL=1 status)"
[[ "$(jq -r .class <<< "$out")" == unknown ]] || fail "sin asusctl debe dar clase unknown: $out"

echo "OK waybar-asus-profile"
