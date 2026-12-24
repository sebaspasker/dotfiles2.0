#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/../hypr-healthcheck"

if [ ! -x "$SCRIPT_PATH" ]; then
  printf 'Fallo esperado: falta el ejecutable %s\n' "$SCRIPT_PATH" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
mkdir -p "$TMP_DIR/bin" "$TMP_DIR/home/.config/hypr" "$TMP_DIR/home/.config/scripts" "$TMP_DIR/home/.config/systemd/user" "$TMP_DIR/sources"

printf 'return true\n' > "$TMP_DIR/home/.config/hypr/hyprland.lua"
for name in fix-amd-outputs.sh layout-cycle.sh float-center.sh ws-local.sh; do
  printf '#!/bin/bash\nexit 0\n' > "$TMP_DIR/sources/$name"
  chmod +x "$TMP_DIR/sources/$name"
  ln -s "$TMP_DIR/sources/$name" "$TMP_DIR/home/.config/hypr/$name"
done
for name in captura_de_pantalla_parcial.bash grabacion_de_pantalla_parcial.bash; do
  printf '#!/bin/bash\nexit 0\n' > "$TMP_DIR/home/.config/scripts/$name"
  chmod +x "$TMP_DIR/home/.config/scripts/$name"
done
for name in clipboard-menu desktop-profile; do
  printf '#!/bin/bash\nexit 0\n' > "$TMP_DIR/sources/$name"
  chmod +x "$TMP_DIR/sources/$name"
  ln -s "$TMP_DIR/sources/$name" "$TMP_DIR/home/.config/scripts/$name"
done
for name in kbd-light osd; do
  printf '#!/usr/bin/env python3\nimport sys\nif "--self-test" in sys.argv: print("self-test OK")\n' > "$TMP_DIR/sources/$name"
  chmod +x "$TMP_DIR/sources/$name"
  ln -s "$TMP_DIR/sources/$name" "$TMP_DIR/home/.config/scripts/$name"
done

cat > "$TMP_DIR/bin/Hyprland" <<'EOF'
#!/bin/bash
exit "${FAKE_VERIFY_EXIT:-0}"
EOF
cat > "$TMP_DIR/bin/hyprctl" <<'EOF'
#!/bin/bash
case "${1:-}" in
  configerrors) printf '%s' "${FAKE_CONFIG_ERRORS:-}" ;;
  binds) printf '%s\n' "${FAKE_BINDS:-[]}" ;;
  *) exit 0 ;;
esac
EOF
cat > "$TMP_DIR/bin/systemctl" <<'EOF'
#!/bin/bash
if [ -n "${FAKE_WALLSCREEN_STOPPED:-}" ] && [[ " $* " == *" is-active "* && " $* " == *" wallscreen.service "* ]]; then
  exit 3
fi
exit "${FAKE_SYSTEMD_EXIT:-0}"
EOF
for name in waybar hypridle wallscreen hyprlock cliphist wl-paste jq; do
  if [ "$name" = jq ]; then
    ln -s "$(command -v jq)" "$TMP_DIR/bin/jq"
  else
    printf '#!/bin/bash\nexit 0\n' > "$TMP_DIR/bin/$name"
    chmod +x "$TMP_DIR/bin/$name"
  fi
done
chmod +x "$TMP_DIR/bin/Hyprland" "$TMP_DIR/bin/hyprctl" "$TMP_DIR/bin/systemctl"
printf '#!/bin/bash\necho "error while loading shared libraries: libhyprgraphics.so.4" >&2\nexit 127\n' > "$TMP_DIR/bin/hyprlock-broken"
chmod +x "$TMP_DIR/bin/hyprlock-broken"

run_check() {
  env \
    PATH="$TMP_DIR/bin:/usr/bin" \
    HOME="$TMP_DIR/home" \
    HYPR_CONFIG="$TMP_DIR/home/.config/hypr/hyprland.lua" \
    HYPR_DIR="$TMP_DIR/home/.config/hypr" \
    SCRIPTS_DIR="$TMP_DIR/home/.config/scripts" \
    XDG_RUNTIME_DIR="$TMP_DIR" \
    WALLSCREEN_BIN="$TMP_DIR/bin/wallscreen" \
    HYPRLOCK_BIN="${HYPRLOCK_BIN:-$TMP_DIR/bin/hyprlock}" \
    "$@" "$SCRIPT_PATH"
}

success_output="$(run_check)"
grep -q 'Todo correcto' <<< "$success_output"

if run_check FAKE_CONFIG_ERRORS='error de prueba' > "$TMP_DIR/config-error.out" 2>&1; then
  printf 'Fallo: el healthcheck aceptó configerrors\n' >&2
  exit 1
fi
grep -q 'configerrors' "$TMP_DIR/config-error.out"

if run_check FAKE_BINDS='[{"modmask":8,"key":"X","mouse":false},{"modmask":8,"key":"X","mouse":false}]' > "$TMP_DIR/duplicates.out" 2>&1; then
  printf 'Fallo: el healthcheck aceptó binds duplicados\n' >&2
  exit 1
fi
grep -q 'duplicados' "$TMP_DIR/duplicates.out"

if HYPRLOCK_BIN="$TMP_DIR/bin/hyprlock-broken" run_check > "$TMP_DIR/hyprlock.out" 2>&1; then
  printf 'Fallo: el healthcheck aceptó un hyprlock que no arranca\n' >&2
  exit 1
fi
grep -q 'libhyprgraphics' "$TMP_DIR/hyprlock.out"

# Con el perfil Juego el fondo está parado a propósito: no es un fallo.
printf 'gaming\n' > "$TMP_DIR/desktop-profile"
gaming_output="$(run_check FAKE_WALLSCREEN_STOPPED=1)"
grep -q 'Todo correcto' <<< "$gaming_output"
grep -q 'pausa' <<< "$gaming_output"
printf 'desktop\n' > "$TMP_DIR/desktop-profile"
if run_check FAKE_WALLSCREEN_STOPPED=1 > "$TMP_DIR/stopped.out" 2>&1; then
  printf 'Fallo: wallscreen parado fuera del perfil Juego no se detectó\n' >&2
  exit 1
fi
grep -q 'wallscreen.service activo' "$TMP_DIR/stopped.out"

printf 'ok\n'
