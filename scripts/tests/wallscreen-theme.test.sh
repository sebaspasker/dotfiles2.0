#!/bin/bash
# Behavior test for scripts/wallscreen-theme: Waybar, keyboard, wallpaper IPC and app theming
# (wallust templates, herdr theme block, omp theme, dunst reload) plus the `legacy` snapshot theme.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/wallscreen-theme"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/waybar/themes" "$tmp/bin" "$tmp/legacy" "$tmp/apps"
for t in azul_noche azul_dia marron_dia rojo_dia blanco legacy dragon_noche dragon_blanco; do echo "/* $t */" > "$tmp/waybar/themes/$t.css"; done
for name in kbd-light pkill wallust herdr omp dunstctl notify-send systemd-run systemctl; do
  printf '#!/bin/bash\necho "%s $*" >> "%s/log"\n' "$name" "$tmp" > "$tmp/bin/$name"
done
cat > "$tmp/bin/socat" <<'SOCAT'
#!/bin/bash
request=$(cat)
echo "socat $* $request" >> "${WALLSCREEN_CONFIG%/*}/log"
[[ ! -e "${WALLSCREEN_SOCKET}.offline" ]] || exit 1
case "$request" in
    '{"param":"dragon_original","value":1}') original=true ;;
    '{"param":"dragon_original","value":0}') original=false ;;
    *) exit 0 ;;
esac
sed -i '/^dragon_original *=/d' "$WALLSCREEN_CONFIG"
printf 'dragon_original = %s\n' "$original" >> "$WALLSCREEN_CONFIG"
SOCAT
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
# wallscreen's saved sea theme.
printf 'effect = "pixel_waves"\nwave_theme = "rojo_dia"\n' > "$tmp/wallscreen.toml"

run() {
  WAYBAR_DIR="$tmp/waybar" KBD_LIGHT_BIN="$tmp/bin/kbd-light" PKILL_BIN="$tmp/bin/pkill" \
  SOCAT_BIN="$tmp/bin/socat" WALLSCREEN_SOCKET="$tmp/ws.sock" \
  WALLUST_BIN="$tmp/bin/wallust" HERDR_BIN="$tmp/bin/herdr" OMP_BIN="$tmp/bin/omp" DUNSTCTL_BIN="$tmp/bin/dunstctl" \
  HERDR_CONFIG="$tmp/herdr.toml" HERDR_SNIPPET="$tmp/herdr-snippet.toml" LEGACY_DIR="$tmp/legacy" \
  NOTIFY_BIN="$tmp/bin/notify-send" SYSTEMD_RUN_BIN="$tmp/bin/systemd-run" SYSTEMCTL_BIN="$tmp/bin/systemctl" \
  WALLSCREEN_CONFIG="$tmp/wallscreen.toml" XDG_RUNTIME_DIR="$tmp" \
  GAMING_PICTURES="$tmp/pictures" \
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

# `gaming` (perfil Juego): a still of the dragon per screen via hyprpaper, in the saved version, and its colours.
for variant in night paper; do
    if [[ $variant == paper ]]; then
        printf 'dragon_original = true\n' >> "$tmp/wallscreen.toml"
        theme=dragon_blanco colors=blanco key=ffffff
    else
        theme=dragon_noche colors=rojo_dia key=ff0000
    fi
    touch "$tmp/waybar/themes/$theme.css"
    : > "$tmp/log"
    run gaming
    logged "systemctl --user stop gaming-wallpaper.service" || fail "gaming no limpia el fondo estático anterior"
    grep -q "^systemd-run --user --unit=gaming-wallpaper --collect hyprpaper -c $tmp/hyprpaper-gaming.conf" "$tmp/log" || fail "gaming no lanza hyprpaper"
    while read -r picture output; do
        grep -xA1 "  monitor = $output" "$tmp/hyprpaper-gaming.conf" | grep -qx "  path = $tmp/pictures/still_${variant}_$picture.png" || fail "$output sin su imagen $variant"
    done <<< $'main HDMI-A-1\nportrait desc:BNQ BenQ GL2580 73K03865SL0\nlaptop eDP-2'
    [[ "$(readlink "$tmp/waybar/theme.css")" == "themes/$theme.css" ]] || fail "Waybar no usa $theme en Juego"
    logged "wallust cs -q $colors" || fail "gaming no aplica los colores de $theme"
    logged "kbd-light color $key" || fail "el teclado no toma el color de $theme"
done
sed -i '/^dragon_original/d' "$tmp/wallscreen.toml"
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
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/dragon_blanco.css" ]] || fail "restore debe recuperar el marco del Dragón Original"
logged "wallust cs -q blanco" || fail "restore debe recuperar la paleta Blanco"

# El control solar alterna las variantes del Dragón; no modifica el tema del mar.
status=$(run dragon-status)
[[ "$status" == *'Dragón Noche'* && "$status" == *'\udb81\udda8'* ]] || fail "falta el sol para volver a Noche"
: > "$tmp/log"
run dragon-toggle
logged "socat -u - UNIX-CONNECT:$tmp/ws.sock {\"param\":\"dragon_original\",\"value\":0}" || fail "no pide Noche al daemon"
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/dragon_noche.css" ]] || fail "no aplica la barra Noche"
status=$(run dragon-status)
[[ "$status" == *'Dragón Original'* ]] || fail "el sol no ofrece Original"
run dragon-toggle
logged "socat -u - UNIX-CONNECT:$tmp/ws.sock {\"param\":\"dragon_original\",\"value\":1}" || fail "no pide Original al daemon"
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/dragon_blanco.css" ]] || fail "no aplica el marco de Original"
grep -qxF 'wave_theme = "azul_noche"' "$tmp/wallscreen.toml" || fail "el botón cambió el tema del mar"

# Un daemon inaccesible no debe cambiar la barra ni el teclado.
touch "$tmp/ws.sock.offline"
: > "$tmp/log"
if run dragon-toggle 2>/dev/null; then fail "el botón acepta un daemon sin conexión"; fi
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/dragon_blanco.css" ]] || fail "cambió Waybar sin cambiar el fondo"
if grep -q '^kbd-light' "$tmp/log"; then fail "cambió el teclado sin cambiar el fondo"; fi
rm "$tmp/ws.sock.offline"

for effect in dragon pixel_waves; do
    printf 'effect = "%s"\nwave_theme = "blanco"\n' "$effect" > "$tmp/wallscreen.toml"
    if [[ "$effect" == dragon ]]; then printf '%s\n' gaming > "$tmp/desktop-profile"; else printf '%s\n' desktop > "$tmp/desktop-profile"; fi
    : > "$tmp/log"
    [[ -z "$(run dragon-status)" ]] || fail "el botón aparece en Juego o con el mar"
    run dragon-toggle
    [[ ! -s "$tmp/log" ]] || fail "el botón actuó fuera del modo Dragón"
done
run restore
[[ "$(readlink "$tmp/waybar/theme.css")" == "themes/blanco.css" ]] || fail "el mar Blanco no debe llevar el marco del Dragón"

echo "OK wallscreen-theme"
