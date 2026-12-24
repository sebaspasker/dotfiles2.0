#!/bin/bash
# desktop-profile-status.sh - módulo custom/desktop-profile de Waybar: perfil de pantallas activo en JSON.
# Lee el estado que escribe desktop-profile; se refresca cada pocos segundos y al instante con la señal 12.
set -euo pipefail

DESKTOP_PROFILE_FILE="${DESKTOP_PROFILE_FILE:-${XDG_RUNTIME_DIR:-/tmp}/desktop-profile}"

profile="$(cat "$DESKTOP_PROFILE_FILE" 2>/dev/null || true)"
# Sin perfil aplicado aún (sesión recién iniciada), Hyprland arranca con el diseño de escritorio.
# Iconos Nerd Font escritos como escapes (los glifos de uso privado se pierden al editar).
case "$profile" in
    gaming)   icon=$'\uf11b'; label=JUEGO;      shortcut='Alt+Ctrl+3' ;;  # mando
    portable) icon=$'\uf109'; label=PORTÁTIL;   shortcut='Alt+Ctrl+1' ;;  # portátil
    *)        icon=$'\uf108'; label=ESCRITORIO; shortcut='Alt+Ctrl+2'; profile=desktop ;;  # monitor
esac

tooltip="Perfil de pantallas: ${label,,} (${shortcut}). Portátil Alt+Ctrl+1 · Escritorio Alt+Ctrl+2 · Juego Alt+Ctrl+3 · Siguiente: Windows+Shift+Ctrl+Espacio"
# Solo el icono en la barra; el nombre va en el tooltip y el color lo marca la clase.
printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' "$icon" "$tooltip" "$profile"
