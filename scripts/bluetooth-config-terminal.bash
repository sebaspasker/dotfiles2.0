#!/bin/bash

set -euo pipefail

SCRIPT_PATH="$(realpath "$0")"
BTCTL_BIN="${BTCTL_BIN:-bluetoothctl}"
RFKILL_BIN="${RFKILL_BIN:-rfkill}"
TEST_MODE="${BT_CONFIG_TEST_MODE:-0}"
TEST_STATE_DIR="${BT_CONFIG_STATE_DIR:-}"
BT_SCAN_SECONDS="${BT_SCAN_SECONDS:-4}"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta la dependencia '$1'." >&2
    exit 1
  fi
}

print_help() {
  cat <<'EOF'
Uso:
  bluetooth-config-terminal.bash
  bluetooth-config-terminal.bash --inline
  bluetooth-config-terminal.bash --self-test
  bluetooth-config-terminal.bash --dump-controllers
  bluetooth-config-terminal.bash --dump-devices <controller>
  bluetooth-config-terminal.bash --help

Descripcion:
  Lanza en la terminal actual un selector interactivo para gestionar
  Bluetooth con bluetoothctl. Detecta automaticamente el controlador,
  muestra siempre los dispositivos conectados y permite escanear,
  emparejar, confiar, conectar, desconectar, eliminar y alternar
  estados del adaptador.

Requisitos:
  - bluetoothctl
  - fzf
  - rfkill (opcional, solo para mostrar bloqueo)
EOF
}

die_bt() {
  echo "Error: $*" >&2
  exit 1
}

run_btctl_script() {
  local output command
  local script=""

  for command in "$@"; do
    script+="$command"$'\n'
  done

  script+="quit"$'\n'

  if ! output="$(printf '%s' "$script" | "$BTCTL_BIN" 2>&1)"; then
    die_bt "$output"
  fi

  printf '%s\n' "$output" | sed -E 's/^\[[^]]+\]# ?//'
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

  var="BT_CONFIG_${prefix^^}_$current_index"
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

pause_if_needed() {
  [ "$TEST_MODE" = "1" ] && return 0
  printf '\n'
  read -r -p "Pulsa Enter para continuar..." _
}

controller_show() {
  local controller="$1"
  run_btctl_script "select $controller" "show"
}

device_info() {
  local controller="$1"
  local device="$2"
  run_btctl_script "select $controller" "info $device"
}

controller_field() {
  local controller="$1"
  local field="$2"

  controller_show "$controller" |
    awk -v key="$field" '
      $0 ~ "^[[:space:]]*" key ":" {
        sub("^[[:space:]]*" key ":[[:space:]]*", "", $0)
        print
        exit
      }
    '
}

device_field() {
  local controller="$1"
  local device="$2"
  local field="$3"

  device_info "$controller" "$device" |
    awk -v key="$field" '
      $0 ~ "^[[:space:]]*" key ":" {
        sub("^[[:space:]]*" key ":[[:space:]]*", "", $0)
        print
        exit
      }
    '
}

controller_alias() {
  local controller="$1"
  local alias

  alias="$(trim "$(controller_field "$controller" "Alias")")"
  if [ -n "$alias" ]; then
    printf '%s' "$alias"
  else
    printf '%s' "$controller"
  fi
}

rfkill_bluetooth_status() {
  command -v "$RFKILL_BIN" >/dev/null 2>&1 || return 0

  "$RFKILL_BIN" --noheadings --output SOFT,HARD list bluetooth 2>/dev/null |
    awk 'NF { print "soft=" $1 ", hard=" $2; exit }'
}

list_controllers() {
  local raw_lines controller name controller_prefix default_mark rank alias powered discovering

  raw_lines="$(run_btctl_script "list" | awk '/^Controller / { print }')"

  while read -r line; do
    [ -n "${line:-}" ] || continue
    controller="$(awk '{print $2}' <<<"$line")"
    controller_prefix="Controller $controller "
    name="${line#"$controller_prefix"}"
    default_mark=""

    case "$name" in
    *" [default]")
      name="${name% \[default\]}"
      default_mark="default"
      rank="0"
      ;;
    *)
      rank="1"
      ;;
    esac

    alias="$(trim "$(controller_alias "$controller")")"
    powered="$(trim "$(controller_field "$controller" "Powered")")"
    discovering="$(trim "$(controller_field "$controller" "Discovering")")"
    [ -n "$powered" ] || powered="?"
    [ -n "$discovering" ] || discovering="?"

    printf '%s\t%s\t%s | %s | power=%s | scan=%s%s\n' \
      "$rank" \
      "$controller" \
      "$alias" \
      "$name" \
      "$powered" \
      "$discovering" \
      "${default_mark:+ | $default_mark}"
  done <<<"$raw_lines" |
    sort -t $'\t' -k1,1n -k2,2 |
    awk -F'\t' '{ printf "%s\t%s\n", $2, $3 }'
}

primary_controller() {
  local controllers controller

  controllers="$(list_controllers)"
  [ -n "$controllers" ] || die_bt "No se encontraron controladores Bluetooth."

  controller="$(printf '%s\n' "$controllers" | awk -F'\t' 'NR == 1 { print $1; exit }')"
  [ -n "$controller" ] || die_bt "No se pudo resolver el controlador Bluetooth."
  printf '%s\n' "$controller"
}

refresh_devices() {
  local controller="$1"

  run_btctl_script "select $controller" "scan on" >/dev/null
  sleep "$BT_SCAN_SECONDS"
  run_btctl_script "select $controller" "scan off" >/dev/null
}

list_devices() {
  local controller="$1"
  local raw_lines device name device_prefix connected paired trusted blocked rank status

  raw_lines="$(run_btctl_script "select $controller" "devices" | awk '/^Device / { print }')"

  while read -r line; do
    [ -n "${line:-}" ] || continue
    device="$(awk '{print $2}' <<<"$line")"
    device_prefix="Device $device "
    name="${line#"$device_prefix"}"
    connected="$(trim "$(device_field "$controller" "$device" "Connected")")"
    paired="$(trim "$(device_field "$controller" "$device" "Paired")")"
    trusted="$(trim "$(device_field "$controller" "$device" "Trusted")")"
    blocked="$(trim "$(device_field "$controller" "$device" "Blocked")")"

    if [ "$connected" = "yes" ]; then
      rank="0"
    elif [ "$paired" = "yes" ]; then
      rank="1"
    else
      rank="2"
    fi

    status="paired=${paired:-?} | trusted=${trusted:-?} | connected=${connected:-?}"
    if [ -n "$blocked" ]; then
      status="$status | blocked=$blocked"
    fi

    printf '%s\t%s\t%s | %s\n' \
      "$rank" \
      "$device" \
      "$name" \
      "$status"
  done <<<"$raw_lines" |
    sort -t $'\t' -k1,1n -k2,2 |
    awk -F'\t' '{ printf "%s\t%s\n", $2, $3 }'
}

controller_powered() {
  trim "$(controller_field "$1" "Powered")"
}

controller_pairable() {
  trim "$(controller_field "$1" "Pairable")"
}

controller_discoverable() {
  trim "$(controller_field "$1" "Discoverable")"
}

controller_discovering() {
  trim "$(controller_field "$1" "Discovering")"
}

device_name() {
  local controller="$1"
  local device="$2"
  local name

  name="$(trim "$(device_field "$controller" "$device" "Name")")"
  if [ -n "$name" ]; then
    printf '%s' "$name"
  else
    printf '%s' "$device"
  fi
}

connected_devices_summary() {
  local controller="$1"
  local raw_lines device connected name summary
  local connected_names=()

  raw_lines="$(run_btctl_script "select $controller" "devices" | awk '/^Device / { print }')"

  while read -r line; do
    [ -n "${line:-}" ] || continue
    device="$(awk '{print $2}' <<<"$line")"
    connected="$(trim "$(device_field "$controller" "$device" "Connected")")"
    if [ "$connected" = "yes" ]; then
      name="$(device_name "$controller" "$device")"
      connected_names+=("$name")
    fi
  done <<<"$raw_lines"

  if [ "${#connected_names[@]}" -eq 0 ]; then
    printf 'ninguno'
  else
    summary=""
    for name in "${connected_names[@]}"; do
      if [ -n "$summary" ]; then
        summary+=", "
      fi
      summary+="$name"
    done
    printf '%s' "$summary"
  fi
}

print_header() {
  local controller="$1"
  local alias powered pairable discoverable discovering rfkill_status connected_devices

  alias="$(controller_alias "$controller")"
  powered="$(controller_powered "$controller")"
  pairable="$(controller_pairable "$controller")"
  discoverable="$(controller_discoverable "$controller")"
  discovering="$(controller_discovering "$controller")"
  rfkill_status="$(rfkill_bluetooth_status || true)"
  connected_devices="$(connected_devices_summary "$controller")"

  clear >&2
  printf 'bluetooth\n' >&2
  printf -- '---------\n' >&2
  printf 'adaptador: %s (%s)\n' "$alias" "$controller" >&2
  printf 'power: %s\n' "${powered:-?}" >&2
  printf 'pairable: %s\n' "${pairable:-?}" >&2
  printf 'discoverable: %s\n' "${discoverable:-?}" >&2
  printf 'scan: %s\n' "${discovering:-?}" >&2
  printf 'conectados: %s\n' "$connected_devices" >&2
  if [ -n "$rfkill_status" ]; then
    printf 'rfkill: %s\n' "$rfkill_status" >&2
  fi
  printf '\n' >&2
}

choose_action() {
  local controller="$1"
  local actions

  actions=$(
    cat <<EOF
device	Seleccionar dispositivo
scan	Escanear dispositivos
power	Toggle Bluetooth
pairable	Toggle pairable
discoverable	Toggle visible
exit	Salir
EOF
  )

  print_header "$controller"
  pick_item "accion" "$actions"
}

choose_device() {
  local controller="$1"
  local devices

  devices="$(list_devices "$controller")"
  [ -n "$devices" ] || die_bt "No se encontraron dispositivos en $controller. Usa primero 'Escanear dispositivos'."
  pick_item "dispositivo" "$devices"
}

choose_device_action() {
  local actions

  actions=$(
    cat <<EOF
pair	Emparejar
trust	Marcar como confiable
connect	Conectar
disconnect	Desconectar
remove	Olvidar dispositivo
info	Ver informacion
back	Volver
EOF
  )

  pick_item "accion dispositivo" "$actions"
}

scan_devices_action() {
  local controller="$1"

  refresh_devices "$controller"
  printf 'Escaneo completado en %s.\n' "$(controller_alias "$controller")"
  pause_if_needed
}

toggle_power() {
  local controller="$1"
  local next

  if [ "$(controller_powered "$controller")" = "yes" ]; then
    next="off"
  else
    next="on"
  fi

  run_btctl_script "select $controller" "power $next" >/dev/null
  printf "Bluetooth %s en %s.\n" "$next" "$(controller_alias "$controller")"
  pause_if_needed
}

toggle_pairable() {
  local controller="$1"
  local next

  if [ "$(controller_pairable "$controller")" = "yes" ]; then
    next="off"
  else
    next="on"
  fi

  run_btctl_script "select $controller" "pairable $next" >/dev/null
  printf "Modo pairable %s en %s.\n" "$next" "$(controller_alias "$controller")"
  pause_if_needed
}

toggle_discoverable() {
  local controller="$1"
  local next

  if [ "$(controller_discoverable "$controller")" = "yes" ]; then
    next="off"
  else
    next="on"
  fi

  run_btctl_script "select $controller" "discoverable $next" >/dev/null
  printf "Modo visible %s en %s.\n" "$next" "$(controller_alias "$controller")"
  pause_if_needed
}

pair_device() {
  local controller="$1"
  local device="$2"

  run_btctl_script "select $controller" "pair $device" >/dev/null
  printf "Dispositivo '%s' emparejado.\n" "$(device_name "$controller" "$device")"
  pause_if_needed
}

trust_device() {
  local controller="$1"
  local device="$2"

  run_btctl_script "select $controller" "trust $device" >/dev/null
  printf "Dispositivo '%s' marcado como confiable.\n" "$(device_name "$controller" "$device")"
  pause_if_needed
}

connect_device() {
  local controller="$1"
  local device="$2"

  run_btctl_script "select $controller" "connect $device" >/dev/null
  printf "Dispositivo '%s' conectado.\n" "$(device_name "$controller" "$device")"
  pause_if_needed
}

disconnect_device() {
  local controller="$1"
  local device="$2"

  run_btctl_script "select $controller" "disconnect $device" >/dev/null
  printf "Dispositivo '%s' desconectado.\n" "$(device_name "$controller" "$device")"
  pause_if_needed
}

remove_device() {
  local controller="$1"
  local device="$2"

  run_btctl_script "select $controller" "remove $device" >/dev/null
  printf "Dispositivo '%s' eliminado.\n" "$(device_name "$controller" "$device")"
  pause_if_needed
}

show_device_info() {
  local controller="$1"
  local device="$2"

  clear >&2
  printf 'informacion dispositivo\n' >&2
  printf -- '----------------------\n' >&2
  device_info "$controller" "$device" >&2
  pause_if_needed
}

manage_device() {
  local controller="$1"
  local device action

  device="$(choose_device "$controller")" || return 0
  action="$(choose_device_action)" || return 0

  case "$action" in
  pair) pair_device "$controller" "$device" ;;
  trust) trust_device "$controller" "$device" ;;
  connect) connect_device "$controller" "$device" ;;
  disconnect) disconnect_device "$controller" "$device" ;;
  remove) remove_device "$controller" "$device" ;;
  info) show_device_info "$controller" "$device" ;;
  back) return 0 ;;
  esac
}

run_inline_ui() {
  local controller action

  require_cmd "$BTCTL_BIN"
  require_cmd fzf

  if [ "$TEST_MODE" = "1" ] && [ -z "$TEST_STATE_DIR" ]; then
    TEST_STATE_DIR="$(mktemp -d)"
    trap 'rm -rf "$TEST_STATE_DIR"' EXIT
  fi

  controller="$(primary_controller)"

  while true; do
    action="$(choose_action "$controller")" || exit 0

    case "$action" in
    device) manage_device "$controller" ;;
    scan) scan_devices_action "$controller" ;;
    power) toggle_power "$controller" ;;
    pairable) toggle_pairable "$controller" ;;
    discoverable) toggle_discoverable "$controller" ;;
    exit) exit 0 ;;
    esac
  done
}

make_fake_bluetoothctl() {
  local fake_bin="$1"

  cat >"$fake_bin" <<'EOF'
#!/bin/bash
set -euo pipefail

log_file="${FAKE_BTCTL_LOG:?}"
input="$(cat)"
commands="$(printf '%s' "$input" | sed '/^quit$/d' | paste -sd'|' -)"
printf '%s\n' "$commands" >>"$log_file"

case "$commands" in
  "list")
    cat <<'OUT'
Controller AA:BB:CC:DD:EE:01 Intel-AX200 [default]
Controller 11:22:33:44:55:66 USB-Dongle
OUT
    ;;
  "select AA:BB:CC:DD:EE:01|show")
    cat <<'OUT'
Controller AA:BB:CC:DD:EE:01
	Name: host-main
	Alias: Intel-AX200
	Powered: yes
	Discovering: no
	Pairable: yes
	Discoverable: no
OUT
    ;;
  "select 11:22:33:44:55:66|show")
    cat <<'OUT'
Controller 11:22:33:44:55:66
	Name: host-usb
	Alias: USB-Dongle
	Powered: no
	Discovering: no
	Pairable: no
	Discoverable: no
OUT
    ;;
  "select AA:BB:CC:DD:EE:01|devices")
    cat <<'OUT'
Device 90:AB:CD:EF:00:01 Auriculares Sony
Device 90:AB:CD:EF:00:02 Teclado MX Keys
OUT
    ;;
  "select 11:22:33:44:55:66|devices")
    cat <<'OUT'
Device 90:AB:CD:EF:00:03 Mando 8BitDo
OUT
    ;;
  "select AA:BB:CC:DD:EE:01|info 90:AB:CD:EF:00:01")
    cat <<'OUT'
Device 90:AB:CD:EF:00:01
	Name: Auriculares Sony
	Paired: yes
	Trusted: yes
	Connected: no
	Blocked: no
OUT
    ;;
  "select AA:BB:CC:DD:EE:01|info 90:AB:CD:EF:00:02")
    cat <<'OUT'
Device 90:AB:CD:EF:00:02
	Name: Teclado MX Keys
	Paired: yes
	Trusted: no
	Connected: yes
	Blocked: no
OUT
    ;;
  "select 11:22:33:44:55:66|info 90:AB:CD:EF:00:03")
    cat <<'OUT'
Device 90:AB:CD:EF:00:03
	Name: Mando 8BitDo
	Paired: no
	Trusted: no
	Connected: no
	Blocked: no
OUT
    ;;
  "select AA:BB:CC:DD:EE:01|scan on")
    printf 'Discovery started\n'
    ;;
  "select AA:BB:CC:DD:EE:01|scan off")
    printf 'Discovery stopped\n'
    ;;
  "select AA:BB:CC:DD:EE:01|connect 90:AB:CD:EF:00:01")
    printf 'Connection successful\n'
    ;;
  "select AA:BB:CC:DD:EE:01|trust 90:AB:CD:EF:00:02")
    printf 'Changing 90:AB:CD:EF:00:02 trust succeeded\n'
    ;;
  "select AA:BB:CC:DD:EE:01|pair 90:AB:CD:EF:00:01")
    printf 'Pairing successful\n'
    ;;
  "select AA:BB:CC:DD:EE:01|disconnect 90:AB:CD:EF:00:02")
    printf 'Successful disconnected\n'
    ;;
  "select AA:BB:CC:DD:EE:01|remove 90:AB:CD:EF:00:01")
    printf 'Device has been removed\n'
    ;;
  "select AA:BB:CC:DD:EE:01|power off")
    printf 'Changing power off succeeded\n'
    ;;
  "select 11:22:33:44:55:66|power on")
    printf 'Changing power on succeeded\n'
    ;;
  "select AA:BB:CC:DD:EE:01|pairable off")
    printf 'Changing pairable off succeeded\n'
    ;;
  "select AA:BB:CC:DD:EE:01|discoverable on")
    printf 'Changing discoverable on succeeded\n'
    ;;
  *)
    echo "Unhandled fake bluetoothctl script: $commands" >&2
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
  local tmp_dir fake_btctl fake_rfkill log_file output

  tmp_dir="$(mktemp -d)"
  fake_btctl="$tmp_dir/bluetoothctl"
  fake_rfkill="$tmp_dir/rfkill"
  log_file="$tmp_dir/bluetoothctl.log"
  make_fake_bluetoothctl "$fake_btctl"

  cat >"$fake_rfkill" <<'EOF'
#!/bin/bash
printf '%s\n' "unblocked unblocked"
EOF
  chmod +x "$fake_rfkill"

  if ! output="$(
    env \
      BTCTL_BIN="$fake_btctl" \
      RFKILL_BIN="$fake_rfkill" \
      FAKE_BTCTL_LOG="$log_file" \
      BT_CONFIG_TEST_MODE=1 \
      BT_CONFIG_STATE_DIR="$tmp_dir/state" \
      BT_SCAN_SECONDS=0 \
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
    "scan" \
    "select AA:BB:CC:DD:EE:01|scan on" \
    BT_CONFIG_PICK_1=scan \
    BT_CONFIG_PICK_2=exit

  run_self_test_case \
    "connect" \
    "select AA:BB:CC:DD:EE:01|connect 90:AB:CD:EF:00:01" \
    BT_CONFIG_PICK_1=device \
    BT_CONFIG_PICK_2=90:AB:CD:EF:00:01 \
    BT_CONFIG_PICK_3=connect \
    BT_CONFIG_PICK_4=exit

  run_self_test_case \
    "trust" \
    "select AA:BB:CC:DD:EE:01|trust 90:AB:CD:EF:00:02" \
    BT_CONFIG_PICK_1=device \
    BT_CONFIG_PICK_2=90:AB:CD:EF:00:02 \
    BT_CONFIG_PICK_3=trust \
    BT_CONFIG_PICK_4=exit

  run_self_test_case \
    "power" \
    "select AA:BB:CC:DD:EE:01|power off" \
    BT_CONFIG_PICK_1=power \
    BT_CONFIG_PICK_2=exit

  run_self_test_case \
    "discoverable" \
    "select AA:BB:CC:DD:EE:01|discoverable on" \
    BT_CONFIG_PICK_1=discoverable \
    BT_CONFIG_PICK_2=exit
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
--dump-controllers)
  require_cmd "$BTCTL_BIN"
  list_controllers
  ;;
--dump-devices)
  require_cmd "$BTCTL_BIN"
  [ -n "${2:-}" ] || die_bt "Uso: $0 --dump-devices <controller>"
  list_devices "$2"
  ;;
*)
  run_inline_ui
  ;;
esac
