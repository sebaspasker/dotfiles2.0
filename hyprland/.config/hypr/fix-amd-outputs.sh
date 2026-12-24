#!/usr/bin/env bash
# Recupera las salidas de la GPU AMD (eDP-2 + BenQ via adaptador USB-C->HDMI)
# cuando quedan sin modo (0x0) tras suspender.
#
# El kernel recupera el enlace DP (DM_MST "DP12, 4-lane link detected" y el
# conector queda "connected"), pero el compositor no consigue hacer modeset en
# esa salida y la deja a 0x0. Dejar la GPU AMD con CERO salidas activas y
# recargar fuerza a recrear el conector y devuelve el modo.
#
# ponytail: deshabilitar solo una de las dos salidas NO basta (probado: sigue a
# 0x0). Tienen que caer las dos a la vez.
#
# Sin argumentos: no hace nada si las salidas estan bien (uso en after_sleep_cmd).
# Con --force: actua siempre (uso desde el bind ALT+SHIFT+F12).
set -euo pipefail

BENQ='desc:BNQ BenQ GL2580 73K03865SL0'
WALLSCREEN="$HOME/Proyectos/dynamic_wallscreen/target/release/wallscreen"
FORCE="${1:-}"
LOG="${XDG_RUNTIME_DIR:-/tmp}/fix-amd-outputs.log"

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
log "invocado (force='${FORCE}')"

# Exclusion mutua: un doble toque del bind, o el bind mientras corre el hook de
# resume, solaparia dos recuperaciones. La segunda deja constancia y sale.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/fix-amd-outputs.lock"
if ! flock -n 9; then
  log "omitido: otra recuperación mantiene el lock"
  exit 0
fi

monitors() { hyprctl monitors -j 2>/dev/null; }

# Roto = alguna salida anunciada sin modo, o el BenQ conectado a nivel de kernel
# pero ausente en el compositor.
is_broken() {
  local json; json=$(monitors) || return 1
  [ -n "$json" ] || return 1
  if echo "$json" | jq -e 'any(.[]; .width == 0)' >/dev/null; then return 0; fi
  if grep -qx connected /sys/class/drm/card2-DP-*/status 2>/dev/null \
     && ! echo "$json" | jq -e 'any(.[]; .name | startswith("DP-"))' >/dev/null; then
    return 0
  fi
  return 1
}

if [ "$FORCE" != "--force" ] && ! is_broken; then
  log "salidas OK, no hago nada: $(monitors | jq -rc '[.[] | "\(.name) \(.width)x\(.height)"]')"
  exit 0
fi
log "recuperando: $(monitors | jq -rc '[.[] | "\(.name) \(.width)x\(.height)"]')"

# Guard: este script deja las dos salidas AMD apagadas unos segundos. Sin una
# salida viva en la otra GPU te quedarias a ciegas si algo falla por el camino.
monitors | jq -e '.[] | select(.name == "HDMI-A-1" and .width > 0)' >/dev/null || {
  log "ABORTADO: HDMI-A-1 no está activa; no apago las salidas AMD"
  echo "HDMI-A-1 no esta activa: abortando para no quedarte sin ninguna pantalla" >&2
  exit 1
}

# Red de seguridad mientras las salidas estan apagadas. No se desarma hasta
# comprobar que las tres han vuelto con modo válido.
trap 'hyprctl reload >/dev/null 2>&1 || true' EXIT

hyprctl eval "hl.monitor({ output = [[$BENQ]], disabled = true }); hl.monitor({ output = [[eDP-2]], disabled = true })"
sleep 3

# Tras s2idle la primera recarga puede llegar antes de que el enlace USB-C/MST
# termine de asentarse. Reintentar con espera limitada; una sola recarga dejó
# únicamente HDMI-A-1 activa en la reproducción del 2026-09-16.
restored=0
for attempt in 1 2 3; do
  hyprctl reload
  sleep 5
  json=$(monitors || true)
  if echo "$json" | jq -e '
    any(.[]; .name == "HDMI-A-1" and .width > 0) and
    any(.[]; .name == "eDP-2" and .width > 0) and
    any(.[]; (.name | startswith("DP-")) and .width > 0)
  ' >/dev/null; then
    restored=1
    log "restauradas en intento $attempt: $(echo "$json" | jq -rc '[.[] | "\(.name) \(.width)x\(.height)"]')"
    break
  fi
  log "intento $attempt incompleto: $(echo "$json" | jq -rc '[.[] | "\(.name) \(.width)x\(.height)"]' 2>/dev/null || echo sin-IPC)"
done

if [ "$restored" -ne 1 ]; then
  log "ERROR: no volvieron las tres salidas; dejo que el trap reintente reload"
  exit 1
fi

# Salidas verificadas: desarmar la red para que no haya un reload adicional.
trap - EXIT

# `hyprctl reload` deja el layout de hyprland.lua (= perfil escritorio). Si el
# perfil activo es Juego, se reaplica (y desktop-profile mantiene el fondo parado).
# wallscreen pierde sus layer-surfaces al recrearse las salidas y no maneja hotplug.
profile="$(cat "${XDG_RUNTIME_DIR:-/tmp}/desktop-profile" 2>/dev/null || true)"
if [ "$profile" = gaming ]; then
  log "reaplicando perfil gaming"
  "$HOME/.config/scripts/desktop-profile" gaming >/dev/null
else
  systemctl --user restart wallscreen.service
fi

monitors | jq -r '.[] | "\(.name) \(.width)x\(.height)"'
log "completado: $(monitors | jq -rc '[.[] | "\(.name) \(.width)x\(.height)"]')"
