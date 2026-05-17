#!/bin/bash

set -euo pipefail

SCRIPT_PATH="$(realpath "$0")"
NMCLI_BIN="${NMCLI_BIN:-nmcli}"
LSUSB_BIN="${LSUSB_BIN:-lsusb}"
TEST_MODE="${WIFI_CONFIG_TEST_MODE:-0}"
TEST_STATE_DIR="${WIFI_CONFIG_STATE_DIR:-}"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta la dependencia '$1'." >&2
    exit 1
  fi
}

nmcli_cmd() {
  "$NMCLI_BIN" "$@"
}

print_help() {
  cat <<'EOF'
Uso:
  wifi-config-terminal.bash
  wifi-config-terminal.bash --inline
  wifi-config-terminal.bash --self-test
  wifi-config-terminal.bash --dump-adapters
  wifi-config-terminal.bash --dump-visible <ifname>
  wifi-config-terminal.bash --help

Descripcion:
  Lanza en la terminal actual un selector interactivo para gestionar WiFi
  con NetworkManager. Permite elegir adaptador, red visible, perfil
  guardado, red oculta, radio WiFi y desconexion.

Requisitos:
  - nmcli
  - fzf
EOF
}

die_nmcli() {
  echo "Error: $*" >&2
  exit 1
}

run_nmcli() {
  local output

  if ! output="$(nmcli_cmd "$@" 2>&1)"; then
    die_nmcli "$output"
  fi

  printf '%s\n' "$output"
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

next_test_value() {
  local prefix="$1"
  local counter_file current_index var value

  counter_file="$TEST_STATE_DIR/$prefix.index"
  mkdir -p "$TEST_STATE_DIR"

  if [ -f "$counter_file" ]; then
    current_index="$(cat "$counter_file")"
  else
    current_index=1
  fi

  var="WIFI_CONFIG_${prefix^^}_$current_index"
  value="${!var:-}"
  printf '%s\n' $((current_index + 1)) >"$counter_file"

  if [ -z "$value" ]; then
    echo "Falta $var para el modo de prueba." >&2
    exit 1
  fi

  printf '%s\n' "$value"
}

next_test_pick() {
  next_test_value "pick"
}

next_test_input() {
  next_test_value "input"
}

pick_item() {
  local prompt="$1"
  local items="$2"
  local choice wanted key label

  [ -n "$items" ] || return 1

  if [ "$TEST_MODE" = "1" ]; then
    wanted="$(next_test_pick)"
    while IFS=$'\t' read -r key label; do
      [ -n "${key:-}" ] || continue
      if [ "$key" = "$wanted" ] || [ "$label" = "$wanted" ]; then
        printf '%s\n' "$key"
        return 0
      fi
    done <<<"$items"

    echo "No se encontro la opcion de prueba '$wanted'." >&2
    exit 1
  fi

  choice="$(
    printf '%s\n' "$items" | fzf \
      --layout=reverse \
      --height=85% \
      --border=rounded \
      --cycle \
      --delimiter=$'\t' \
      --with-nth=2 \
      --prompt="$prompt > " \
      --header=$'Enter: seleccionar | Esc: salir'
  )" || return 1

  printf '%s\n' "${choice%%$'\t'*}"
}

prompt_input() {
  local prompt="$1"
  local secret="${2:-0}"

  if [ "$TEST_MODE" = "1" ]; then
    next_test_input
    return 0
  fi

  if [ "$secret" = "1" ]; then
    read -r -s -p "$prompt: " value
    printf '\n' >&2
  else
    read -r -p "$prompt: " value
  fi

  printf '%s\n' "$value"
}

pause_if_needed() {
  [ "$TEST_MODE" = "1" ] && return 0
  printf '\n'
  read -r -p "Pulsa Enter para continuar..." _
}

parse_colon_multiline() {
  awk '
    function flush() {
      if (!seen) {
        return
      }

      print value1 "\t" value2 "\t" value3 "\t" value4
      seen = 0
      value1 = value2 = value3 = value4 = ""
    }

    {
      if ($0 ~ /^FIELD1:/ && seen) {
        flush()
      }

      line = $0
      sub(/^[^:]*:[[:space:]]*/, "", line)

      if ($0 ~ /^FIELD1:/) {
        value1 = line
        seen = 1
      } else if ($0 ~ /^FIELD2:/) {
        value2 = line
        seen = 1
      } else if ($0 ~ /^FIELD3:/) {
        value3 = line
        seen = 1
      } else if ($0 ~ /^FIELD4:/) {
        value4 = line
        seen = 1
      }
    }

    END {
      flush()
    }
  '
}

list_wifi_adapters() {
  local raw_lines iface state connection rank

  raw_lines="$(
    run_nmcli -m multiline -f DEVICE,TYPE,STATE,CONNECTION device status |
      sed \
        -e 's/^DEVICE:/FIELD1:/' \
        -e 's/^TYPE:/FIELD2:/' \
        -e 's/^STATE:/FIELD3:/' \
        -e 's/^CONNECTION:/FIELD4:/' |
      parse_colon_multiline |
      awk -F'\t' '$2 == "wifi" { print $1 "\t" $3 "\t" $4 }'
  )"

  while IFS=$'\t' read -r iface state connection; do
    [ -n "${iface:-}" ] || continue
    [ -n "${connection:-}" ] && [ "$connection" != "--" ] || connection="sin red"

    if [ "$state" = "connected" ]; then
      rank="0"
    else
      rank="1"
    fi

    printf '%s\t%s\t%s | %s | %s | %s\n' \
      "$rank" \
      "$iface" \
      "$iface" \
      "$(adapter_kind_label "$iface")" \
      "$(adapter_hw_label "$iface")" \
      "$connection"
  done <<<"$raw_lines" |
    sort -t $'\t' -k1,1n -k2,2 |
    awk -F'\t' '{ printf "%s\t%s\n", $2, $3 }'
}

adapter_hw_label() {
  local iface="$1"
  local driver path bus

  driver="$(basename "$(readlink -f "/sys/class/net/$iface/device/driver" 2>/dev/null || true)")"
  path="$(readlink -f "/sys/class/net/$iface/device" 2>/dev/null || true)"
  bus="desconocido"

  case "$path" in
  *usb*) bus="usb" ;;
  *pci*) bus="pci" ;;
  *platform*) bus="interna" ;;
  esac

  printf '%s / %s' "$bus" "${driver:-driver?}"
}

adapter_kind_label() {
  local iface="$1"
  local path

  path="$(readlink -f "/sys/class/net/$iface/device" 2>/dev/null || true)"

  case "$path" in
  *usb*) printf 'wifi usb' ;;
  *pci*|*platform*) printf 'wifi interna' ;;
  *) printf 'wifi' ;;
  esac
}

has_usb_wifi_dongle() {
  command -v "$LSUSB_BIN" >/dev/null 2>&1 || return 1
  "$LSUSB_BIN" | grep -Eiq '802\.11|wlan|wireless|wi-?fi'
}

has_usb_wifi_interface() {
  local iface path

  for iface in /sys/class/net/*; do
    iface="$(basename "$iface")"
    path="$(readlink -f "/sys/class/net/$iface/device" 2>/dev/null || true)"
    case "$path" in
    *usb*)
      return 0
      ;;
    esac
  done

  return 1
}

usb_wifi_status_notice() {
  if has_usb_wifi_dongle && ! has_usb_wifi_interface; then
    printf '%s\n' 'dongle usb detectado, pero sin interfaz WiFi activa'
  fi
}

list_visible_networks() {
  local iface="$1"

  run_nmcli device wifi rescan ifname "$iface" >/dev/null

  run_nmcli -m multiline -f SSID,SIGNAL,SECURITY,IN-USE device wifi list ifname "$iface" |
    sed \
      -e 's/^SSID:/FIELD1:/' \
      -e 's/^SIGNAL:/FIELD2:/' \
      -e 's/^SECURITY:/FIELD3:/' \
      -e 's/^IN-USE:/FIELD4:/' |
    parse_colon_multiline |
    awk -F'\t' '
      $1 != "" && $1 != "--" {
        ssid = $1
        signal = $2 + 0
        security = $3 == "" ? "open" : $3
        current = $4 == "*" ? 1 : 0

        if (!(ssid in seen) || current > best_current[ssid] || (current == best_current[ssid] && signal > best_signal[ssid])) {
          seen[ssid] = 1
          best_signal[ssid] = signal
          best_security[ssid] = security
          best_current[ssid] = current
        }
      }

      END {
        for (ssid in seen) {
          suffix = best_current[ssid] ? " | actual" : ""
          printf "%05d\t%s\t%s | %d%% | %s%s\n", 99999 - best_signal[ssid], ssid, ssid, best_signal[ssid], best_security[ssid], suffix
        }
      }
    ' | sort | cut -f2-
}

list_saved_profiles() {
  run_nmcli -m multiline -f NAME,DEVICE,TYPE connection show |
    sed \
      -e 's/^NAME:/FIELD1:/' \
      -e 's/^DEVICE:/FIELD2:/' \
      -e 's/^TYPE:/FIELD3:/' \
      -e 's/^UUID:/FIELD4:/' |
    parse_colon_multiline |
    awk -F'\t' '
      $3 == "802-11-wireless" && !seen[$1]++ {
        device = $2 == "" ? "sin dispositivo" : $2
        printf "%s\t%s | %s\n", $1, $1, device
      }
    '
}

wifi_radio_state() {
  trim "$(run_nmcli -t -f WIFI general | head -n1)"
}

current_connection() {
  local iface="$1"

  run_nmcli -t -f GENERAL.CONNECTION device show "$iface" |
    awk -F: 'NR == 1 { sub(/^[^:]*:/, "", $0); print }'
}

print_header() {
  local iface="$1"
  local radio current hw usb_notice

  radio="$(wifi_radio_state)"
  current="$(trim "$(current_connection "$iface")")"
  hw="$(adapter_hw_label "$iface")"
  usb_notice="$(usb_wifi_status_notice || true)"

  [ -n "$current" ] || current="sin red"

  clear >&2
  printf 'wifi\n' >&2
  printf -- '----\n' >&2
  printf 'adaptador: %s (%s)\n' "$iface" "$hw" >&2
  printf 'radio: %s\n' "$radio" >&2
  printf 'conexion: %s\n' "$current" >&2
  if [ -n "$usb_notice" ]; then
    printf 'aviso: %s\n' "$usb_notice" >&2
  fi
  printf '\n' >&2
}

choose_adapter() {
  local adapters

  adapters="$(list_wifi_adapters)"
  [ -n "$adapters" ] || die_nmcli "No se encontraron adaptadores WiFi."
  pick_item "adaptador" "$adapters"
}

choose_action() {
  local iface="$1"
  local actions

  actions=$(
    cat <<EOF
visible	Red visible
saved	Perfil guardado
hidden	Red oculta
radio	Toggle radio
disconnect	Desconectar
change	Cambiar adaptador
exit	Salir
EOF
  )

  print_header "$iface"
  pick_item "accion" "$actions"
}

connect_visible() {
  local iface="$1"
  local networks ssid password

  networks="$(list_visible_networks "$iface")"
  [ -n "$networks" ] || die_nmcli "No se encontraron redes visibles para $iface."
  ssid="$(pick_item "red" "$networks")" || return 0
  password="$(prompt_input "Clave para '$ssid' (vacio si es abierta)" 1)"

  if [ -n "$password" ]; then
    run_nmcli device wifi connect "$ssid" ifname "$iface" password "$password" >/dev/null
  else
    run_nmcli device wifi connect "$ssid" ifname "$iface" >/dev/null
  fi

  printf "Conectado a '%s' con %s.\n" "$ssid" "$iface"
  pause_if_needed
}

connect_saved() {
  local iface="$1"
  local profiles profile

  profiles="$(list_saved_profiles)"
  [ -n "$profiles" ] || die_nmcli "No hay perfiles WiFi guardados."
  profile="$(pick_item "perfil" "$profiles")" || return 0
  run_nmcli connection up id "$profile" ifname "$iface" >/dev/null
  printf "Perfil '%s' activado en %s.\n" "$profile" "$iface"
  pause_if_needed
}

connect_hidden() {
  local iface="$1"
  local ssid password

  ssid="$(prompt_input "SSID oculto")"
  [ -n "$ssid" ] || return 0
  password="$(prompt_input "Clave para '$ssid' (vacio si es abierta)" 1)"

  if [ -n "$password" ]; then
    run_nmcli device wifi connect "$ssid" ifname "$iface" password "$password" hidden yes >/dev/null
  else
    run_nmcli device wifi connect "$ssid" ifname "$iface" hidden yes >/dev/null
  fi

  printf "Red oculta '%s' configurada en %s.\n" "$ssid" "$iface"
  pause_if_needed
}

toggle_radio() {
  local next

  if [ "$(wifi_radio_state)" = "enabled" ]; then
    next="off"
  else
    next="on"
  fi

  run_nmcli radio wifi "$next" >/dev/null
  printf "Radio WiFi: %s.\n" "$next"
  pause_if_needed
}

disconnect_adapter() {
  local iface="$1"

  run_nmcli device disconnect "$iface" >/dev/null
  printf "Adaptador %s desconectado.\n" "$iface"
  pause_if_needed
}

run_inline_ui() {
  local iface action

  require_cmd "$NMCLI_BIN"
  require_cmd fzf

  if [ "$TEST_MODE" = "1" ] && [ -z "$TEST_STATE_DIR" ]; then
    TEST_STATE_DIR="$(mktemp -d)"
    trap 'rm -rf "$TEST_STATE_DIR"' EXIT
  fi

  iface="$(choose_adapter)"

  while true; do
    action="$(choose_action "$iface")" || exit 0

    case "$action" in
    visible) connect_visible "$iface" ;;
    saved) connect_saved "$iface" ;;
    hidden) connect_hidden "$iface" ;;
    radio) toggle_radio ;;
    disconnect) disconnect_adapter "$iface" ;;
    change) iface="$(choose_adapter)" ;;
    exit) exit 0 ;;
    esac
  done
}

make_fake_nmcli() {
  local fake_bin="$1"

  cat >"$fake_bin" <<'EOF'
#!/bin/bash
set -euo pipefail

log_file="${FAKE_NMCLI_LOG:?}"
printf '%s\n' "$*" >>"$log_file"

case "$*" in
  "-m multiline -f DEVICE,TYPE,STATE,CONNECTION device status")
    cat <<'OUT'
DEVICE:                         wlan0
TYPE:                           wifi
STATE:                          disconnected
CONNECTION:                     --

DEVICE:                         wlan1
TYPE:                           wifi
STATE:                          connected
CONNECTION:                     OfficeNet
OUT
    ;;
  "device wifi rescan ifname wlan0")
    printf 'success\n'
    ;;
  "-m multiline -f SSID,SIGNAL,SECURITY,IN-USE device wifi list ifname wlan0")
    cat <<'OUT'
IN-USE:
SSID:                           CafeFree
SIGNAL:                         48
SECURITY:

IN-USE:
SSID:                           Casa 5G
SIGNAL:                         82
SECURITY:                       WPA2

IN-USE:                         *
SSID:                           OfficeNet
SIGNAL:                         61
SECURITY:                       WPA3
OUT
    ;;
  "device wifi rescan ifname wlan1")
    printf 'success\n'
    ;;
  "-m multiline -f SSID,SIGNAL,SECURITY,IN-USE device wifi list ifname wlan1")
    cat <<'OUT'
IN-USE:                         *
SSID:                           OfficeNet
SIGNAL:                         61
SECURITY:                       WPA3
OUT
    ;;
  "-m multiline -f NAME,DEVICE,TYPE connection show")
    cat <<'OUT'
NAME:                           Casa 5G
DEVICE:
TYPE:                           802-11-wireless

NAME:                           OfficeNet
DEVICE:                         wlan1
TYPE:                           802-11-wireless

NAME:                           cable
DEVICE:                         enp1s0
TYPE:                           802-3-ethernet
OUT
    ;;
  "-t -f WIFI general")
    printf 'enabled\n'
    ;;
  "-t -f GENERAL.CONNECTION device show wlan0")
    printf 'GENERAL.CONNECTION:--\n'
    ;;
  "-t -f GENERAL.CONNECTION device show wlan1")
    printf 'GENERAL.CONNECTION:OfficeNet\n'
    ;;
  "device wifi connect Casa 5G ifname wlan0 password secret123")
    printf 'success\n'
    ;;
  "connection up id Casa 5G ifname wlan1")
    printf 'success\n'
    ;;
  "device wifi connect HiddenLab ifname wlan1 password hiddenpass hidden yes")
    printf 'success\n'
    ;;
  "radio wifi off")
    printf 'success\n'
    ;;
  "device disconnect wlan1")
    printf 'success\n'
    ;;
  *)
    echo "Unhandled fake nmcli args: $*" >&2
    exit 1
    ;;
esac
EOF

  chmod +x "$fake_bin"
}

run_self_test_case() {
  local name="$1"
  local expected_log="$2"
  shift
  shift
  local tmp_dir fake_nmcli log_file output

  tmp_dir="$(mktemp -d)"
  fake_nmcli="$tmp_dir/nmcli"
  log_file="$tmp_dir/nmcli.log"
  make_fake_nmcli "$fake_nmcli"

  if ! output="$(
    env \
      NMCLI_BIN="$fake_nmcli" \
      FAKE_NMCLI_LOG="$log_file" \
      WIFI_CONFIG_TEST_MODE=1 \
      WIFI_CONFIG_STATE_DIR="$tmp_dir/state" \
      "$@" \
      "$SCRIPT_PATH" --inline 2>&1
  )"; then
    printf 'Fallo en %s\n%s\n' "$name" "$output" >&2
    rm -rf "$tmp_dir"
    exit 1
  fi

  if ! grep -Fqx "$expected_log" "$log_file"; then
    printf 'Fallo en %s: no aparecio el comando esperado.\nEsperado: %s\nSalida:\n%s\nLog:\n' "$name" "$expected_log" "$output" >&2
    cat "$log_file" >&2
    rm -rf "$tmp_dir"
    exit 1
  fi

  printf '[ok] %s\n' "$name"
  cat "$log_file"
  rm -rf "$tmp_dir"
}

run_self_tests() {
  run_self_test_case \
    "visible" \
    "device wifi connect Casa 5G ifname wlan0 password secret123" \
    WIFI_CONFIG_PICK_1=wlan0 \
    WIFI_CONFIG_PICK_2=visible \
    WIFI_CONFIG_PICK_3="Casa 5G" \
    WIFI_CONFIG_PICK_4=exit \
    WIFI_CONFIG_INPUT_1=secret123

  run_self_test_case \
    "saved" \
    "connection up id Casa 5G ifname wlan1" \
    WIFI_CONFIG_PICK_1=wlan1 \
    WIFI_CONFIG_PICK_2=saved \
    WIFI_CONFIG_PICK_3="Casa 5G" \
    WIFI_CONFIG_PICK_4=exit

  run_self_test_case \
    "hidden" \
    "device wifi connect HiddenLab ifname wlan1 password hiddenpass hidden yes" \
    WIFI_CONFIG_PICK_1=wlan1 \
    WIFI_CONFIG_PICK_2=hidden \
    WIFI_CONFIG_PICK_3=exit \
    WIFI_CONFIG_INPUT_1=HiddenLab \
    WIFI_CONFIG_INPUT_2=hiddenpass

  run_self_test_case \
    "radio" \
    "radio wifi off" \
    WIFI_CONFIG_PICK_1=wlan0 \
    WIFI_CONFIG_PICK_2=radio \
    WIFI_CONFIG_PICK_3=exit

  run_self_test_case \
    "disconnect" \
    "device disconnect wlan1" \
    WIFI_CONFIG_PICK_1=wlan1 \
    WIFI_CONFIG_PICK_2=disconnect \
    WIFI_CONFIG_PICK_3=exit
}

case "${1:-}" in
--help|-h)
  print_help
  ;;
--inline)
  run_inline_ui
  ;;
--self-test)
  run_self_tests
  ;;
--dump-adapters)
  require_cmd "$NMCLI_BIN"
  list_wifi_adapters
  ;;
--dump-visible)
  require_cmd "$NMCLI_BIN"
  [ -n "${2:-}" ] || die_nmcli "Uso: $0 --dump-visible <ifname>"
  list_visible_networks "$2"
  ;;
*)
  run_inline_ui
  ;;
esac
