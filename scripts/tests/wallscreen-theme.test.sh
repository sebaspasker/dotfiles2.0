#!/bin/bash
# Behavior test for scripts/wallscreen-theme: Waybar, keyboard, wallpaper IPC and app theming
# (wallust templates, herdr theme block, omp theme, dunst reload) plus the `legacy` snapshot theme.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/wallscreen-theme"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/waybar/themes" "$tmp/bin" "$tmp/legacy" "$tmp/apps"
for t in azul_noche azul_dia marron_dia rojo_dia blanco legacy dragon_noche; do echo "/* $t */" > "$tmp/waybar/themes/$t.css"; done
for name in kbd-light pkill wallust herdr omp dunstctl notify-send systemd-run systemctl; do
  printf '#!/bin/bash\necho "%s $*" >> "%s/log"\n' "$name" "$tmp" > "$tmp/bin/$name"
done
printf '#!/bin/bash\necho "socat $* $(cat)" >> "%s/log"\n' "$tmp" > "$tmp/bin/socat"
chmod +x "$tmp"/bin/*

# herdr config: user settings + the managed theme block between markers.
cat > "$tmp/herdr.toml" <<'EOF'
onboarding = false
[ui]
pane_scrollbars = false
# >>> wallscreen-theme
[theme]
name = "old"
# <<< wallscreen-theme
EOF
# Snippet wallust renders for sea themes.
printf '# >>> wallscreen-theme\n[theme]\nname = "catppuccin"\n[theme.custom]\naccent = "#ff3b3b"\n# <<< wallscreen-theme\n' > "$tmp/herdr-snippet.toml"
# Legacy snapshot: one app file, its manifest, the herdr block and the omp theme of the snapshot day.
echo "legacy foot colours" > "$tmp/legacy/foot"
printf 'foot\t%s\n' "$tmp/apps/foot-colors.ini" > "$tmp/legacy/manifest.tsv"
printf '# >>> wallscreen-theme\n[theme]\nname = "gruvbox"\nauto_switch = false\n# <<< wallscreen-theme\n' > "$tmp/legacy/herdr-theme.toml"
echo dark-tundra > "$tmp/legacy/omp-theme-dark"
echo "sea foot colours" > "$tmp/apps/foot-colors.ini"
# Gaming: Waybar palette wallust renders from the wallpaper, wallscreen's saved sea theme, the two images.
printf '@define-color neon_cyan    #AABBCC;\n' > "$tmp/waybar/theme-wallust.css"
printf 'effect = "pixel_waves"\nwave_theme = "rojo_dia"\n' > "$tmp/wallscreen.toml"
touch "$tmp/robot.png" "$tmp/robot2.png"

run() {
  WAYBAR_DIR="$tmp/waybar" KBD_LIGHT_BIN="$tmp/bin/kbd-light" PKILL_BIN="$tmp/bin/pkill" \
  SOCAT_BIN="$tmp/bin/socat" WALLSCREEN_SOCKET="$tmp/ws.sock" \
  WALLUST_BIN="$tmp/bin/wallust" HERDR_BIN="$tmp/bin/herdr" OMP_BIN="$tmp/bin/omp" DUNSTCTL_BIN="$tmp/bin/dunstctl" \
  HERDR_CONFIG="$tmp/herdr.toml" HERDR_SNIPPET="$tmp/herdr-snippet.toml" LEGACY_DIR="$tmp/legacy" \
  NOTIFY_BIN="$tmp/bin/notify-send" SYSTEMD_RUN_BIN="$tmp/bin/systemd-run" SYSTEMCTL_BIN="$tmp/bin/systemctl" \
  WALLSCREEN_CONFIG="$tmp/wallscreen.toml" XDG_RUNTIME_DIR="$tmp" \
  GAMING_WALLPAPER_HDMI="$tmp/robot.png" GAMING_WALLPAPER_EDP="$tmp/robot2.png" \
  bash "$SCRIPT" "$@"
}
fail() { echo "FALLO: $*" >&2; exit 1; }
logged() { grep -qxF "$1" "$tmp/log"; }

# Sea theme from the TUI: Waybar + keyboard + apps; no wallpaper IPC (the TUI already sent it).
run marron_dia
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/marron_dia.css" ]] || fail "theme.css no apunta a marron_dia"
logged "pkill -SIGUSR2 -x waybar" || fail "no recarga Waybar"
logged "kbd-light color 00ff00" || fail "teclado no en verde para Marrón Día"
logged "wallust cs -q marron_dia" || fail "no regenera las apps con wallust"
logged "omp config set theme.dark wallscreen" || fail "no pone el tema de omp"
logged "dunstctl reload" || fail "no recarga las notificaciones"
logged "herdr server reload-config" || fail "no recarga herdr"
grep -q 'accent = "#ff3b3b"' "$tmp/herdr.toml" || fail "no aplica el bloque de tema de herdr"
grep -q 'name = "old"' "$tmp/herdr.toml" && fail "deja el bloque de tema viejo de herdr"
grep -qx 'pane_scrollbars = false' "$tmp/herdr.toml" || fail "pierde los ajustes propios de herdr"
if grep -q "^socat" "$tmp/log"; then fail "un tema explícito no debe hablar con el wallpaper"; fi

# Unknown theme: nothing touched.
: > "$tmp/log"
if run morado 2>/dev/null; then fail "acepta un tema desconocido"; fi
[[ ! -s "$tmp/log" ]] || fail "un tema desconocido no debe tocar nada"
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/marron_dia.css" ]] || fail "un tema desconocido cambió theme.css"

# Legacy: restores the snapshot exactly, no wallust, legacy herdr/omp themes.
: > "$tmp/log"
run legacy
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/legacy.css" ]] || fail "theme.css no apunta a legacy"
[[ "$(cat "$tmp/apps/foot-colors.ini")" == "legacy foot colours" ]] || fail "legacy no restaura los archivos de hoy"
if grep -q "^wallust" "$tmp/log"; then fail "legacy no debe pasar por wallust"; fi
logged "omp config set theme.dark dark-tundra" || fail "legacy no restaura el tema de omp"
grep -q 'name = "gruvbox"' "$tmp/herdr.toml" || fail "legacy no restaura el tema de herdr"
grep -qx 'pane_scrollbars = false' "$tmp/herdr.toml" || fail "legacy pierde los ajustes propios de herdr"

# `next` (Alt+Shift+-): only the five sea themes in TUI order; legacy is command-only.
: > "$tmp/log"
run next
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/azul_noche.css" ]] || fail "next desde legacy debe ir a azul_noche"
logged "socat - UNIX-CONNECT:$tmp/ws.sock {\"param\":\"wave_theme\",\"value\":0}" || fail "next no envía el tema al wallpaper"
# Theme changes are silent: no desktop notification.
if grep -q "^notify-send" "$tmp/log"; then fail "el cambio de tema no debe notificar"; fi
run next
logged "wallust cs -q azul_dia" || fail "next desde azul_noche debe ir a azul_dia"
run blanco
: > "$tmp/log"
run next
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/azul_noche.css" ]] || fail "next desde blanco debe volver a azul_noche, sin pasar por legacy"
if grep -q "^notify-send" "$tmp/log"; then fail "el cambio de tema no debe notificar"; fi

# `gaming` (perfil Juego): static wallpapers per screen via hyprpaper + every colour from the wallpaper.
: > "$tmp/log"
run gaming
logged "systemctl --user stop gaming-wallpaper.service" || fail "gaming no limpia el fondo estático anterior"
grep -q "^systemd-run --user --unit=gaming-wallpaper --collect hyprpaper -c $tmp/hyprpaper-gaming.conf" "$tmp/log" || fail "gaming no lanza hyprpaper"
grep -A2 "monitor = HDMI-A-1" "$tmp/hyprpaper-gaming.conf" | grep -q "path = $tmp/robot.png" || fail "HDMI sin el robot"
grep -A2 "monitor = eDP-2" "$tmp/hyprpaper-gaming.conf" | grep -q "path = $tmp/robot2.png" || fail "eDP sin el robot 2"
logged "wallust run -q $tmp/robot.png" || fail "gaming no saca los colores del wallpaper"
[[ "$(readlink "$tmp/waybar/theme.css")" == "theme-wallust.css" ]] || fail "Waybar no usa la paleta del wallpaper"
logged "kbd-light color aabbcc" || fail "el teclado no toma el acento del wallpaper"
logged "omp config set theme.dark wallscreen" || fail "gaming no pone el tema de omp"
grep -q 'accent = "#ff3b3b"' "$tmp/herdr.toml" || fail "gaming no aplica herdr"
if grep -q "^socat" "$tmp/log"; then fail "gaming no debe hablar con wallscreen (está parado)"; fi

# `restore` (salir de Juego): drops the static wallpapers and re-applies wallscreen's saved sea theme.
: > "$tmp/log"
run restore
logged "systemctl --user stop gaming-wallpaper.service" || fail "restore no quita los fondos estáticos"
logged "wallust cs -q rojo_dia" || fail "restore no vuelve al tema guardado del mar"
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/rojo_dia.css" ]] || fail "restore no devuelve Waybar al tema del mar"

# `keyboard` (arranque de Hyprland): only the keyboard, in the saved sea theme's colour.
: > "$tmp/log"
run keyboard
[[ "$(cat "$tmp/log")" == "kbd-light color ff0000" ]] || fail "keyboard debe encender solo el teclado con el color de rojo_dia"

# Night Dragon has its own Waybar look but keeps the red desktop palette and keyboard.
printf 'effect = "dragon"\nwave_theme = "azul_noche"\n' > "$tmp/wallscreen.toml"
: > "$tmp/log"
run keyboard
[[ "$(cat "$tmp/log")" == "kbd-light color ff0000" ]] || fail "keyboard debe ir en rojo con el dragón"
run restore
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/dragon_noche.css" ]] || fail "restore debe poner la barra propia del Dragón Noche"
: > "$tmp/log"
run dragon_noche
logged "wallust cs -q rojo_dia" || fail "el Dragón Noche debe mantener la paleta roja en las apps"
logged "kbd-light color ff0000" || fail "el Dragón Noche debe mantener el teclado rojo"
run next
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/blanco.css" ]] || fail "next desde el Dragón Noche debe continuar como desde Rojo Día"
run rojo_dia
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/rojo_dia.css" ]] || fail "el Rojo Día del mar debe recuperar su propia barra"
# Its original, black-on-paper version goes with the white theme.
printf 'effect = "dragon"\nwave_theme = "azul_noche"\ndragon_original = true\n' > "$tmp/wallscreen.toml"
: > "$tmp/log"
run keyboard
[[ "$(cat "$tmp/log")" == "kbd-light color ffffff" ]] || fail "keyboard debe ir en blanco con el dragón original"
run restore
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/blanco.css" ]] || fail "restore debe recuperar la barra del Dragón Original"
logged "wallust cs -q blanco" || fail "restore debe recuperar la paleta Blanco"

echo "OK wallscreen-theme"
