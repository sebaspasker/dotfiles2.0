#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SCRIPT_PATH="$PROJECT_DIR/protonvpn-fzf.bash"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  local message="$3"

  [[ "$haystack" == *"$needle"* ]] || fail "$message"
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"
  local message="$3"

  [[ "$haystack" != *"$needle"* ]] || fail "$message"
}

write_mock_protonvpn() {
  local bin_dir="$1"

  cat >"$bin_dir/protonvpn" <<'EOF'
#!/bin/bash
set -euo pipefail

case "${1:-}" in
status)
  cat <<'OUT'
Status: Connected
Server: AM#21 in Yerevan, Armenia
Load: 6%
Protocol: wireguard
Country: Armenia
City: Yerevan
Features: -
OUT
  ;;
countries)
  cat <<'OUT'
AM  Armenia
ES  Spain
OUT
  ;;
cities)
  case "${3:-}" in
  AM)
    cat <<'OUT'
Yerevan  -
Gyumri   P2P
OUT
    ;;
  ES)
    cat <<'OUT'
Madrid    -
Barcelona Secure-Core
OUT
    ;;
  *)
    exit 1
    ;;
  esac
  ;;
connect|disconnect)
  exit 0
  ;;
*)
  exit 1
  ;;
esac
EOF

  chmod +x "$bin_dir/protonvpn"
}

write_stateful_mock_protonvpn() {
  local bin_dir="$1"
  local state_dir="$2"

  cat >"$bin_dir/protonvpn" <<'EOF'
#!/bin/bash
set -euo pipefail

state_dir="${PROTONVPN_TEST_STATE_DIR:?}"

case "${1:-}" in
status)
  cat "$state_dir/status.txt"
  ;;
countries)
  cat <<'OUT'
AM  Armenia
ES  Spain
OUT
  ;;
cities)
  case "${3:-}" in
  AM)
    cat <<'OUT'
Yerevan  -
OUT
    ;;
  ES)
    cat <<'OUT'
Madrid  -
OUT
    ;;
  *)
    exit 1
    ;;
  esac
  ;;
connect)
  case "${2:-}" in
  --country)
    case "${3:-}" in
    ES)
      cat >"$state_dir/status.txt" <<'OUT'
Status: Connected
Server: ES#1 in Madrid, Spain
Load: 12%
Protocol: wireguard
Country: Spain
City: Madrid
Features: -
OUT
      printf 'Connected to ES#1 in Madrid, Spain.\n'
      ;;
    AM)
      cat >"$state_dir/status.txt" <<'OUT'
Status: Connected
Server: AM#21 in Yerevan, Armenia
Load: 6%
Protocol: wireguard
Country: Armenia
City: Yerevan
Features: -
OUT
      ;;
    esac
    ;;
  esac
  ;;
disconnect)
  cat >"$state_dir/status.txt" <<'OUT'
Status: Disconnected
OUT
  ;;
*)
  exit 1
  ;;
esac
EOF

  chmod +x "$bin_dir/protonvpn"
}

with_test_env() {
  local tmp_dir="$1"
  shift

  PATH="$tmp_dir/bin:$PATH" \
    PROTONVPN_BIN="protonvpn" \
    PROTONVPN_FZF_CACHE_DIR="$tmp_dir/cache" \
    "$@"
}

test_main_menu_header_and_feed() {
  local tmp_dir bin_dir header feed

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  mkdir -p "$bin_dir" "$tmp_dir/cache"
  write_mock_protonvpn "$bin_dir"

  with_test_env "$tmp_dir" "$SCRIPT_PATH" --refresh-status-cache >/dev/null
  header="$(with_test_env "$tmp_dir" "$SCRIPT_PATH" --main-menu-header)"
  feed="$(with_test_env "$tmp_dir" "$SCRIPT_PATH" --main-menu-feed)"

  assert_contains "$header" "Estado actual: CONECTADO" "La cabecera no muestra el estado actual"
  assert_contains "$header" "Ciudad: Yerevan" "La cabecera no muestra la ciudad"
  assert_not_contains "$header" "Enter: seleccionar | Esc: salir" "La cabecera sigue mostrando la linea Enter/Esc"
  assert_contains "$feed" $'fastest\tConectar al mas rapido' "El feed no muestra la accion fastest"
  assert_contains "$feed" $'all-cities\tBuscar por todas las ciudades' "El feed no muestra all-cities"
  assert_not_contains "$feed" "status-detail" "El feed sigue exponiendo status-detail"
}

test_choose_all_cities_builds_cache() {
  local tmp_dir bin_dir source_copy output

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  mkdir -p "$bin_dir" "$tmp_dir/cache"
  write_mock_protonvpn "$bin_dir"

  source_copy="$tmp_dir/protonvpn-fzf.source.bash"
  sed '$d' "$SCRIPT_PATH" >"$source_copy"

  output="$(
    PATH="$bin_dir:$PATH" \
      PROTONVPN_BIN="protonvpn" \
      PROTONVPN_FZF_CACHE_DIR="$tmp_dir/cache" \
      bash -lc '
        set -euo pipefail
        source "$1"
        print_loading() { :; }
        print_header() { :; }
        pick_item() {
          local _prompt="$1"
          local _items="$2"
          printf "%s\n" "$_items" | head -n 1 | cut -f1
        }
        ensure_protonvpn_bin
        ensure_countries_cache
        rm -f "$ALL_CITIES_CACHE_FILE"
        result="$(choose_all_cities)"
        printf "RESULT:%s\n" "$result"
        printf "CACHE:%s\n" "$(test -s "$ALL_CITIES_CACHE_FILE" && echo yes || echo no)"
      ' bash "$source_copy"
  )"

  assert_contains "$output" "RESULT:city:" "choose_all_cities no devolvio una ciudad"
  assert_contains "$output" "CACHE:yes" "choose_all_cities no construyo la cache global"
}

test_run_selection_updates_header_after_country_connect() {
  local tmp_dir bin_dir state_dir source_copy output

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  state_dir="$tmp_dir/state"
  mkdir -p "$bin_dir" "$tmp_dir/cache" "$state_dir"

  cat >"$state_dir/status.txt" <<'EOF'
Status: Connected
Server: AM#21 in Yerevan, Armenia
Load: 6%
Protocol: wireguard
Country: Armenia
City: Yerevan
Features: -
EOF

  write_stateful_mock_protonvpn "$bin_dir" "$state_dir"

  source_copy="$tmp_dir/protonvpn-fzf.source.bash"
  sed '$d' "$SCRIPT_PATH" >"$source_copy"

  output="$(
    PATH="$bin_dir:$PATH" \
      PROTONVPN_BIN="protonvpn" \
      PROTONVPN_FZF_CACHE_DIR="$tmp_dir/cache" \
      PROTONVPN_TEST_STATE_DIR="$state_dir" \
      bash -lc '
        set -euo pipefail
        source "$1"
        print_loading() { :; }
        ensure_protonvpn_bin
        ensure_countries_cache
        refresh_status_snapshot >/dev/null 2>&1 || true
        run_selection "country:es" >/dev/null
        print_main_menu_header
      ' bash "$source_copy"
  )"

  assert_contains "$output" "Estado actual: CONECTADO" "La cabecera no muestra el estado conectado tras cambiar de pais"
  assert_contains "$output" "Pais: Spain" "La cabecera sigue mostrando el pais anterior tras conectar"
  assert_contains "$output" "Ciudad: Madrid" "La cabecera no muestra la ciudad nueva tras conectar"
}

test_main_menu_header_and_feed
test_choose_all_cities_builds_cache
test_run_selection_updates_header_after_country_connect

echo "protonvpn-fzf tests: OK"
