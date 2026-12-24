#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/../desktop-profile"

if [ ! -x "$SCRIPT_PATH" ]; then
  printf 'Fallo esperado: falta %s\n' "$SCRIPT_PATH" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
mkdir -p "$TMP_DIR/bin"

cat > "$TMP_DIR/bin/powerprofilesctl" <<'EOF'
#!/bin/bash
printf 'powerprofilesctl %s\n' "$*" >> "$CALL_LOG"
EOF
cat > "$TMP_DIR/bin/hyprctl" <<'EOF'
#!/bin/bash
printf 'hyprctl %s\n' "$*" >> "$CALL_LOG"
if [ "${1:-}" = clients ]; then
  printf '%s\n' "${FAKE_CLIENTS:-[]}"
fi
# Qué perfil vería una recarga de Hyprland que llegase justo ahora (hyprland.lua lee este estado).
if [ "${1:-}" = eval ]; then
  printf 'estado-al-aplicar %s\n' "$(cat "$XDG_RUNTIME_DIR/desktop-profile" 2>/dev/null)" >> "$CALL_LOG"
fi
EOF
cat > "$TMP_DIR/bin/systemctl" <<'EOF'
#!/bin/bash
printf 'systemctl %s\n' "$*" >> "$CALL_LOG"
EOF
cat > "$TMP_DIR/bin/notify-send" <<'EOF'
#!/bin/bash
printf 'notify-send %s\n' "$*" >> "$CALL_LOG"
EOF
cat > "$TMP_DIR/bin/wallscreen-theme" <<'EOF'
#!/bin/bash
printf 'wallscreen-theme %s\n' "$*" >> "$CALL_LOG"
EOF
cat > "$TMP_DIR/bin/pkill" <<'EOF'
#!/bin/bash
printf 'pkill %s\n' "$*" >> "$CALL_LOG"
EOF
chmod +x "$TMP_DIR/bin/powerprofilesctl" "$TMP_DIR/bin/hyprctl" "$TMP_DIR/bin/notify-send" "$TMP_DIR/bin/systemctl" "$TMP_DIR/bin/wallscreen-theme" "$TMP_DIR/bin/pkill"

run_profile() {
  : > "$TMP_DIR/calls"
  PATH="$TMP_DIR/bin:/usr/bin" CALL_LOG="$TMP_DIR/calls" XDG_RUNTIME_DIR="$TMP_DIR" \
    WALLSCREEN_THEME_BIN="$TMP_DIR/bin/wallscreen-theme" "$SCRIPT_PATH" "$1"
}

export FAKE_CLIENTS='[
  {"address":"0x11","workspace":{"id":11}},
  {"address":"0x21","workspace":{"id":21}},
  {"address":"0x20","workspace":{"id":20}},
  {"address":"0x30","workspace":{"id":30}},
  {"address":"0xff","workspace":{"id":-99}}
]'
run_profile portable
# El perfil de plataforma (= perfil de asusctl / potencia de la NVIDIA) solo lo cambia el usuario.
# (`! grep` no dispara set -e, de ahí el `if` explícito.)
refute() { if grep -q "$1" "$TMP_DIR/calls"; then printf 'Fallo: llamada inesperada %s\n' "$1" >&2; exit 1; fi; }
refute '^powerprofilesctl'
# Los diseños viven en hypr/monitors.lua (los usa también hyprland.lua al recargar): el script solo lo invoca.
grep -Fq "hyprctl eval require('monitors').apply('portable')" "$TMP_DIR/calls"
# El estado se escribe antes de aplicar: una recarga automática (p. ej. wallust reescribiendo colors.lua)
# vuelve a aplicar este mismo perfil en vez del diseño de escritorio.
grep -Fxq 'estado-al-aplicar portable' "$TMP_DIR/calls"
grep -Fq 'hyprctl dispatch hl.dsp.window.move({ window = [[address:0x11]], workspace = 1 })' "$TMP_DIR/calls"
grep -Fq 'hyprctl dispatch hl.dsp.window.move({ window = [[address:0x21]], workspace = 1 })' "$TMP_DIR/calls"
grep -Fq 'hyprctl dispatch hl.dsp.window.move({ window = [[address:0x20]], workspace = 10 })' "$TMP_DIR/calls"
grep -Fq 'hyprctl dispatch hl.dsp.window.move({ window = [[address:0x30]], workspace = 10 })' "$TMP_DIR/calls"
grep -Fq 'systemctl --user restart wallscreen.service' "$TMP_DIR/calls"

run_profile desktop
refute '^powerprofilesctl'
grep -Fq "hyprctl eval require('monitors').apply('desktop')" "$TMP_DIR/calls"
grep -Fxq 'estado-al-aplicar desktop' "$TMP_DIR/calls"
grep -Fq 'systemctl --user restart wallscreen.service' "$TMP_DIR/calls"
# Sin venir de Juego no hay nada que restaurar.
refute '^wallscreen-theme'

run_profile gaming
refute '^powerprofilesctl'
grep -Fq "hyprctl eval require('monitors').apply('gaming')" "$TMP_DIR/calls"
grep -Fxq 'estado-al-aplicar gaming' "$TMP_DIR/calls"
# Jugando, el fondo se para para no gastar GPU integrada; no se reinicia.
grep -Fq 'systemctl --user stop wallscreen.service' "$TMP_DIR/calls"
refute 'systemctl --user restart wallscreen.service'
# fix-amd-outputs.sh lee este estado para no deshacer el perfil tras suspender.
[ "$(cat "$TMP_DIR/desktop-profile")" = gaming ]
# Juego: fondos estáticos de los robots y colores sacados de ellos.
grep -Fq 'wallscreen-theme gaming' "$TMP_DIR/calls"
# El módulo de Waybar con el perfil se refresca al momento.
grep -Fq 'pkill -RTMIN+12 -x waybar' "$TMP_DIR/calls"

# Saliendo de Juego: vuelve el mar animado y su tema guardado.
run_profile desktop
grep -Fq 'systemctl --user restart wallscreen.service' "$TMP_DIR/calls"
grep -Fq 'wallscreen-theme restore' "$TMP_DIR/calls"

# `next` (Windows+Shift+Ctrl+Espacio): Portátil → Escritorio → Juego → Portátil.
run_profile next
[ "$(cat "$TMP_DIR/desktop-profile")" = gaming ] || { printf 'Fallo: next desde escritorio debe ir a juego\n' >&2; exit 1; }
grep -Fq 'wallscreen-theme gaming' "$TMP_DIR/calls"
run_profile next >/dev/null
[ "$(cat "$TMP_DIR/desktop-profile")" = portable ] || { printf 'Fallo: next desde juego debe ir a portátil\n' >&2; exit 1; }
run_profile next >/dev/null
[ "$(cat "$TMP_DIR/desktop-profile")" = desktop ] || { printf 'Fallo: next desde portátil debe ir a escritorio\n' >&2; exit 1; }

if run_profile desconocido >/dev/null 2>&1; then
  printf 'Fallo: aceptó un perfil desconocido\n' >&2
  exit 1
fi

printf 'ok\n'
