#!/usr/bin/env bash
# Waybar: interruptor de hyprsunset (filtro de luz azul).
#
# Apagar = `identity` (matriz 1,1,1). NO vale `temperature 6000`: a 6000K
# hyprsunset aplica CTM (1.000, 0.965, 0.929), o sea sigue tiñendo.
#
# El estado real lo da el propio daemon (`identity get`), así que no hay
# fichero de estado que se desincronice con los perfiles de hyprsunset.conf.

NIGHT_TEMP=4000

case "$(hyprctl hyprsunset identity get 2>/dev/null)" in
  false) state=on ;;
  true)  state=off ;;
  *)     state=unavailable ;;   # hyprsunset no está corriendo
esac

if [ "$1" = toggle ]; then
  case "$state" in
    on)  hyprctl hyprsunset identity >/dev/null ;;
    off) hyprctl hyprsunset temperature "$NIGHT_TEMP" >/dev/null ;;
    *)   exit 0 ;;
  esac
  pidof waybar | xargs -r kill -s RTMIN+10
  exit 0
fi

case "$state" in
  on)
    printf '{"text":"","class":"active","tooltip":"Hyprsunset activo · %sK\\nClic para desactivar"}\n' \
      "$(hyprctl hyprsunset temperature 2>/dev/null)"
    ;;
  off)
    printf '{"text":"","class":"inactive","tooltip":"Hyprsunset desactivado (identidad)\\nClic para filtrar a %sK"}\n' \
      "$NIGHT_TEMP"
    ;;
  *)
    printf '{"text":"","class":"unavailable","tooltip":"hyprsunset no está corriendo"}\n'
    ;;
esac
