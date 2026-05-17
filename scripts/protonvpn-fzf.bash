#!/bin/bash

set -euo pipefail

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
CACHE_ROOT="${PROTONVPN_FZF_CACHE_DIR:-$CACHE_DIR/protonvpn-fzf}"
COUNTRIES_CACHE_FILE="${CACHE_ROOT}/countries.tsv"
CITY_CACHE_DIR="${CACHE_ROOT}/cities"
ALL_CITIES_CACHE_FILE="${CACHE_ROOT}/all-cities.tsv"
STATUS_CACHE_FILE="${CACHE_ROOT}/status.tsv"
STATUS_REFRESH_LOCK_DIR="${CACHE_ROOT}/status-refresh.lock"
CACHE_TTL_SECONDS="${PROTONVPN_FZF_CACHE_TTL:-900}"
STATUS_CACHE_TTL_SECONDS="${PROTONVPN_FZF_STATUS_CACHE_TTL:-2}"
STATUS_REFRESH_LOCK_TTL_SECONDS="${PROTONVPN_FZF_STATUS_REFRESH_LOCK_TTL:-15}"
SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/$(basename -- "${BASH_SOURCE[0]}")"

STATUS_SNAPSHOT_CACHE=""
STATUS_SNAPSHOT_CACHE_AT=0
COUNTRY_INDEX_LOADED=0
declare -A COUNTRY_ID_TO_CODE=()
declare -A COUNTRY_ID_TO_NAME=()

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta la dependencia '$1'." >&2
    exit 1
  fi
}

resolve_protonvpn_bin() {
  if [ -n "${PROTONVPN_BIN:-}" ]; then
    printf '%s\n' "$PROTONVPN_BIN"
    return 0
  fi

  if command -v protonvpn >/dev/null 2>&1; then
    printf 'protonvpn\n'
    return 0
  fi

  if command -v protonvpn-cli >/dev/null 2>&1; then
    printf 'protonvpn-cli\n'
    return 0
  fi

  echo "Error: no se encontro 'protonvpn' ni 'protonvpn-cli'." >&2
  exit 1
}

PROTONVPN_BIN="${PROTONVPN_BIN:-}"

ensure_protonvpn_bin() {
  if [ -z "$PROTONVPN_BIN" ]; then
    PROTONVPN_BIN="$(resolve_protonvpn_bin)"
  fi
}

protonvpn_cmd() {
  ensure_protonvpn_bin
  "$PROTONVPN_BIN" "$@"
}

print_help() {
  cat <<'EOF'
Uso:
  protonvpn-fzf.bash
  protonvpn-fzf.bash [consulta_inicial]
  protonvpn-fzf.bash --cache
  protonvpn-fzf.bash --refresh-cache
  protonvpn-fzf.bash --list
  protonvpn-fzf.bash --preview <id>
  protonvpn-fzf.bash --run <id>
  protonvpn-fzf.bash --status
  protonvpn-fzf.bash --status-detail
  protonvpn-fzf.bash --help

Descripcion:
  Selector interactivo para ProtonVPN CLI con fzf. Permite filtrar por
  pais/region, ciudad, features y estado de conexion, y ejecutar acciones
  comunes como conectar rapido, elegir pais/ciudad, buscar en todas
  las ciudades cacheadas, ver el estado detallado y desconectar.

Uso interactivo recomendado:
  - Usa "Todas las ciudades" para buscar por ciudad, pais y features
  - Enter sobre un pais conecta al servidor mas rapido de ese pais
  - Enter sobre una ciudad conecta al servidor mas rapido de esa ciudad
  - Alt-R refresca cache y estado actual

Requisitos:
  - fzf
  - protonvpn o protonvpn-cli

Variables opcionales:
  PROTONVPN_BIN                 Fuerza el binario a usar
  PROTONVPN_FZF_CACHE_DIR       Directorio del cache
  PROTONVPN_FZF_CACHE_TTL       TTL del cache en segundos (default: 900)
EOF
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

pause_if_needed() {
  printf '\n' >&2
  read -r -p "Pulsa Enter para volver al menu..." _ || true
}

sanitize_field() {
  local value="$1"
  local parts=()

  value="${value//$'\t'/ }"
  value="${value//$'\n'/ }"
  read -r -a parts <<<"$value"
  printf '%s' "${parts[*]}"
}

slugify() {
  printf '%s' "$1" |
    tr '[:upper:]' '[:lower:]' |
    sed 's/[^a-z0-9]/-/g; s/-\{2,\}/-/g; s/^-//; s/-$//'
}

file_is_fresh() {
  local target_file="$1"
  file_is_younger_than "$target_file" "$CACHE_TTL_SECONDS"
}

file_is_younger_than() {
  local target_file="$1"
  local ttl_seconds="$2"
  local now modified_age

  [ -f "$target_file" ] || return 1

  now="$(date +%s)"
  modified_age="$((now - $(stat -c %Y "$target_file")))"

  [ "$modified_age" -lt "$ttl_seconds" ]
}

clear_status_snapshot_cache() {
  STATUS_SNAPSHOT_CACHE=""
  STATUS_SNAPSHOT_CACHE_AT=0
  rm -f "$STATUS_CACHE_FILE"
}

clear_status_refresh_lock() {
  rmdir "$STATUS_REFRESH_LOCK_DIR" >/dev/null 2>&1 || true
}

reset_status_refresh_state() {
  clear_status_refresh_lock
  clear_status_snapshot_cache
}

sync_status_snapshot_after_change() {
  reset_status_refresh_state
  refresh_status_snapshot
}

clear_country_index() {
  COUNTRY_ID_TO_CODE=()
  COUNTRY_ID_TO_NAME=()
  COUNTRY_INDEX_LOADED=0
}

load_country_index() {
  local country_code country_name country_id

  ensure_countries_cache

  if [ "$COUNTRY_INDEX_LOADED" -eq 1 ]; then
    return 0
  fi

  clear_country_index
  while IFS=$'\t' read -r country_code country_name; do
    [ -n "${country_name:-}" ] || continue
    country_id="country:$(slugify "${country_code:-$country_name}")"
    COUNTRY_ID_TO_CODE["$country_id"]="$country_code"
    COUNTRY_ID_TO_NAME["$country_id"]="$country_name"
  done <"$COUNTRIES_CACHE_FILE"

  COUNTRY_INDEX_LOADED=1
}

parse_country_list() {
  awk '
    /^[[:space:]]*$/ { next }
    /^[[:space:]]*[-=+|]+[[:space:]]*$/ { next }
    /^[[:space:]]*(Code|CODE|Country|COUNTRY|Region|REGION)([[:space:]][[:space:]]+|\t)/ { next }

    {
      line = $0
      gsub(/\r/, "", line)
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]]+$/, "", line)

      code = ""
      name = ""
      if (match(line, /[[:space:]][[:space:]]+|\t+/)) {
        left = substr(line, 1, RSTART - 1)
        right = substr(line, RSTART + RLENGTH)
      } else {
        name = line
      }

      sub(/[[:space:]]+$/, "", left)
      sub(/^[[:space:]]+/, "", right)

      if (left ~ /^[A-Z][A-Z0-9-]*$/) {
        code = left
        name = right
      } else if (right ~ /^[A-Z][A-Z0-9-]*$/) {
        code = right
        name = left
      } else {
        name = line
        code = ""
      }

      if (name == "") {
        next
      }

      printf "%s\t%s\n", code, name
    }
  '
}

parse_city_list() {
  awk '
    /^[[:space:]]*$/ { next }
    /^[[:space:]]*[-=+|]+[[:space:]]*$/ { next }
    /^[[:space:]]*(City|CITY|Features|FEATURES)([[:space:]][[:space:]]+|\t)/ { next }
    /Cities in / { next }

    {
      line = $0
      gsub(/\r/, "", line)
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]]+$/, "", line)

      features = ""
      if (match(line, /[[:space:]][[:space:]]+|\t+/)) {
        city = substr(line, 1, RSTART - 1)
        features = substr(line, RSTART + RLENGTH)
      } else {
        city = line
      }

      sub(/[[:space:]]+$/, "", city)
      sub(/^[[:space:]]+/, "", features)

      printf "%s\t%s\n", city, features
    }
  '
}

build_countries_cache() {
  local tmp_file countries_raw countries_list country_code country_name

  mkdir -p "$CACHE_ROOT" "$CITY_CACHE_DIR"
  tmp_file="$(mktemp)"

  countries_raw="$(protonvpn_cmd countries list 2>/dev/null || true)"
  countries_list="$(printf '%s\n' "$countries_raw" | parse_country_list)"

  if [ -z "$countries_list" ]; then
    rm -f "$tmp_file"
    echo "Error: no se pudo obtener la lista de paises de ProtonVPN." >&2
    exit 1
  fi

  while IFS=$'\t' read -r country_code country_name; do
    [ -n "${country_name:-}" ] || continue
    country_code="$(sanitize_field "$country_code")"
    country_name="$(sanitize_field "$country_name")"
    printf '%s\t%s\n' "$country_code" "$country_name" >>"$tmp_file"
  done <<<"$countries_list"

  mv "$tmp_file" "$COUNTRIES_CACHE_FILE"
  rm -f "$ALL_CITIES_CACHE_FILE"
  clear_country_index
}

ensure_countries_cache() {
  if file_is_fresh "$COUNTRIES_CACHE_FILE"; then
    return 0
  fi

  build_countries_cache
}

country_city_cache_file() {
  local country_code="$1"
  printf '%s/%s.tsv\n' "$CITY_CACHE_DIR" "$(slugify "$country_code")"
}

build_city_cache_for_country() {
  local country_code="$1"
  local country_name="$2"
  local target_file tmp_file cities_raw cities_list city features

  mkdir -p "$CITY_CACHE_DIR"
  target_file="$(country_city_cache_file "${country_code:-$country_name}")"
  tmp_file="$(mktemp)"

  if [ -n "$country_code" ]; then
    cities_raw="$(protonvpn_cmd cities list "$country_code" 2>/dev/null || true)"
  else
    cities_raw="$(protonvpn_cmd cities list "$country_name" 2>/dev/null || true)"
  fi

  cities_list="$(printf '%s\n' "$cities_raw" | parse_city_list)"

  while IFS=$'\t' read -r city features; do
    [ -n "${city:-}" ] || continue
    city="$(sanitize_field "$city")"
    features="$(sanitize_field "${features:--}")"

    printf 'city:%s:%s\tcity\t%s\t%s\t%s\t%s\t%s %s %s\n' \
      "$(slugify "${country_code:-$country_name}")" \
      "$(slugify "$city")" \
      "$country_code" \
      "$country_name" \
      "$city" \
      "${features:--}" \
      "$country_name" \
      "$city" \
      "${features:--}" >>"$tmp_file"
  done <<<"$cities_list"

  mv "$tmp_file" "$target_file"
}

ensure_city_cache_for_country() {
  local country_code="$1"
  local country_name="$2"
  local target_file

  target_file="$(country_city_cache_file "${country_code:-$country_name}")"
  if file_is_fresh "$target_file"; then
    return 0
  fi

  build_city_cache_for_country "$country_code" "$country_name"
  rm -f "$ALL_CITIES_CACHE_FILE"
}

build_all_cities_cache() {
  local tmp_file country_code country_name target_file

  ensure_countries_cache
  mkdir -p "$CACHE_ROOT" "$CITY_CACHE_DIR"
  tmp_file="$(mktemp)"

  while IFS=$'\t' read -r country_code country_name; do
    [ -n "${country_name:-}" ] || continue
    ensure_city_cache_for_country "$country_code" "$country_name"
    target_file="$(country_city_cache_file "${country_code:-$country_name}")"
    [ -f "$target_file" ] && cat "$target_file" >>"$tmp_file"
  done <"$COUNTRIES_CACHE_FILE"

  mv "$tmp_file" "$ALL_CITIES_CACHE_FILE"
}

ensure_all_cities_cache() {
  [ -f "$ALL_CITIES_CACHE_FILE" ]
}

all_city_rows() {
  ensure_all_cities_cache
  [ -f "$ALL_CITIES_CACHE_FILE" ] && cat "$ALL_CITIES_CACHE_FILE"
}

load_status_snapshot() {
  local force_refresh="${1:-}"
  local now

  if [ "$force_refresh" != "--fresh" ] && [ -n "$STATUS_SNAPSHOT_CACHE" ]; then
    if [ "$STATUS_SNAPSHOT_CACHE_AT" -gt 0 ]; then
      now="$(date +%s)"
      if [ "$((now - STATUS_SNAPSHOT_CACHE_AT))" -lt "$STATUS_CACHE_TTL_SECONDS" ]; then
        return 0
      fi
    fi
  fi

  if [ "$force_refresh" != "--fresh" ] && load_status_snapshot_from_disk; then
    return 0
  fi

  refresh_status_snapshot
}

load_status_snapshot_from_disk() {
  local allow_stale="${1:-}"

  [ -s "$STATUS_CACHE_FILE" ] || return 1
  if [ "$allow_stale" != "--allow-stale" ]; then
    file_is_younger_than "$STATUS_CACHE_FILE" "$STATUS_CACHE_TTL_SECONDS" || return 1
  fi

  STATUS_SNAPSHOT_CACHE="$(cat "$STATUS_CACHE_FILE")"
  STATUS_SNAPSHOT_CACHE_AT="$(stat -c %Y "$STATUS_CACHE_FILE")"
}

set_placeholder_status_snapshot() {
  STATUS_SNAPSHOT_CACHE="$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "cargando" \
    "cargando" \
    "cargando" \
    "cargando" \
    "cargando" \
    "cargando" \
    "cargando" \
    "cargando" \
    "-")"
  STATUS_SNAPSHOT_CACHE_AT=0
}

write_status_snapshot_to_disk() {
  local tmp_file

  mkdir -p "$CACHE_ROOT"
  tmp_file="$(mktemp)"
  printf '%s\n' "$STATUS_SNAPSHOT_CACHE" >"$tmp_file"
  mv "$tmp_file" "$STATUS_CACHE_FILE"
}

parse_status_snapshot_raw() {
  local raw="$1"
  local status_line server_line protocol_line load_line ip_line country_line city_line features_line location_line line

  status_line="desconocido"
  server_line="-"
  protocol_line="-"
  load_line="-"
  ip_line="-"
  country_line="-"
  city_line="-"
  features_line="-"
  location_line="-"

  while IFS= read -r line; do
    case "${line%%:*}" in
    Status)
      status_line="$(trim "${line#*:}")"
      ;;
    Server)
      server_line="$(trim "${line#*:}")"
      ;;
    Load)
      load_line="$(trim "${line#*:}")"
      ;;
    Protocol)
      protocol_line="$(trim "${line#*:}")"
      ;;
    IP)
      ip_line="$(trim "${line#*:}")"
      ;;
    Country)
      country_line="$(trim "${line#*:}")"
      ;;
    City)
      city_line="$(trim "${line#*:}")"
      ;;
    Features)
      features_line="$(trim "${line#*:}")"
      ;;
    esac
  done <<<"$raw"

  case "${raw,,}" in
  *disconnected* | *not\ connected*)
    status_line="desconectado"
    ;;
  *connected\ to* | [[:space:]]connected* | connected*)
    status_line="conectado"
    ;;
  esac

  if [ "$server_line" != "-" ] && [[ "$server_line" == *" in "* ]]; then
    location_line="${server_line#* in }"

    case "$location_line" in
    *", via "*)
      city_line="${location_line%%, via *}"
      country_line="${location_line#*, via }"
      ;;
    *", "*)
      city_line="${location_line%%, *}"
      country_line="${location_line#*, }"
      ;;
    *)
      country_line="$location_line"
      ;;
    esac
  fi

  STATUS_SNAPSHOT_CACHE="$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$status_line" \
    "$server_line" \
    "$load_line" \
    "$country_line" \
    "$city_line" \
    "$protocol_line" \
    "$ip_line" \
    "$features_line" \
    "$(sanitize_field "$raw")")"
  STATUS_SNAPSHOT_CACHE_AT="$(date +%s)"
}

refresh_status_snapshot() {
  local raw

  raw="$(protonvpn_cmd status 2>&1 || true)"
  parse_status_snapshot_raw "$raw"
  write_status_snapshot_to_disk
}

refresh_status_snapshot_async_if_needed() {
  local lock_age

  if [ -n "$STATUS_SNAPSHOT_CACHE" ] && [ "$STATUS_SNAPSHOT_CACHE_AT" -gt 0 ]; then
    if [ "$(( $(date +%s) - STATUS_SNAPSHOT_CACHE_AT ))" -lt "$STATUS_CACHE_TTL_SECONDS" ]; then
      return 0
    fi
  fi

  if file_is_younger_than "$STATUS_CACHE_FILE" "$STATUS_CACHE_TTL_SECONDS"; then
    return 0
  fi

  mkdir -p "$CACHE_ROOT"
  if [ -d "$STATUS_REFRESH_LOCK_DIR" ]; then
    lock_age="$(( $(date +%s) - $(stat -c %Y "$STATUS_REFRESH_LOCK_DIR") ))"
    if [ "$lock_age" -ge "$STATUS_REFRESH_LOCK_TTL_SECONDS" ]; then
      rmdir "$STATUS_REFRESH_LOCK_DIR" >/dev/null 2>&1 || true
    fi
  fi
  if ! mkdir "$STATUS_REFRESH_LOCK_DIR" 2>/dev/null; then
    return 0
  fi

  nohup "$SCRIPT_PATH" --refresh-status-cache-unlock >/dev/null 2>&1 </dev/null &
}

load_status_snapshot_nonblocking() {
  local now

  if [ -n "$STATUS_SNAPSHOT_CACHE" ] && [ "$STATUS_SNAPSHOT_CACHE_AT" -gt 0 ]; then
    now="$(date +%s)"
    if [ "$((now - STATUS_SNAPSHOT_CACHE_AT))" -lt "$STATUS_CACHE_TTL_SECONDS" ]; then
      return 0
    fi

    refresh_status_snapshot_async_if_needed
    return 0
  fi

  if load_status_snapshot_from_disk; then
    return 0
  fi

  if load_status_snapshot_from_disk --allow-stale; then
    refresh_status_snapshot_async_if_needed
    return 0
  fi

  set_placeholder_status_snapshot
  refresh_status_snapshot_async_if_needed
}

status_snapshot() {
  load_status_snapshot "${1:-}"
  printf '%s\n' "$STATUS_SNAPSHOT_CACHE"
}

status_badge() {
  local status="$1"

  case "${status,,}" in
  conectado* | connected*)
    printf 'CONECTADO'
    ;;
  desconectado* | disconnected* | *not\ connected*)
    printf 'DESCONECTADO'
    ;;
  cargando*)
    printf 'CARGANDO'
    ;;
  *)
    printf 'ESTADO?'
    ;;
  esac
}

pick_item() {
  local prompt="$1"
  local items="$2"
  local header="${3:-Enter: seleccionar | Esc: salir}"
  local choice

  [ -n "$items" ] || return 1

  choice="$(
    printf '%s\n' "$items" | fzf \
      --layout=reverse \
      --height=85% \
      --border=rounded \
      --cycle \
      --delimiter=$'\t' \
      --with-nth=2 \
      --prompt="$prompt > " \
      --header="$header"
  )" || return 1

  printf '%s\n' "${choice%%$'\t'*}"
}

status_summary_line() {
  local status_info status server load

  load_status_snapshot_nonblocking
  status_info="$STATUS_SNAPSHOT_CACHE"
  IFS=$'\t' read -r status server load _ <<<"$status_info"

  case "$(status_badge "$status")" in
  CONECTADO)
    printf 'Estado actual: CONECTADO | Servidor: %s | Carga: %s\n' "$server" "$load"
    ;;
  DESCONECTADO)
    printf 'Estado actual: DESCONECTADO\n'
    ;;
  *)
    printf 'Estado actual: %s | Servidor: %s\n' "$status" "$server"
    ;;
  esac
}

print_status_details() {
  local status_info status server load country city protocol ip features raw

  load_status_snapshot --fresh
  status_info="$STATUS_SNAPSHOT_CACHE"
  IFS=$'\t' read -r status server load country city protocol ip features raw <<<"$status_info"

  printf 'Estado VPN\n'
  printf -- '----------\n'
  printf 'Estado:        %s\n' "$(status_badge "$status")"
  printf 'Servidor:      %s\n' "$server"
  printf 'Carga:         %s\n' "$load"
  printf 'Pais:          %s\n' "$country"
  printf 'Ciudad:        %s\n' "$city"
  printf 'Protocolo:     %s\n' "$protocol"
  printf 'IP:            %s\n' "$ip"
  printf 'Features:      %s\n' "$features"
  printf '\n'

  case "$(status_badge "$status")" in
  CONECTADO)
    printf 'Resumen: VPN conectada y lista para usar.\n'
    ;;
  DESCONECTADO)
    printf 'Resumen: no hay una conexion VPN activa.\n'
    ;;
  *)
    printf 'Resumen: estado reportado por ProtonVPN: %s\n' "$status"
    ;;
  esac
}

print_header() {
  local mode_line="${1:-}"
  local status_info="${2:-}"
  local status server load country city protocol ip features

  if [ -z "$status_info" ]; then
    load_status_snapshot_nonblocking
    status_info="$STATUS_SNAPSHOT_CACHE"
  fi
  IFS=$'\t' read -r status server load country city protocol ip features _ <<<"$status_info"

  clear >&2
  printf 'protonvpn\n' >&2
  printf -- '---------\n' >&2
  printf 'estado: %s\n' "$(status_badge "$status")" >&2
  printf 'servidor: %s\n' "$server" >&2
  printf 'carga: %s\n' "$load" >&2
  printf 'pais: %s\n' "$country" >&2
  printf 'ciudad: %s\n' "$city" >&2
  printf 'protocolo: %s\n' "$protocol" >&2
  printf 'features: %s\n' "$features" >&2
  if [ -n "$mode_line" ]; then
    printf '%s\n' "$mode_line" >&2
  fi
  printf '\n' >&2
}

print_loading() {
  local message="$1"
  local status_info="${2:-}"
  print_header "cargando: $message" "$status_info"
}

show_current_status_screen() {
  print_header
}

print_actions_and_locations() {
  local status_info="${1:-}"
  local status server load country city protocol ip features country_code country_name

  if [ -z "$status_info" ]; then
    load_status_snapshot_nonblocking
    status_info="$STATUS_SNAPSHOT_CACHE"
  fi
  IFS=$'\t' read -r status server load country city protocol ip features _ <<<"$status_info"

  printf 'action:fastest\taction\t-\tRapido\t-\t-\taccion fastest rapido mejor servidor\n'
  printf 'action:random\taction\t-\tAleatorio\t-\t-\taccion random aleatorio cualquier servidor\n'
  printf 'action:country\taction\t-\tPor pais\t-\t-\taccion buscar conectar por pais region country\n'
  printf 'action:city\taction\t-\tPor ciudad\t-\t-\taccion buscar conectar por ciudad city\n'
  printf 'action:all-cities\taction\t-\tTodas las ciudades\t-\tcache global\taction buscar conectar por ciudad pais features cache\n'
  printf 'action:status-detail\taction\t-\tVer estado VPN\t-\tactual\taction ver estado vpn conectado carga protocolo ip servidor\n'
  printf 'action:refresh\taction\t-\tRefrescar cache\t-\t-\taccion refrescar cache ubicaciones estado\n'

  case "${status,,}" in
  conectado* | connected*)
    printf 'action:disconnect\taction\t-\tDesconectar\t-\t-\tDESCONECTAR cerrar conexion actual\n'
    ;;
  esac

  ensure_countries_cache
  while IFS=$'\t' read -r country_code country_name; do
    [ -n "${country_name:-}" ] || continue
    printf 'country:%s\tcountry\t%s\t%s\t-\t-\t%s\n' \
      "$(slugify "${country_code:-$country_name}")" \
      "$country_code" \
      "$country_name" \
      "$country_name"
  done <"$COUNTRIES_CACHE_FILE"
}

format_display_rows() {
  local status_info="${1:-}"
  local status server

  if [ -z "$status_info" ]; then
    load_status_snapshot_nonblocking
    status_info="$STATUS_SNAPSHOT_CACHE"
  fi
  IFS=$'\t' read -r status server _ <<<"$status_info"

  while IFS=$'\t' read -r id kind country_code country_name city_name features search_blob; do
    [ -n "${id:-}" ] || continue

    case "$kind" in
    action)
      printf '%s\t[%s] accion | %-12s | %-20s | %-20s | %s\n' \
        "$id" \
        "$(status_badge "$status")" \
        "$country_name" \
        "${city_name:--}" \
        "${features:--}" \
        "$search_blob"
      ;;
    country)
      printf '%s\t[%s] pais   | %-12s | %-20s | %-20s | %s\n' \
        "$id" \
        "$(status_badge "$status")" \
        "${country_code:--}" \
        "$country_name" \
        "-" \
        "${features:--}"
      ;;
    city)
      printf '%s\t[%s] ciudad | %-12s | %-20s | %-20s | %s\n' \
        "$id" \
        "$(status_badge "$status")" \
        "${country_code:--}" \
        "$country_name" \
        "$city_name" \
        "${features:--}"
      ;;
    esac
  done
}

print_list() {
  local status_info

  load_status_snapshot_nonblocking
  status_info="$STATUS_SNAPSHOT_CACHE"
  print_actions_and_locations "$status_info" | format_display_rows "$status_info"
}

country_items() {
  local country_code country_name

  ensure_countries_cache
  while IFS=$'\t' read -r country_code country_name; do
    [ -n "${country_name:-}" ] || continue
    printf 'country:%s\t%s | %s\n' \
      "$(slugify "${country_code:-$country_name}")" \
      "$country_name" \
      "$country_code"
  done <"$COUNTRIES_CACHE_FILE"
}

city_items() {
  local country_filter="${1:-}"

  if [ -z "$country_filter" ]; then
    all_city_rows
  else
    ensure_countries_cache
    while IFS=$'\t' read -r country_code country_name; do
      [ "$country_code" = "$country_filter" ] || continue
      ensure_city_cache_for_country "$country_code" "$country_name"
      cat "$(country_city_cache_file "${country_code:-$country_name}")"
    done <"$COUNTRIES_CACHE_FILE"
  fi | awk -F'\t' '
    $2 == "city" {
      features = $6 == "" ? "-" : $6
      printf "%s\t%s | %s | %s | %s\n", $1, $5, $4, $3, features
    }
  '
}

choose_action() {
  local reload_cmd header_cmd choice

  reload_cmd="$(printf '%q' "$SCRIPT_PATH")"
  reload_cmd="$reload_cmd --main-menu-feed"
  header_cmd="$(printf '%q' "$SCRIPT_PATH")"
  header_cmd="$header_cmd --main-menu-header"

  choice="$(
    "$SCRIPT_PATH" --main-menu-feed | fzf --layout=reverse \
      --height=85% \
      --border=rounded \
      --cycle \
      --delimiter=$'\t' \
      --with-nth=2 \
      --prompt="accion > " \
      --header-first \
      --header="$("$SCRIPT_PATH" --main-menu-header)" \
      --bind "load:reload:sleep 1; $reload_cmd+transform-header:$header_cmd"
  )" || return 1

  printf '%s\n' "${choice%%$'\t'*}"
}

main_menu_items() {
  local status_info status

  status_info="${1:-}"
  IFS=$'\t' read -r status _ <<<"$status_info"

  cat <<'EOF'
fastest	Conectar al mas rapido
random	Conectar aleatorio
country	Buscar por pais / region
city	Buscar por ciudad
all-cities	Buscar por todas las ciudades
refresh	Refrescar cache
EOF

  case "${status,,}" in
  conectado* | connected*)
    printf 'disconnect\tDesconectar\n'
    ;;
  esac

  printf 'exit\tSalir\n'
}

print_main_menu_feed() {
  local status_info

  load_status_snapshot_nonblocking
  status_info="$STATUS_SNAPSHOT_CACHE"
  main_menu_items "$status_info"
}

print_main_menu_header() {
  local status_info status server load country city protocol ip features

  load_status_snapshot_nonblocking
  status_info="$STATUS_SNAPSHOT_CACHE"
  IFS=$'\t' read -r status server load country city protocol ip features _ <<<"$status_info"

  printf 'Estado actual: %s\n' "$(status_badge "$status")"
  printf 'Servidor: %s\n' "$server"
  printf 'Carga: %s\n' "$load"
  printf 'Pais: %s\n' "$country"
  printf 'Ciudad: %s\n' "$city"
  printf 'Protocolo: %s\n' "$protocol"
  printf 'Features: %s\n' "$features"
  printf '\n'
}

choose_country() {
  local items

  print_loading "lista de paises..."
  items="$(country_items)"
  [ -n "$items" ] || {
    echo "Error: no se encontraron paises en cache." >&2
    return 1
  }

  print_header
  pick_item "pais" "$items" "Enter: conectar al pais | Esc: volver"
}

choose_city() {
  local country_id country_code country_name items

  country_id="$(choose_country)" || return 1
  [ -n "$country_id" ] || return 1
  country_code="$(country_id_to_code "$country_id")"
  country_name="$(country_id_to_name "$country_id")"

  print_loading "ciudades de ${country_name:-$country_code}..."
  items="$(city_items "$country_code")"
  [ -n "$items" ] || {
    echo "Error: no se encontraron ciudades en cache." >&2
    return 1
  }

  print_header
  pick_item "ciudad" "$items" "Enter: conectar a la ciudad | Esc: volver"
}

choose_all_cities() {
  local items

  print_loading "todas las ciudades..."
  if [ ! -f "$ALL_CITIES_CACHE_FILE" ]; then
    build_all_cities_cache
  fi

  items="$(city_items)"
  [ -n "$items" ] || {
    echo "Error: no se encontraron ciudades en la cache global actual." >&2
    return 1
  }

  print_header
  pick_item "ciudades" "$items" "Enter: conectar a la ciudad | Esc: volver"
}

country_id_to_code() {
  local target_id="$1"

  load_country_index
  [ -n "${COUNTRY_ID_TO_CODE[$target_id]+x}" ] || return 1
  printf '%s\n' "${COUNTRY_ID_TO_CODE[$target_id]}"
}

country_id_to_name() {
  local target_id="$1"

  load_country_index
  [ -n "${COUNTRY_ID_TO_NAME[$target_id]+x}" ] || return 1
  printf '%s\n' "${COUNTRY_ID_TO_NAME[$target_id]}"
}

city_row_by_id() {
  local target_id="$1"
  local country_slug country_code country_name target_file

  case "$target_id" in
  city:*)
    country_slug="${target_id#city:}"
    country_slug="${country_slug%%:*}"
    ;;
  *)
    return 1
    ;;
  esac

  load_country_index
  country_code=""
  country_name=""
  for target_file in "${!COUNTRY_ID_TO_NAME[@]}"; do
    if [ "${target_file#country:}" = "$country_slug" ]; then
      country_code="${COUNTRY_ID_TO_CODE[$target_file]}"
      country_name="${COUNTRY_ID_TO_NAME[$target_file]}"
      break
    fi
  done
  [ -n "${country_name:-}" ] || return 1

  ensure_city_cache_for_country "$country_code" "$country_name"
  target_file="$(country_city_cache_file "${country_code:-$country_name}")"
  [ -f "$target_file" ] || return 1

  awk -F'\t' -v target="$target_id" '$1 == target { print; exit }' "$target_file"
}

print_preview() {
  local target_id="$1"
  local status_info status server load country city protocol ip features raw
  local show_status_block=1

  ensure_protonvpn_bin

  case "$target_id" in
  fastest|action:fastest)
    show_status_block=0
    printf 'Accion: conectar al servidor mas rapido\n'
    printf 'Comando: %s connect\n' "$PROTONVPN_BIN"
    ;;
  random|action:random)
    show_status_block=0
    printf 'Accion: conectar a una ubicacion aleatoria\n'
    printf 'Comando: %s connect --random\n' "$PROTONVPN_BIN"
    ;;
  country|action:country)
    show_status_block=0
    printf 'Accion: elegir un pais y conectar al servidor mas rapido de ese pais\n'
    ;;
  city|action:city)
    show_status_block=0
    printf 'Accion: elegir una ciudad y conectar al servidor mas rapido de esa ciudad\n'
    ;;
  all-cities|action:all-cities)
    show_status_block=0
    printf 'Accion: buscar en cache global por ciudad, pais y features\n'
    ;;
  refresh|action:refresh)
    show_status_block=0
    printf 'Accion: refrescar cache global de paises y ciudades para Tor, P2P y Secure Core\n'
    ;;
  disconnect|action:disconnect)
    show_status_block=0
    printf 'Accion: desconectar la sesion actual\n'
    printf 'Comando: %s disconnect\n' "$PROTONVPN_BIN"
    ;;
  *)
    load_status_snapshot_nonblocking
    status_info="$STATUS_SNAPSHOT_CACHE"
    IFS=$'\t' read -r status server load country city protocol ip features raw <<<"$status_info"

    if [ "$show_status_block" -eq 1 ]; then
      printf 'Estado actual: %s\n' "$status"
      printf 'Servidor:      %s\n' "$server"
      printf 'Carga:         %s\n' "$load"
      printf 'Pais:          %s\n' "$country"
      printf 'Ciudad:        %s\n' "$city"
      printf 'Protocolo:     %s\n' "$protocol"
      printf 'IP:            %s\n' "$ip"
      printf 'Features:      %s\n' "$features"
      printf '\n'
    fi

    ensure_countries_cache
    {
      while IFS=$'\t' read -r country_code country_name; do
        printf 'country:%s\tcountry\t%s\t%s\t-\t-\t%s\n' \
          "$(slugify "${country_code:-$country_name}")" \
          "$country_code" \
          "$country_name" \
          "$country_name"
      done <"$COUNTRIES_CACHE_FILE"
      all_city_rows
    } | awk -F'\t' -v target="$target_id" '
      $1 == target {
        printf "Seleccion:     %s\n", $2
        printf "Codigo pais:   %s\n", $3
        printf "Pais:          %s\n", $4
        printf "Ciudad:        %s\n", $5
        printf "Features:      %s\n", $6
      }
    '
    ;;
  esac

  if [ "$show_status_block" -eq 1 ]; then
    return 0
  fi
}

run_selection() {
  local target_id="$1"
  local row kind country_code country_name city_name features

  case "$target_id" in
  action:fastest)
    protonvpn_cmd connect
    sync_status_snapshot_after_change
    return 0
    ;;
  action:random)
    protonvpn_cmd connect --random
    sync_status_snapshot_after_change
    return 0
    ;;
  action:refresh)
    build_countries_cache
    clear_status_snapshot_cache
    return 0
    ;;
  action:status-detail)
    print_status_details
    return 0
    ;;
  action:all-cities|action:country|action:city)
    return 0
    ;;
  action:disconnect)
    protonvpn_cmd disconnect
    sync_status_snapshot_after_change
    return 0
    ;;
  esac

  case "$target_id" in
  country:*)
    country_code="$(country_id_to_code "$target_id" || true)"
    if [ -n "$country_code" ]; then
      print_loading "conectando por pais..."
      reset_status_refresh_state
      protonvpn_cmd connect --country "$country_code"
      sync_status_snapshot_after_change
      return 0
    fi
    ;;
  city:*)
    row="$(city_row_by_id "$target_id")"
    if [ -n "$row" ]; then
      IFS=$'\t' read -r _ kind country_code country_name city_name features _ <<<"$row"
      print_loading "conectando por ciudad..."
      reset_status_refresh_state
      protonvpn_cmd connect --city "$city_name"
      sync_status_snapshot_after_change
      return 0
    fi
    ;;
  esac

  row="$(
    {
      country_items_raw() {
        local country_code country_name
        while IFS=$'\t' read -r country_code country_name; do
          [ -n "${country_name:-}" ] || continue
          printf 'country:%s\tcountry\t%s\t%s\t-\t-\t%s\n' \
            "$(slugify "${country_code:-$country_name}")" \
            "$country_code" \
            "$country_name" \
            "$country_name"
        done <"$COUNTRIES_CACHE_FILE"
      }
      ensure_countries_cache
      country_items_raw
      all_city_rows
    } | awk -F'\t' -v target="$target_id" '$1 == target { print; exit }'
  )"

  if [ -z "$row" ]; then
    echo "Error: seleccion desconocida '$target_id'." >&2
    exit 1
  fi

  IFS=$'\t' read -r _ kind country_code country_name city_name features _ <<<"$row"

  case "$kind" in
  country)
    print_loading "conectando por pais..."
    reset_status_refresh_state
    if [ -n "$country_code" ] && [ "$country_code" != "-" ]; then
      protonvpn_cmd connect --country "$country_code"
    else
      protonvpn_cmd connect --country "$country_name"
    fi
    sync_status_snapshot_after_change
    ;;
  city)
    print_loading "conectando por ciudad..."
    reset_status_refresh_state
    protonvpn_cmd connect --city "$city_name"
    sync_status_snapshot_after_change
    ;;
  *)
    echo "Error: tipo de seleccion no soportado '$kind'." >&2
    exit 1
    ;;
  esac
}

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  print_help
  exit 0
fi

if [ "${1:-}" = "--cache" ]; then
  ensure_countries_cache
  cat "$COUNTRIES_CACHE_FILE"
  exit 0
fi

if [ "${1:-}" = "--refresh-cache" ]; then
  build_countries_cache
  build_all_cities_cache
  cat "$COUNTRIES_CACHE_FILE"
  exit 0
fi

if [ "${1:-}" = "--status" ]; then
  status_snapshot
  exit 0
fi

if [ "${1:-}" = "--refresh-status-cache" ]; then
  ensure_protonvpn_bin
  refresh_status_snapshot
  exit 0
fi

if [ "${1:-}" = "--refresh-status-cache-unlock" ]; then
  ensure_protonvpn_bin
  refresh_status_snapshot
  rmdir "$STATUS_REFRESH_LOCK_DIR" >/dev/null 2>&1 || true
  exit 0
fi

if [ "${1:-}" = "--status-detail" ]; then
  print_status_details
  exit 0
fi

if [ "${1:-}" = "--main-menu-feed" ]; then
  print_main_menu_feed
  exit 0
fi

if [ "${1:-}" = "--main-menu-header" ]; then
  print_main_menu_header
  exit 0
fi

if [ "${1:-}" = "--list" ]; then
  print_list
  exit 0
fi

if [ "${1:-}" = "--preview" ]; then
  [ -n "${2:-}" ] || exit 1
  print_preview "$2"
  exit 0
fi

if [ "${1:-}" = "--run" ]; then
  [ -n "${2:-}" ] || exit 1
  run_selection "$2"
  exit 0
fi

run_inline_ui() {
  local action picked

  require_cmd fzf
  ensure_protonvpn_bin
  ensure_countries_cache

  while true; do
    action="$(choose_action)" || exit 0

    case "$action" in
    fastest)
      print_loading "conectando al mas rapido..."
      protonvpn_cmd connect
      sync_status_snapshot_after_change
      show_current_status_screen
      pause_if_needed
      ;;
    random)
      print_loading "conectando aleatorio..."
      protonvpn_cmd connect --random
      sync_status_snapshot_after_change
      show_current_status_screen
      pause_if_needed
      ;;
    country)
      picked="$(choose_country)" || continue
      [ -n "$picked" ] || continue
      run_selection "$picked"
      show_current_status_screen
      pause_if_needed
      ;;
    city)
      picked="$(choose_city)" || continue
      [ -n "$picked" ] || continue
      run_selection "$picked"
      show_current_status_screen
      pause_if_needed
      ;;
    all-cities)
      picked="$(choose_all_cities)" || continue
      [ -n "$picked" ] || continue
      run_selection "$picked"
      show_current_status_screen
      pause_if_needed
      ;;
    refresh)
      print_loading "refrescando cache global..."
      build_countries_cache
      build_all_cities_cache
      clear_status_snapshot_cache
      pause_if_needed
      ;;
    disconnect)
      print_loading "desconectando..."
      protonvpn_cmd disconnect
      sync_status_snapshot_after_change
      show_current_status_screen
      pause_if_needed
      ;;
    exit)
      exit 0
      ;;
    esac
  done
}

run_inline_ui
