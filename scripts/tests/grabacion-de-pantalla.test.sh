#!/bin/bash
# Behavior test for grabacion_de_pantalla_parcial.bash: recordings go to the XDG videos folder.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/grabacion_de_pantalla_parcial.bash"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FALLO: $*" >&2; exit 1; }

mkdir -p "$tmp/bin" "$tmp/run"
printf '#!/bin/bash\necho "0,0 100x100"\n' > "$tmp/bin/slurp"
printf '#!/bin/bash\nprintf "wf-recorder %%s\\n" "$*" >> "%s/log"\n' "$tmp" > "$tmp/bin/wf-recorder"
printf '#!/bin/bash\nexit 0\n' > "$tmp/bin/dunstify"
# La carpeta de vídeos del usuario viene de user-dirs.dirs (en español, con tilde), no de una variable.
printf '#!/bin/bash\n[ "$1" = VIDEOS ] && echo "%s/Vídeos"\n' "$tmp" > "$tmp/bin/xdg-user-dir"
chmod +x "$tmp/bin/"*

env -u XDG_VIDEOS_DIR PATH="$tmp/bin:/usr/bin" XDG_RUNTIME_DIR="$tmp/run" HOME="$tmp" bash "$SCRIPT"
sleep 0.2

grep -Fq -- "-f $tmp/Vídeos/Capturas de pantalla/grabacion_" "$tmp/log" || fail "no graba en la carpeta de vídeos XDG: $(cat "$tmp/log" 2>/dev/null)"
[ -d "$tmp/Vídeos/Capturas de pantalla" ] || fail "no crea la carpeta de capturas"
[ -f "$tmp/run/wf-recorder.pid" ] || fail "el estado de la grabación debe ir en XDG_RUNTIME_DIR"

echo "OK grabacion-de-pantalla"
