#!/bin/bash

set -euo pipefail

SCRIPT_PATH="$(realpath "$0")"
SPOTIFY_PLAYER_BIN="${SPOTIFY_PLAYER_BIN:-spotify_player}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/spotify-fzf"
SPOTIFY_APP_CONFIG="${SPOTIFY_APP_CONFIG:-$HOME/.config/spotify-player/app.toml}"
SPOTIFY_PLAYER_CACHE_DIR="${SPOTIFY_PLAYER_CACHE_DIR:-$HOME/.cache/spotify-player}"
SPOTIFY_TOKEN_FILE="${SPOTIFY_TOKEN_FILE:-$SPOTIFY_PLAYER_CACHE_DIR/user_client_token.json}"
SPOTIFY_PLAYLISTS_CACHE_FILE="${SPOTIFY_PLAYLISTS_CACHE_FILE:-$SPOTIFY_PLAYER_CACHE_DIR/Playlists_cache.json}"
SPOTIFY_SAVED_TRACKS_CACHE_FILE="${SPOTIFY_SAVED_TRACKS_CACHE_FILE:-$SPOTIFY_PLAYER_CACHE_DIR/SavedTracks_cache.json}"
LIBRARY_CACHE_TTL="${SPOTIFY_FZF_CACHE_TTL:-21600}"
PLAYBACK_CACHE_TTL="${SPOTIFY_FZF_PLAYBACK_TTL:-3}"
API_RETRY_COUNT="${SPOTIFY_FZF_API_RETRY_COUNT:-3}"
MAIN_MENU_PREVIEW_WINDOW="${SPOTIFY_FZF_MAIN_MENU_PREVIEW_WINDOW:-up:65%:wrap}"
SPOTIFY_DEVICE_WAIT_SECONDS="${SPOTIFY_FZF_DEVICE_WAIT_SECONDS:-8}"
SPOTIFY_WEB_PLAYER_URL="${SPOTIFY_FZF_WEB_PLAYER_URL:-https://open.spotify.com/}"
SPOTIFY_AUTO_AUTH="${SPOTIFY_FZF_AUTO_AUTH:-0}"
SPOTIFY_AUTH_STALE_SECONDS="${SPOTIFY_FZF_AUTH_STALE_SECONDS:-300}"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: falta la dependencia '$1'." >&2
    exit 1
  fi
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

sanitize_field() {
  printf '%s' "$1" | tr '\t' ' ' | tr '\n' ' ' | sed 's/[[:space:]]\+/ /g'
}

hash_key() {
  printf '%s' "$1" | sha1sum | awk '{print $1}'
}

cache_file_for() {
  local key="$1"
  mkdir -p "$CACHE_DIR"
  printf '%s/%s.json\n' "$CACHE_DIR" "$(hash_key "$key")"
}

device_cache_file() {
  mkdir -p "$CACHE_DIR"
  printf '%s/active-device-id\n' "$CACHE_DIR"
}

last_error_file() {
  mkdir -p "$CACHE_DIR"
  printf '%s/last-error\n' "$CACHE_DIR"
}

auth_pid_file() {
  mkdir -p "$CACHE_DIR"
  printf '%s/auth.pid\n' "$CACHE_DIR"
}

auth_log_file() {
  mkdir -p "$CACHE_DIR"
  printf '%s/auth.log\n' "$CACHE_DIR"
}

set_last_error() {
  printf '%s\n' "$1" >"$(last_error_file)"
}

clear_last_error() {
  rm -f "$(last_error_file)"
}

last_error_message() {
  [ -f "$(last_error_file)" ] || return 1
  cat "$(last_error_file)"
}

print_last_error_or() {
  local fallback="$1"

  if ! last_error_message 2>/dev/null; then
    printf '%s\n' "$fallback"
  fi
}

file_is_fresh() {
  local target_file="$1"
  local ttl_seconds="$2"
  local now modified_age

  [ -f "$target_file" ] || return 1

  now="$(date +%s)"
  modified_age="$((now - $(stat -c %Y "$target_file")))"

  [ "$modified_age" -lt "$ttl_seconds" ]
}

spotify_cmd() {
  "$SPOTIFY_PLAYER_BIN" "$@"
}

print_error_row() {
  local scope="$1"
  local message="$2"
  local cleaned

  cleaned="$(sanitize_field "$message")"
  printf '__error__\t\t%s\t\t\t%s | %s\n' "$scope" "$scope" "$cleaned"
}

valid_playback_payload() {
  local payload="$1"

  jq -e 'type == "object" and .device? != null and .item? != null' >/dev/null 2>&1 <<<"$payload"
}

remember_device_id() {
  local payload="$1"
  local device_id

  device_id="$(jq -r '.device.id // empty' <<<"$payload" 2>/dev/null)"
  [ -n "$device_id" ] || return 0
  printf '%s\n' "$device_id" >"$(device_cache_file)"
}

clear_playback_cache() {
  rm -f \
    "$(cache_file_for "playback")" \
    "$(cache_file_for "current-player-api")" \
    "$(cache_file_for "currently-playing-api")" \
    "$(cache_file_for "player-devices")" \
    "$(device_cache_file)"
}

spotify_error_from_file() {
  local body_file="$1"
  local fallback="${2:-Error de Spotify}"
  local message

  message="$(jq -r '
    if type == "object" then
      if (.error? | type) == "object" then
        (.error.message // .error.reason // empty)
      else
        (.error_description // .message // .error // empty)
      end
    else
      empty
    end
  ' "$body_file" 2>/dev/null)"

  if [ -n "$message" ] && [ "$message" != "null" ]; then
    printf '%s\n' "$message"
  else
    printf '%s\n' "$fallback"
  fi
}

spotify_auth_error_message() {
  cat <<'EOF'
La sesion de Spotify ha caducado o fue revocada. Ejecuta `spotify_player authenticate` para renovarla.
EOF
}

spotify_auth_running() {
  local pid elapsed

  [ -f "$(auth_pid_file)" ] || return 1
  pid="$(cat "$(auth_pid_file)")"
  [ -n "$pid" ] || return 1
  if ! kill -0 "$pid" >/dev/null 2>&1; then
    rm -f "$(auth_pid_file)"
    return 1
  fi

  elapsed="$(ps -p "$pid" -o etimes= 2>/dev/null | tr -d '[:space:]')"
  if [ -n "$elapsed" ] && [ "$elapsed" -ge "$SPOTIFY_AUTH_STALE_SECONDS" ]; then
    kill "$pid" >/dev/null 2>&1 || true
    sleep 0.2
    kill -9 "$pid" >/dev/null 2>&1 || true
    rm -f "$(auth_pid_file)"
    set_last_error "La reautenticacion anterior de Spotify se quedo colgada y se reiniciara cuando haga falta."
    return 1
  fi

  return 0
}

spotify_auth_url() {
  local log_file url

  log_file="$(auth_log_file)"
  [ -f "$log_file" ] || return 1
  url="$(sed -n 's/^Browse to: //p' "$log_file" | tail -n 1)"
  [ -n "$url" ] || return 1
  printf '%s\n' "$url"
}

trigger_spotify_auth() {
  local auth_url _attempt

  [ "$SPOTIFY_AUTO_AUTH" = "1" ] || return 1

  if spotify_auth_running; then
    auth_url="$(spotify_auth_url || true)"
    if [ -n "$auth_url" ] && command -v xdg-open >/dev/null 2>&1; then
      xdg-open "$auth_url" >/dev/null 2>&1 &
    fi
    set_last_error "La sesion de Spotify ha caducado. El flujo de autenticacion ya esta en curso; termina el login en el navegador y vuelve a intentarlo."
    return 0
  fi

  : >"$(auth_log_file)"
  spotify_cmd authenticate >"$(auth_log_file)" 2>&1 &
  printf '%s\n' "$!" >"$(auth_pid_file)"

  for _attempt in $(seq 1 10); do
    auth_url="$(spotify_auth_url || true)"
    if [ -n "$auth_url" ]; then
      if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$auth_url" >/dev/null 2>&1 &
      fi
      set_last_error "La sesion de Spotify ha caducado. He abierto la reautenticacion en tu navegador; completa el login y vuelve a intentar la accion."
      return 0
    fi
    sleep 0.5
  done

  set_last_error "$(spotify_auth_error_message)"
  return 1
}

playback_blocker_message() {
  local error_message auth_url

  error_message="$(last_error_message 2>/dev/null || true)"
  if spotify_auth_running; then
    auth_url="$(spotify_auth_url || true)"
    printf '%s\n' "La reautenticacion de Spotify esta en curso en tu navegador."
    if [ -n "$auth_url" ]; then
      printf '%s\n' "URL de login: $auth_url"
    fi
    if [ -n "$error_message" ]; then
      printf '%s\n' "$error_message"
    fi
    return 0
  fi

  if [ -n "$error_message" ]; then
    printf '%s\n' "$error_message"
  else
    printf '%s\n' "No se pudo completar la accion de Spotify."
  fi
}

run_interactive_action() {
  "$@" || {
    playback_blocker_message >&2
    sleep 1
    return 0
  }
}

spotify_client_running() {
  if command -v playerctl >/dev/null 2>&1 && playerctl -l 2>/dev/null | grep -qi '^spotify'; then
    return 0
  fi

  if pgrep -x spotify >/dev/null 2>&1; then
    return 0
  fi

  if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    hyprctl clients -j 2>/dev/null |
      jq -e '
        any(
          .[];
          (
            ((.title // .initialTitle // "") | ascii_downcase) | contains("spotify")
          )
          or (
            ((.class // .initialClass // "") | ascii_downcase) | contains("spotify")
          )
        )
      ' >/dev/null 2>&1 && return 0
  fi

  return 1
}

launch_spotify_client() {
  if spotify_client_running; then
    return 0
  fi

  if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$SPOTIFY_WEB_PLAYER_URL" >/dev/null 2>&1 &
    sleep 1
  fi

  spotify_client_running
}

open_spotify_target() {
  local kind="$1"
  local target_id="${2:-}"
  local web_url

  case "$kind" in
  track)
    web_url="https://open.spotify.com/track/$target_id"
    ;;
  playlist)
    web_url="https://open.spotify.com/playlist/$target_id"
    ;;
  liked)
    web_url="https://open.spotify.com/collection/tracks"
    ;;
  *)
    return 1
    ;;
  esac

  command -v xdg-open >/dev/null 2>&1 || return 1
  xdg-open "$web_url" >/dev/null 2>&1 &
}

playback_json() {
  local target_file output

  target_file="$(cache_file_for "playback")"
  if file_is_fresh "$target_file" "$PLAYBACK_CACHE_TTL"; then
    cat "$target_file"
    return 0
  fi

  if output="$(api_get_json "https://api.spotify.com/v1/me/player" "current-player-api" "$PLAYBACK_CACHE_TTL" 2>/dev/null)" &&
    valid_playback_payload "$output"; then
    printf '%s\n' "$output" >"$target_file"
    remember_device_id "$output"
    cat "$target_file"
    return 0
  fi

  if output="$(api_get_json "https://api.spotify.com/v1/me/player/currently-playing" "currently-playing-api" "$PLAYBACK_CACHE_TTL" 2>/dev/null)" &&
    valid_playback_payload "$output"; then
    printf '%s\n' "$output" >"$target_file"
    remember_device_id "$output"
    cat "$target_file"
    return 0
  fi

  if ! output="$(spotify_cmd get key playback 2>/dev/null)"; then
    output=""
  fi

  if valid_playback_payload "$output"; then
    printf '%s\n' "$output" >"$target_file"
    remember_device_id "$output"
    cat "$target_file"
    return 0
  fi

  if [ ! -f "$target_file" ]; then
    return 1
  fi

  cat "$target_file"
}

spotify_client_id() {
  awk -F'"' '/^client_id[[:space:]]*=/ { print $2; exit }' "$SPOTIFY_APP_CONFIG"
}

token_file_expires_soon() {
  local expires_at now expires_epoch

  expires_at="$(jq -r '.expires_at // empty' "$SPOTIFY_TOKEN_FILE" 2>/dev/null)"
  [ -n "$expires_at" ] || return 0
  now="$(date -u +%s)"
  expires_epoch="$(date -u -d "$expires_at" +%s 2>/dev/null || printf '0')"
  [ "$expires_epoch" -le $((now + 120)) ]
}

refresh_user_token() {
  local refresh_token client_id body_file http_code new_access_token tmp_file error_message

  refresh_token="$(jq -r '.refresh_token // empty' "$SPOTIFY_TOKEN_FILE" 2>/dev/null)"
  client_id="$(spotify_client_id)"
  [ -n "$refresh_token" ] || {
    trigger_spotify_auth || true
    return 1
  }
  [ -n "$client_id" ] || {
    trigger_spotify_auth || true
    return 1
  }

  body_file="$(mktemp)"
  http_code="$(
    curl -sS \
      -o "$body_file" \
      -w '%{http_code}' \
      -X POST https://accounts.spotify.com/api/token \
      -H 'Content-Type: application/x-www-form-urlencoded' \
      --data-urlencode 'grant_type=refresh_token' \
      --data-urlencode "refresh_token=$refresh_token" \
      --data-urlencode "client_id=$client_id"
  )" || {
    rm -f "$body_file"
    trigger_spotify_auth || true
    set_last_error "$(spotify_auth_error_message)"
    return 1
  }

  if [ "$http_code" -lt 200 ] || [ "$http_code" -ge 300 ]; then
    error_message="$(spotify_error_from_file "$body_file" "$(spotify_auth_error_message)")"
    rm -f "$body_file"
    if [ "$http_code" = "400" ] && printf '%s' "$error_message" | grep -qi 'invalid_grant\|revok'; then
      trigger_spotify_auth || true
      set_last_error "$(spotify_auth_error_message)"
    else
      set_last_error "$error_message"
    fi
    return 1
  fi

  new_access_token="$(jq -r '.access_token // empty' "$body_file" 2>/dev/null)"
  [ -n "$new_access_token" ] || {
    rm -f "$body_file"
    trigger_spotify_auth || true
    set_last_error "$(spotify_auth_error_message)"
    return 1
  }

  tmp_file="$(mktemp)"
  jq -n \
    --argjson old "$(jq -c '.' "$SPOTIFY_TOKEN_FILE")" \
    --argjson new "$(jq -c '.' "$body_file")" \
    '($old + $new)
     | .expires_at = ((now + (.expires_in // 3600)) | todateiso8601)
     | if (.refresh_token // "") == "" then .refresh_token = $old.refresh_token else . end' >"$tmp_file"
  mv "$tmp_file" "$SPOTIFY_TOKEN_FILE"
  rm -f "$body_file"
  clear_last_error
}

ensure_user_token() {
  [ -f "$SPOTIFY_TOKEN_FILE" ] || {
    trigger_spotify_auth || true
    set_last_error "$(spotify_auth_error_message)"
    return 1
  }
  if token_file_expires_soon; then
    refresh_user_token || return 1
  fi
  clear_last_error
}

access_token() {
  ensure_user_token || return 1
  jq -r '.access_token // empty' "$SPOTIFY_TOKEN_FILE"
}

player_device_id() {
  local device_id

  if device_id="$(playback_json 2>/dev/null | jq -r '.device.id // empty' 2>/dev/null)" && [ -n "$device_id" ]; then
    printf '%s\n' "$device_id"
    return 0
  fi

  if [ -f "$(device_cache_file)" ]; then
    device_id="$(cat "$(device_cache_file)")"
    if [ -n "$device_id" ]; then
      printf '%s\n' "$device_id"
      return 0
    fi
  fi

  device_id="$(
    api_get_json "https://api.spotify.com/v1/me/player" "current-player-api" "$PLAYBACK_CACHE_TTL" 2>/dev/null |
      jq -r '.device.id // empty' 2>/dev/null | head -n 1
  )"
  if [ -n "$device_id" ]; then
    printf '%s\n' "$device_id" >"$(device_cache_file)"
    printf '%s\n' "$device_id"
    return 0
  fi

  device_id="$(
    api_get_json "https://api.spotify.com/v1/me/player/devices" "player-devices" "$PLAYBACK_CACHE_TTL" 2>/dev/null |
      jq -r '.devices[]? | select(.is_active == true) | .id' 2>/dev/null | head -n 1
  )"
  [ -n "$device_id" ] || return 1
  printf '%s\n' "$device_id"
}

api_get_json() {
  local url="$1"
  local cache_key="$2"
  local ttl_seconds="$3"
  local target_file body_file headers_file http_code retry_after attempt token body tmp_file error_message

  target_file="$(cache_file_for "$cache_key")"
  if file_is_fresh "$target_file" "$ttl_seconds"; then
    cat "$target_file"
    return 0
  fi

  for attempt in $(seq 1 "$API_RETRY_COUNT"); do
    token="$(access_token)" || break
    body_file="$(mktemp)"
    headers_file="$(mktemp)"
    http_code="$(
      curl -sS \
        -D "$headers_file" \
        -o "$body_file" \
        -w '%{http_code}' \
        -H "Authorization: Bearer $token" \
        -H 'Accept: application/json' \
        "$url"
    )"
    body="$(cat "$body_file")"

    if [ "$http_code" = "401" ]; then
      rm -f "$body_file" "$headers_file"
      refresh_user_token || true
      continue
    fi

    if [ "$http_code" = "429" ]; then
      retry_after="$(awk 'tolower($1) == "retry-after:" { gsub("\r", "", $2); print $2; exit }' "$headers_file")"
      rm -f "$body_file" "$headers_file"
      if [ "$attempt" -lt "$API_RETRY_COUNT" ]; then
        sleep "${retry_after:-2}"
        continue
      fi
      [ -f "$target_file" ] && cat "$target_file" && return 0
      return 1
    fi

    if [ "$http_code" -ge 200 ] && [ "$http_code" -lt 300 ]; then
      tmp_file="$(mktemp)"
      printf '%s\n' "$body" >"$tmp_file"
      mv "$tmp_file" "$target_file"
      rm -f "$body_file" "$headers_file"
      clear_last_error
      cat "$target_file"
      return 0
    fi

    error_message="$(spotify_error_from_file "$body_file" "Spotify devolvio HTTP $http_code")"
    rm -f "$body_file" "$headers_file"
    set_last_error "$error_message"
    break
  done

  [ -f "$target_file" ] && cat "$target_file" && return 0
  return 1
}

api_write_request() {
  local method="$1"
  local url="$2"
  local body_json="${3:-}"
  local body_file headers_file http_code retry_after attempt token error_message
  local curl_args=()

  for attempt in $(seq 1 "$API_RETRY_COUNT"); do
    token="$(access_token)" || break
    body_file="$(mktemp)"
    headers_file="$(mktemp)"
    curl_args=(
      -sS
      -X "$method"
      -D "$headers_file"
      -o "$body_file"
      -w '%{http_code}'
      -H "Authorization: Bearer $token"
      -H 'Accept: application/json'
    )
    if [ -n "$body_json" ]; then
      curl_args+=(-H 'Content-Type: application/json' --data "$body_json")
    fi
    http_code="$(curl "${curl_args[@]}" "$url")"

    if [ "$http_code" = "401" ]; then
      rm -f "$body_file" "$headers_file"
      refresh_user_token || true
      continue
    fi

    if [ "$http_code" = "429" ]; then
      retry_after="$(awk 'tolower($1) == "retry-after:" { gsub("\r", "", $2); print $2; exit }' "$headers_file")"
      rm -f "$body_file" "$headers_file"
      if [ "$attempt" -lt "$API_RETRY_COUNT" ]; then
        sleep "${retry_after:-2}"
        continue
      fi
      return 1
    fi

    if [ "$http_code" -ge 200 ] && [ "$http_code" -lt 300 ]; then
      rm -f "$body_file" "$headers_file"
      clear_last_error
      return 0
    fi

    error_message="$(spotify_error_from_file "$body_file" "Spotify devolvio HTTP $http_code")"
    rm -f "$body_file" "$headers_file"
    set_last_error "$error_message"
    break
  done

  return 1
}

api_put_json() {
  api_write_request PUT "$1" "${2:-}"
}

api_post() {
  api_write_request POST "$1" "${2:-}"
}

api_delete_json() {
  api_write_request DELETE "$1" "${2:-}"
}

devices_json() {
  api_get_json "https://api.spotify.com/v1/me/player/devices" "player-devices" "$PLAYBACK_CACHE_TTL"
}

select_controllable_device_id() {
  local payload="$1"

  jq -r '
    [
      .devices[]?
      | select(.id != null and (.is_restricted // false) != true and (.is_private_session // false) != true)
    ] as $devices
    | (($devices | map(select(.is_active == true))) + $devices)
    | .[0].id // empty
  ' <<<"$payload" 2>/dev/null
}

activate_device() {
  local device_id="$1"
  local play_flag="${2:-false}"
  local body_json

  body_json="$(jq -cn --arg id "$device_id" --argjson play "$play_flag" '{device_ids: [$id], play: $play}')"
  api_put_json "https://api.spotify.com/v1/me/player" "$body_json"
}

ensure_playback_device() {
  local payload device_id deadline current_error

  clear_playback_cache
  if payload="$(devices_json 2>/dev/null)"; then
    device_id="$(select_controllable_device_id "$payload")"
    if [ -n "$device_id" ]; then
      if ! jq -e --arg id "$device_id" '.devices[]? | select(.id == $id and .is_active == true)' >/dev/null 2>&1 <<<"$payload"; then
        activate_device "$device_id" false >/dev/null 2>&1 || true
      fi
      printf '%s\n' "$device_id"
      return 0
    fi
  else
    current_error="$(last_error_message 2>/dev/null || true)"
    if printf '%s' "$current_error" | grep -qi 'sesion de Spotify'; then
      return 1
    fi
  fi

  launch_spotify_client || true

  deadline=$((SECONDS + SPOTIFY_DEVICE_WAIT_SECONDS))
  while [ "$SECONDS" -lt "$deadline" ]; do
    clear_playback_cache
    if payload="$(devices_json 2>/dev/null)"; then
      device_id="$(select_controllable_device_id "$payload")"
      if [ -n "$device_id" ]; then
        activate_device "$device_id" false >/dev/null 2>&1 || true
        printf '%s\n' "$device_id"
        return 0
      fi
    fi
    sleep 1
  done

  set_last_error "No se detecto un dispositivo Spotify controlable. Abre Spotify en la app o en https://open.spotify.com/ y espera unos segundos."
  return 1
}

current_track_id() {
  playback_json 2>/dev/null | jq -r '.item.id // .track.id // empty' 2>/dev/null
}

fetch_all_pages() {
  local initial_url="$1"
  local cache_key="$2"
  local ttl_seconds="$3"
  local target_file tmp_file url page items_json next

  target_file="$(cache_file_for "$cache_key")"
  if file_is_fresh "$target_file" "$ttl_seconds"; then
    cat "$target_file"
    return 0
  fi

  tmp_file="$(mktemp)"
  printf '[]\n' >"$tmp_file"
  url="$initial_url"

  while [ -n "$url" ] && [ "$url" != "null" ]; do
    page="$(api_get_json "$url" "${cache_key}:$(printf '%s' "$url" | sha1sum | awk '{print $1}')" "$ttl_seconds")" || {
      [ -f "$target_file" ] && rm -f "$tmp_file" && cat "$target_file" && return 0
      rm -f "$tmp_file"
      return 1
    }
    items_json="$(jq '.items // []' <<<"$page")"
    jq -s '.[0] + .[1]' "$tmp_file" <(printf '%s\n' "$items_json") >"${tmp_file}.next"
    mv "${tmp_file}.next" "$tmp_file"
    next="$(jq -r '.next // empty' <<<"$page")"
    url="$next"
  done

  mv "$tmp_file" "$target_file"
  cat "$target_file"
}

liked_tracks_json() {
  if fetch_all_pages "https://api.spotify.com/v1/me/tracks?limit=50" "user-liked-tracks" "$LIBRARY_CACHE_TTL"; then
    return 0
  fi

  if [ -f "$SPOTIFY_SAVED_TRACKS_CACHE_FILE" ]; then
    cat "$SPOTIFY_SAVED_TRACKS_CACHE_FILE"
    return 0
  fi

  return 1
}

liked_tracks_source_file() {
  local api_cache_file

  api_cache_file="$(cache_file_for "user-liked-tracks")"
  if [ -f "$api_cache_file" ]; then
    printf '%s\n' "$api_cache_file"
    return 0
  fi

  [ -f "$SPOTIFY_SAVED_TRACKS_CACHE_FILE" ] || return 1
  printf '%s\n' "$SPOTIFY_SAVED_TRACKS_CACHE_FILE"
}

liked_tracks_listing_cache_file() {
  local source_file="$1"
  local order="$2"
  local source_stamp

  source_stamp="$(stat -c '%y:%s' "$source_file")"
  cache_file_for "liked-list:v1:$order:$source_file:$source_stamp"
}

build_liked_tracks_listing_cache() {
  local source_file="$1"
  local asc_cache_file desc_cache_file tmp_asc_file tmp_desc_file line_count index
  local -a asc_lines=()

  asc_cache_file="$(liked_tracks_listing_cache_file "$source_file" asc)"
  desc_cache_file="$(liked_tracks_listing_cache_file "$source_file" desc)"

  if [ -f "$asc_cache_file" ] && [ -f "$desc_cache_file" ]; then
    return 0
  fi

  tmp_asc_file="$(mktemp)"
  tmp_desc_file="$(mktemp)"

  jq -r '
    def entries:
      if type == "array" then .
      elif has("items") then .items
      elif has("tracks") and (.tracks | type) == "array" then .tracks
      elif has("tracks") and (.tracks.items? != null) then .tracks.items
      elif type == "object" then [to_entries[] | .value]
      else []
      end;

    [
      entries[]
      | {
          added_at: (.added_at // .liked_at // .saved_at // ""),
          track: (.track // .)
        }
      | select(.track.id? != null)
    ]
    | sort_by(.added_at)
    | .[]
    | [
        (.track.id // ""),
        (.added_at[0:10] // ""),
        (.track.name // "?"),
        ((.track.artists // []) | map(.name // .) | join(", ")),
        (.track.album.name // .track.album // "?"),
        (
          ((.added_at[0:10] // "---- -- --") | tostring)
          + " | "
          + (.track.name // "?")
          + " - "
          + (((.track.artists // []) | map(.name // .) | join(", ")) // "?")
          + " | "
          + (.track.album.name // .track.album // "?")
        )
      ]
    | @tsv
  ' "$source_file" >"$tmp_asc_file" || {
    rm -f "$tmp_asc_file" "$tmp_desc_file"
    return 1
  }

  mapfile -t asc_lines <"$tmp_asc_file"
  line_count="${#asc_lines[@]}"
  for ((index = line_count - 1; index >= 0; index--)); do
    printf '%s\n' "${asc_lines[$index]}"
  done >"$tmp_desc_file"

  mv "$tmp_asc_file" "$asc_cache_file"
  mv "$tmp_desc_file" "$desc_cache_file"
}

user_playlists_json() {
  if fetch_all_pages "https://api.spotify.com/v1/me/playlists?limit=50" "user-playlists" "$LIBRARY_CACHE_TTL"; then
    return 0
  fi

  if [ -f "$SPOTIFY_PLAYLISTS_CACHE_FILE" ]; then
    cat "$SPOTIFY_PLAYLISTS_CACHE_FILE"
    return 0
  fi

  return 1
}

playlist_json() {
  local playlist_id="$1"
  fetch_all_pages "https://api.spotify.com/v1/playlists/$playlist_id/tracks?limit=100" "playlist:$playlist_id" "$LIBRARY_CACHE_TTL"
}

search_json() {
  local query="$1"
  local encoded_query

  encoded_query="$(jq -rn --arg q "$query" '$q|@uri')"
  api_get_json "https://api.spotify.com/v1/search?q=$encoded_query&type=track,playlist&limit=20" "search:$query" "$PLAYBACK_CACHE_TTL"
}

clear_cache() {
  rm -rf "$CACHE_DIR"
}

print_help() {
  cat <<'EOF'
Uso:
  spotify-fzf.bash
  spotify-fzf.bash [consulta_inicial]
  spotify-fzf.bash --status
  spotify-fzf.bash --clear-cache
  spotify-fzf.bash --help

Descripcion:
  Selector interactivo para spotify_player con fzf. Permite:
  - Entrar primero a tus canciones con Me gusta ordenadas por liked_at
  - Navegar playlists y reproducir canciones dentro de ellas
  - Buscar tracks y playlists
  - Ver el estado actual y controlar playback desde cualquier vista

Requisitos:
  - spotify_player
  - fzf
  - jq
  - curl

Atajos dentro de fzf:
  - Ctrl-O: alternar orden en liked songs
  - Ctrl-Y: reproducir playlist completa o liked songs
  - Ctrl-Space: play/pause
  - Ctrl-N: siguiente cancion
  - Ctrl-P: cancion anterior
  - Ctrl-L: like a la cancion actual
  - Ctrl-R: refrescar datos y estado
EOF
}

playback_summary() {
  local playback error_message client_state auth_url

  if ! playback="$(playback_json 2>/dev/null)"; then
    error_message="$(last_error_message 2>/dev/null || true)"
    if spotify_client_running; then
      client_state="detectado"
    else
      client_state="no detectado"
    fi
    cat <<'EOF'
spotify
-------
EOF
    if spotify_auth_running; then
      printf '%s\n' "reautenticacion: en curso"
      auth_url="$(spotify_auth_url || true)"
      if [ -n "$auth_url" ]; then
        printf '%s\n' "login: abre o completa la URL ya lanzada en el navegador"
      fi
    fi
    if [ -n "$error_message" ]; then
      printf '%s\n' "$error_message"
    else
      printf '%s\n' "No se pudo obtener el estado actual."
    fi
    printf 'cliente local: %s\n' "$client_state"
    printf '%s\n' "Si reproduces algo, el script abrira la pagina del track/playlist en Spotify Web."
    return 0
  fi

  jq -r '
    def artists(v):
      if v == null then "?"
      elif (v | type) == "array" then (v | map(.name // .) | join(", "))
      else (v | tostring)
      end;

    . as $p
    | ($p.item // $p.track // {}) as $track
    | ($p.device // {}) as $device
    | [
        "spotify",
        "-------",
        "estado: " + (if ($p.is_playing // false) then "reproduciendo" else "pausado" end),
        "tema: " + (($track.name // "nada sonando")),
        "artista: " + artists($track.artists),
        "album: " + ($track.album.name // $track.album // "?"),
        "dispositivo: " + ($device.name // "?"),
        "volumen: " + ((($device.volume_percent // "?") | tostring) + "%"),
        "shuffle: " + ((($p.shuffle_state // false) | tostring)),
        "repeat: " + (($p.repeat_state // "off") | tostring),
        "",
        "Ctrl-Space play/pause | Ctrl-N next | Ctrl-P previous | Ctrl-L like | Ctrl-R refresh"
      ]
      | .[]
  ' <<<"$playback"
}

list_main_menu() {
  cat <<'EOF'
liked-asc	Mis canciones favoritas | antiguas -> recientes
liked-desc	Mis canciones favoritas | recientes -> antiguas
playlists	Mis playlists
search	Buscar en Spotify
refresh	Refrescar cache y estado
exit	Salir
EOF
}

list_liked_tracks() {
  local order="${1:-asc}"
  local source_file output_cache_file
  if [ "$order" != "desc" ]; then
    order="asc"
  fi

  liked_tracks_json >/dev/null 2>&1 || {
    print_error_row "liked" "No se pudieron cargar tus canciones ahora mismo"
    return 0
  }

  source_file="$(liked_tracks_source_file)" || {
    print_error_row "liked" "No se pudieron cargar tus canciones ahora mismo"
    return 0
  }

  build_liked_tracks_listing_cache "$source_file" || {
    print_error_row "liked" "No se pudieron cargar tus canciones ahora mismo"
    return 0
  }

  output_cache_file="$(liked_tracks_listing_cache_file "$source_file" "$order")"
  cat "$output_cache_file"
}

list_user_playlists() {
  user_playlists_json |
    jq -r '
      def owner_name(v):
        if v == null then "?"
        elif (v | type) == "array" then (v[0] // "?")
        else (v.display_name // v.id // "?")
        end;

      .[]
      | (.Playlist // .) as $p
      | select($p.id? != null)
      | [
          ($p.id // ""),
          (owner_name($p.owner)),
          (($p.tracks.total // $p.tracks_count // 0) | tostring),
          ($p.name // "?"),
          (
            ($p.name // "?")
            + " | owner: "
            + (owner_name($p.owner))
            + " | tracks: "
            + (($p.tracks.total // $p.tracks_count // 0) | tostring)
          )
        ]
      | @tsv
    ' || print_error_row "playlists" "No se pudieron cargar tus playlists ahora mismo"
}

list_playlist_tracks() {
  local playlist_id="$1"

  playlist_json "$playlist_id" |
    jq -r '
      .[]
      | {
          added_at: (.added_at // ""),
          track: (.track // .)
        }
      | select(.track.id? != null)
      | [
          (.track.id // ""),
          (.added_at[0:10] // ""),
          (.track.name // "?"),
          ((.track.artists // []) | map(.name // .) | join(", ")),
          (.track.album.name // .track.album // "?"),
          (
            (.track.name // "?")
            + " - "
            + (((.track.artists // []) | map(.name // .) | join(", ")) // "?")
            + " | "
            + (.track.album.name // .track.album // "?")
          )
        ]
      | @tsv
    ' || print_error_row "playlist" "No se pudieron cargar las canciones de la playlist ahora mismo"
}

list_search_results() {
  local query="$1"

  [ -n "$(trim "$query")" ] || exit 0

  search_json "$query" |
    jq -r '
      (
        (.tracks.items // .tracks // [])[]?
        | [
            "track",
            (.id // ""),
            (.name // "?"),
            ((.artists // []) | map(.name // .) | join(", ")),
            (.album.name // .album // "?"),
            (
              "track | "
              + (.name // "?")
              + " - "
              + (((.artists // []) | map(.name // .) | join(", ")) // "?")
              + " | "
              + (.album.name // .album // "?")
            )
          ]
      ),
      (
        (.playlists.items // .playlists // [])[]?
        | [
            "playlist",
            (.id // ""),
            (.name // "?"),
            (.owner.display_name // .owner.id // "?"),
            ((.tracks.total // .tracks_count // 0) | tostring),
            (
              "playlist | "
              + (.name // "?")
              + " | owner: "
              + (.owner.display_name // .owner.id // "?")
              + " | tracks: "
              + ((.tracks.total // .tracks_count // 0) | tostring)
            )
          ]
      )
      | @tsv
    ' || print_error_row "search" "No se pudo completar la busqueda ahora mismo"
}

preview_track() {
  local track_id="$1"
  local added_at="${2:-}"
  local title="${3:-}"
  local artists="${4:-}"
  local album="${5:-}"

  playback_summary
  printf '\nseleccion\n'
  printf -- '---------\n'
  printf 'id: %s\n' "$track_id"
  [ -n "$added_at" ] && printf 'liked/added: %s\n' "$added_at"
  printf 'tema: %s\n' "$title"
  printf 'artista: %s\n' "$artists"
  printf 'album: %s\n' "$album"
}

preview_playlist() {
  local playlist_id="$1"
  local owner="${2:-}"
  local tracks_total="${3:-}"
  local name="${4:-}"

  playback_summary
  printf '\nseleccion\n'
  printf -- '---------\n'
  printf 'playlist: %s\n' "$name"
  printf 'owner: %s\n' "$owner"
  printf 'tracks: %s\n' "$tracks_total"
  printf 'id: %s\n' "$playlist_id"
  printf '\nEnter abre canciones | Ctrl-Y reproduce la playlist\n'
}

preview_search_item() {
  local kind="$1"
  local item_id="$2"
  local name="${3:-}"
  local meta_one="${4:-}"
  local meta_two="${5:-}"

  playback_summary
  printf '\nseleccion\n'
  printf -- '---------\n'
  printf 'tipo: %s\n' "$kind"
  printf 'nombre: %s\n' "$name"
  printf 'meta: %s\n' "$meta_one"
  printf 'extra: %s\n' "$meta_two"
  printf 'id: %s\n' "$item_id"
  if [ "$kind" = "playlist" ]; then
    printf '\nEnter abre canciones | Ctrl-Y reproduce la playlist\n'
  fi
}

run_playback_action() {
  local action="$1"
  local device_id track_id

  case "$action" in
  play-pause)
    if playback_json 2>/dev/null | jq -e '.is_playing == true' >/dev/null 2>&1; then
      device_id="$(ensure_playback_device)" || {
        print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
        return 1
      }
      api_put_json "https://api.spotify.com/v1/me/player/pause?device_id=$device_id" || {
        print_last_error_or "No se pudo pausar la reproduccion." >&2
        return 1
      }
    else
      device_id="$(ensure_playback_device)" || {
        print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
        return 1
      }
      api_put_json "https://api.spotify.com/v1/me/player/play?device_id=$device_id" '{}' || {
        print_last_error_or "No se pudo reanudar la reproduccion." >&2
        return 1
      }
    fi
    ;;
  next)
    device_id="$(ensure_playback_device)" || {
      print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
      return 1
    }
    api_post "https://api.spotify.com/v1/me/player/next?device_id=$device_id" || {
      print_last_error_or "No se pudo avanzar a la siguiente cancion." >&2
      return 1
    }
    ;;
  previous)
    device_id="$(ensure_playback_device)" || {
      print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
      return 1
    }
    api_post "https://api.spotify.com/v1/me/player/previous?device_id=$device_id" || {
      print_last_error_or "No se pudo volver a la cancion anterior." >&2
      return 1
    }
    ;;
  like)
    clear_playback_cache
    track_id="$(current_track_id)"
    if [ -z "$track_id" ]; then
      echo "No hay una cancion actual para guardar en Me gusta." >&2
      return 1
    fi
    api_put_json "https://api.spotify.com/v1/me/tracks" "$(jq -cn --arg id "$track_id" '{ids: [$id]}')" || {
      print_last_error_or "No se pudo guardar la cancion actual en Me gusta." >&2
      return 1
    }
    ;;
  *)
    echo "Error: accion de playback no soportada: $action" >&2
    exit 1
    ;;
  esac

  clear_playback_cache
}

play_track() {
  local track_id="$1"
  local device_id body_json

  device_id="$(ensure_playback_device)" || {
    if open_spotify_target track "$track_id"; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
    return 1
  }
  body_json="$(jq -cn --arg uri "spotify:track:$track_id" '{uris: [$uri]}')"
  api_put_json "https://api.spotify.com/v1/me/player/play?device_id=$device_id" "$body_json" || {
    if open_spotify_target track "$track_id"; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se pudo iniciar la reproduccion del track." >&2
    return 1
  }
  clear_playback_cache
}

play_liked() {
  local device_id body_json

  device_id="$(ensure_playback_device)" || {
    if open_spotify_target liked; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
    return 1
  }
  body_json="$(
    liked_tracks_json |
      jq -c '
        [ .[] | (.track // .) | select(.id? != null) | "spotify:track:" + .id ]
        | if length > 200 then .[0:200] else . end
        | {uris: .}
      '
  )" || {
    echo "No se pudieron preparar tus canciones favoritas." >&2
    return 1
  }
  api_put_json "https://api.spotify.com/v1/me/player/play?device_id=$device_id" "$body_json" || {
    if open_spotify_target liked; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se pudo iniciar la reproduccion de liked songs." >&2
    return 1
  }
  clear_playback_cache
}

play_playlist() {
  local playlist_id="$1"
  local device_id body_json

  device_id="$(ensure_playback_device)" || {
    if open_spotify_target playlist "$playlist_id"; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se encontro un dispositivo activo de Spotify." >&2
    return 1
  }
  body_json="$(jq -cn --arg uri "spotify:playlist:$playlist_id" '{context_uri: $uri}')"
  api_put_json "https://api.spotify.com/v1/me/player/play?device_id=$device_id" "$body_json" || {
    if open_spotify_target playlist "$playlist_id"; then
      clear_last_error
      return 0
    fi
    print_last_error_or "No se pudo iniciar la reproduccion de la playlist." >&2
    return 1
  }
  clear_playback_cache
}

fzf_common_binds() {
  local reload_cmd="$1"

  cat <<EOF
ctrl-space:execute-silent($SCRIPT_PATH --playback play-pause)+reload($reload_cmd || true),ctrl-n:execute-silent($SCRIPT_PATH --playback next)+reload($reload_cmd || true),ctrl-p:execute-silent($SCRIPT_PATH --playback previous)+reload($reload_cmd || true),ctrl-l:execute-silent($SCRIPT_PATH --playback like)+reload($reload_cmd || true),ctrl-r:execute-silent($SCRIPT_PATH --clear-cache)+reload($reload_cmd || true)
EOF
}

browse_liked_tracks() {
  local order="$1"
  local key line track_id bind_common

  bind_common="$(fzf_common_binds "$SCRIPT_PATH --list-liked $order")"

  while true; do
    mapfile -t selected < <(
      "$SCRIPT_PATH" --list-liked "$order" |
        fzf \
          --ansi \
          --layout=reverse \
          --height=90% \
          --border=rounded \
          --delimiter=$'\t' \
          --with-nth=6 \
          --nth=6 \
          --prompt='liked > ' \
          --header="Enter: reproducir track | Ctrl-O: cambiar orden ($order) | Ctrl-Y: reproducir liked | Esc: volver" \
          --preview "$SCRIPT_PATH --preview-track {1} {2} {3} {4} {5}" \
          --preview-window=up:45%:wrap \
          --expect=enter,ctrl-o,ctrl-y \
          --bind "$bind_common"
    ) || return 0

    key="${selected[0]:-}"
    line="${selected[1]:-}"
    [ -n "$line" ] || return 0
    track_id="$(printf '%s\n' "$line" | cut -f1)"

    case "$key" in
    ctrl-o)
      if [ "$order" = "asc" ]; then
        order="desc"
      else
        order="asc"
      fi
      ;;
    ctrl-y)
      run_interactive_action play_liked
      ;;
    enter)
      if [ "$track_id" != "__error__" ] && [ -n "$track_id" ]; then
        run_interactive_action play_track "$track_id"
      fi
      ;;
    *)
      return 0
      ;;
    esac
  done
}

browse_playlist_tracks() {
  local playlist_id="$1"
  local playlist_name="$2"
  local bind_common key line track_id

  bind_common="$(fzf_common_binds "$SCRIPT_PATH --list-playlist-tracks $playlist_id")"

  while true; do
    mapfile -t selected < <(
      "$SCRIPT_PATH" --list-playlist-tracks "$playlist_id" |
        fzf \
          --ansi \
          --layout=reverse \
          --height=90% \
          --border=rounded \
          --delimiter=$'\t' \
          --with-nth=6 \
          --nth=6 \
          --prompt='playlist tracks > ' \
          --header="Playlist: $playlist_name | Enter: reproducir track | Esc: volver" \
          --preview "$SCRIPT_PATH --preview-track {1} {2} {3} {4} {5}" \
          --preview-window=up:45%:wrap \
          --expect=enter \
          --bind "$bind_common"
    ) || return 0

    key="${selected[0]:-}"
    line="${selected[1]:-}"
    [ -n "$line" ] || return 0
    track_id="$(printf '%s\n' "$line" | cut -f1)"

    if [ "$key" = "enter" ]; then
      if [ "$track_id" != "__error__" ] && [ -n "$track_id" ]; then
        run_interactive_action play_track "$track_id"
      fi
    else
      return 0
    fi
  done
}

browse_playlists() {
  local bind_common key line playlist_id playlist_name

  bind_common="$(fzf_common_binds "$SCRIPT_PATH --list-playlists")"

  while true; do
    mapfile -t selected < <(
      "$SCRIPT_PATH" --list-playlists |
        fzf \
          --ansi \
          --layout=reverse \
          --height=90% \
          --border=rounded \
          --delimiter=$'\t' \
          --with-nth=5 \
          --nth=5 \
          --prompt='playlists > ' \
          --header='Enter: abrir playlist | Ctrl-Y: reproducir playlist | Esc: volver' \
          --preview "$SCRIPT_PATH --preview-playlist {1} {2} {3} {4}" \
          --preview-window=up:45%:wrap \
          --expect=enter,ctrl-y \
          --bind "$bind_common"
    ) || return 0

    key="${selected[0]:-}"
    line="${selected[1]:-}"
    [ -n "$line" ] || return 0

    playlist_id="$(printf '%s\n' "$line" | cut -f1)"
    playlist_name="$(printf '%s\n' "$line" | cut -f4)"
    [ "$playlist_id" = "__error__" ] && continue

    case "$key" in
    ctrl-y)
      if [ -n "$playlist_id" ]; then
        run_interactive_action play_playlist "$playlist_id"
      fi
      ;;
    enter)
      [ -n "$playlist_id" ] && browse_playlist_tracks "$playlist_id" "$playlist_name"
      ;;
    *)
      return 0
      ;;
    esac
  done
}

browse_search() {
  local initial_query="${1:-}"
  local bind_common key line kind item_id item_name

  bind_common="$(fzf_common_binds "$SCRIPT_PATH --list-search {q}")"

  while true; do
    mapfile -t selected < <(
      SPOTIFY_FZF_RELOAD_CMD="$SCRIPT_PATH --list-search {q}" \
        fzf \
          --ansi \
          --disabled \
          --layout=reverse \
          --height=90% \
          --border=rounded \
          --delimiter=$'\t' \
          --with-nth=6 \
          --nth=6 \
          --prompt='search > ' \
          --query="$initial_query" \
          --header='Escribe para buscar tracks/playlists | Enter: abrir/reproducir | Ctrl-Y: reproducir playlist o track' \
          --preview "$SCRIPT_PATH --preview-search {1} {2} {3} {4} {5}" \
          --preview-window=up:45%:wrap \
          --expect=enter,ctrl-y \
          --bind "start:reload:$SCRIPT_PATH --list-search {q} || true" \
          --bind "change:reload:sleep 0.20; $SCRIPT_PATH --list-search {q} || true" \
          --bind "$bind_common"
    ) || return 0

    key="${selected[0]:-}"
    line="${selected[1]:-}"
    [ -n "$line" ] || return 0

    kind="$(printf '%s\n' "$line" | cut -f1)"
    item_id="$(printf '%s\n' "$line" | cut -f2)"
    item_name="$(printf '%s\n' "$line" | cut -f3)"
    [ "$kind" = "__error__" ] && continue

    case "$kind:$key" in
    track:enter)
      if [ -n "$item_id" ]; then
        run_interactive_action play_track "$item_id"
      fi
      ;;
    playlist:enter)
      [ -n "$item_id" ] && browse_playlist_tracks "$item_id" "$item_name"
      ;;
    playlist:ctrl-y)
      if [ -n "$item_id" ]; then
        run_interactive_action play_playlist "$item_id"
      fi
      ;;
    *)
      if [ "$kind" = "track" ] && [ "$key" = "ctrl-y" ]; then
        if [ -n "$item_id" ]; then
          run_interactive_action play_track "$item_id"
        fi
      else
        return 0
      fi
      ;;
    esac

    initial_query=""
  done
}

main_menu() {
  local initial_query="${1:-}"
  local line action

  while true; do
    line="$(
      list_main_menu |
        fzf \
          --ansi \
          --layout=reverse \
          --height=70% \
          --border=rounded \
          --delimiter=$'\t' \
          --with-nth=2 \
          --prompt='spotify > ' \
          --header='Enter: abrir opcion | Esc: salir' \
          --preview "$SCRIPT_PATH --status" \
          --preview-window="$MAIN_MENU_PREVIEW_WINDOW"
    )" || return 0

    action="$(printf '%s\n' "$line" | cut -f1)"

    case "$action" in
    liked-asc)
      browse_liked_tracks "asc"
      ;;
    liked-desc)
      browse_liked_tracks "desc"
      ;;
    playlists)
      browse_playlists
      ;;
    search)
      browse_search "$initial_query"
      initial_query=""
      ;;
    refresh)
      clear_cache
      ;;
    exit)
      return 0
      ;;
    *)
      return 0
      ;;
    esac
  done
}

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  print_help
  exit 0
fi

if [ "${1:-}" = "--clear-cache" ]; then
  clear_cache
  exit 0
fi

if [ "${1:-}" = "--status" ]; then
  playback_summary
  exit 0
fi

if [ "${1:-}" = "--playback" ]; then
  run_playback_action "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--play-track" ]; then
  play_track "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--play-liked" ]; then
  play_liked
  exit 0
fi

if [ "${1:-}" = "--play-playlist" ]; then
  play_playlist "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--list-liked" ]; then
  list_liked_tracks "${2:-asc}"
  exit 0
fi

if [ "${1:-}" = "--list-playlists" ]; then
  list_user_playlists
  exit 0
fi

if [ "${1:-}" = "--list-playlist-tracks" ]; then
  list_playlist_tracks "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--list-search" ]; then
  list_search_results "${2:-}"
  exit 0
fi

if [ "${1:-}" = "--preview-track" ]; then
  preview_track "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}"
  exit 0
fi

if [ "${1:-}" = "--preview-playlist" ]; then
  preview_playlist "${2:-}" "${3:-}" "${4:-}" "${5:-}"
  exit 0
fi

if [ "${1:-}" = "--preview-search" ]; then
  preview_search_item "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}"
  exit 0
fi

require_cmd "$SPOTIFY_PLAYER_BIN"
require_cmd fzf
require_cmd jq
require_cmd curl
require_cmd sha1sum

if [ "$SPOTIFY_AUTO_AUTH" != "1" ] && spotify_auth_running; then
  if pid="$(cat "$(auth_pid_file)" 2>/dev/null)" && [ -n "$pid" ]; then
    kill "$pid" >/dev/null 2>&1 || true
    sleep 0.2
    kill -9 "$pid" >/dev/null 2>&1 || true
  fi
  rm -f "$(auth_pid_file)"
fi

main_menu "${*:-}"
