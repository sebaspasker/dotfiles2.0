#!/bin/bash
# Behavior test for scripts/asus-profile: cycles the asusctl profile and notifies "anterior → nuevo".
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/asus-profile"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# asusctl falso: `profile get` / `profile next` sobre un fichero de estado (Quiet → Balanced → Performance → Quiet).
cat > "$tmp/bin/asusctl" <<'EOF'
#!/bin/bash
state="$FAKE_STATE"
case "$*" in
  "profile get") printf 'Active profile: %s\n\nAC profile Performance\nBattery profile Quiet\n' "$(cat "$state")" ;;
  "profile next")
    [ -z "${FAKE_NEXT_FAILS:-}" ] || { echo "asusd no responde" >&2; exit 1; }
    case "$(cat "$state")" in Quiet) echo Balanced ;; Balanced) echo Performance ;; *) echo Quiet ;; esac > "$state.new"
    mv "$state.new" "$state" ;;
  "profile set "*) echo "$3" > "$state" ;;
  *) exit 2 ;;
esac
EOF
printf '#!/bin/bash\nprintf "notify %%s\\n" "$*" >> "%s/log"\n' "$tmp" > "$tmp/bin/notify-send"
printf '#!/bin/bash\nprintf "pkill %%s\\n" "$*" >> "%s/log"\n' "$tmp" > "$tmp/bin/pkill"
chmod +x "$tmp/bin/asusctl" "$tmp/bin/notify-send" "$tmp/bin/pkill"
run() { FAKE_STATE="$tmp/state" ASUSCTL_BIN="$tmp/bin/asusctl" NOTIFY_BIN="$tmp/bin/notify-send" PKILL_BIN="$tmp/bin/pkill" bash "$SCRIPT" "$@"; }
fail() { echo "FALLO: $*" >&2; exit 1; }

echo Performance > "$tmp/state"
run > "$tmp/out"
[[ "$(cat "$tmp/state")" == Quiet ]] || fail "no pasa al siguiente perfil"
grep -q "Performance → Quiet" "$tmp/log" || fail "la notificación no muestra anterior → nuevo"
grep -q "Performance → Quiet" "$tmp/out" || fail "no informa por la salida"
grep -qx "pkill -RTMIN+11 -x waybar" "$tmp/log" || fail "no refresca el módulo de Waybar"

: > "$tmp/log"
run > /dev/null
grep -q "Quiet → Balanced" "$tmp/log" || fail "segundo cambio mal notificado"

: > "$tmp/log"
if FAKE_NEXT_FAILS=1 run > /dev/null 2>&1; then fail "un fallo de asusctl debe terminar con error"; fi
[[ "$(cat "$tmp/state")" == Balanced ]] || fail "un fallo no debe cambiar el perfil"
grep -q "No se pudo cambiar" "$tmp/log" || fail "un fallo debe notificarse"

# Perfil concreto (Windows+Shift+1/2/3): quiet | balanced | performance.
: > "$tmp/log"
run performance > /dev/null
[[ "$(cat "$tmp/state")" == Performance ]] || fail "no fija Performance"
grep -q "Balanced → Performance" "$tmp/log" || fail "fijar un perfil debe notificar anterior → nuevo"
run quiet > /dev/null
[[ "$(cat "$tmp/state")" == Quiet ]] || fail "no fija Quiet"
if run turbo > /dev/null 2>&1; then fail "acepta un perfil desconocido"; fi
[[ "$(cat "$tmp/state")" == Quiet ]] || fail "un perfil desconocido no debe cambiar nada"

echo "OK asus-profile"
