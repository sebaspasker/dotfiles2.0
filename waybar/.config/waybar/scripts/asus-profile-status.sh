#!/bin/bash
# asus-profile-status.sh - módulo custom/asus-profile de Waybar: perfil activo de asusctl en JSON.
# Se refresca cada pocos segundos y al instante con la señal 11 (la envía asus-profile).
set -euo pipefail

ASUSCTL_BIN="${ASUSCTL_BIN:-asusctl}"

profile="$("$ASUSCTL_BIN" profile get 2>/dev/null | sed -n 's/^Active profile: //p' || true)"

# Iconos Nerd Font escritos como escapes (los glifos de uso privado se pierden al editar).
case "$profile" in
    Quiet)       icon=$'\uf06c'; label=QUIET ;;       # hoja
    Balanced)    icon=$'\uf24e'; label=BALANCED ;;    # balanza
    Performance) icon=$'\uf135'; label=PERF ;;        # cohete
    *)           icon=$'\uf128'; label='?'; profile="" ;;
esac

class="$(tr '[:upper:]' '[:lower:]' <<< "${profile:-unknown}")"
tooltip="Perfil ASUS: ${profile:-desconocido} (${label}). Siguiente: clic, Alt+Shift+º o Windows+Shift+Espacio · Quiet/Balanced/Performance: Windows+Shift+1/2/3"
# Solo el icono en la barra; el nombre va en el tooltip y el color lo marca la clase.
printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' "$icon" "$tooltip" "$class"
