#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SCRIPT_PATH="$PROJECT_DIR/spotify-fzf.bash"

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

write_common_mocks() {
  local bin_dir="$1"

  cat >"$bin_dir/curl" <<'EOF'
#!/bin/bash
set -euo pipefail

output_file=""
headers_file=""
write_fmt=""
method="GET"
data=""
url=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    -o)
      output_file="$2"
      shift 2
      ;;
    -D)
      headers_file="$2"
      shift 2
      ;;
    -w)
      write_fmt="$2"
      shift 2
      ;;
    -X)
      method="$2"
      shift 2
      ;;
    --data|--data-urlencode)
      data="$2"
      shift 2
      ;;
    -H|-d)
      shift 2
      ;;
    -*)
      shift
      ;;
    *)
      url="$1"
      shift
      ;;
  esac
done

body='{}'
code='500'
: >"${output_file:-/dev/null}"
: >"${headers_file:-/dev/null}"

case "${MOCK_CURL_SCENARIO:-}" in
  revoked-token)
    if [[ "$url" == "https://accounts.spotify.com/api/token" ]]; then
      body='{"error":"invalid_grant","error_description":"Refresh token revoked"}'
      code='400'
    fi
    ;;
  autoplay-device)
    printf '%s\t%s\t%s\n' "$method" "$url" "$data" >>"$MOCK_LOG_FILE"
    if [[ "$url" == "https://api.spotify.com/v1/me/player/devices" ]]; then
      if [ -f "$MOCK_CLIENT_RUNNING_FILE" ]; then
        body='{"devices":[{"id":"device-123","is_active":false,"is_private_session":false,"is_restricted":false,"name":"Spotify","type":"Computer"}]}'
      else
        body='{"devices":[]}'
      fi
      code='200'
    elif [[ "$url" == "https://api.spotify.com/v1/me/player" ]]; then
      body='{}'
      code='204'
    elif [[ "$url" == "https://api.spotify.com/v1/me/player/play?device_id=device-123" ]]; then
      body='{}'
      code='204'
    else
      body='{}'
      code='200'
    fi
    ;;
  playlists-api-first)
    printf '%s\t%s\t%s\n' "$method" "$url" "$data" >>"$MOCK_LOG_FILE"
    if [[ "$url" == "https://api.spotify.com/v1/me/playlists?limit=50" ]]; then
      body='{"items":[{"id":"live-playlist","name":"Fresh Playlist","owner":{"display_name":"Tester"},"tracks":{"total":12}}],"next":null}'
      code='200'
    else
      body='{}'
      code='200'
    fi
    ;;
  like-fresh-track)
    printf '%s\t%s\t%s\n' "$method" "$url" "$data" >>"$MOCK_LOG_FILE"
    if [[ "$url" == "https://api.spotify.com/v1/me/player" ]]; then
      body='{"device":{"id":"device-123","name":"Web Player","volume_percent":55},"item":{"id":"fresh-track","name":"Fresh Song","artists":[{"name":"Fresh Artist"}],"album":{"name":"Fresh Album"}},"is_playing":true}'
      code='200'
    elif [[ "$url" == "https://api.spotify.com/v1/me/tracks" ]]; then
      body='{}'
      code='200'
    else
      body='{}'
      code='200'
    fi
    ;;
esac

printf '%s' "$body" >"${output_file:-/dev/null}"
if [ -n "$write_fmt" ]; then
  if [ "$write_fmt" = '%{http_code}' ]; then
    printf '%s' "$code"
  else
    printf '%s' "$write_fmt"
  fi
fi
EOF

  cat >"$bin_dir/playerctl" <<'EOF'
#!/bin/bash
exit 1
EOF

  cat >"$bin_dir/hyprctl" <<'EOF'
#!/bin/bash
printf '[]\n'
EOF

  cat >"$bin_dir/pgrep" <<'EOF'
#!/bin/bash
set -euo pipefail
if [ "${1:-}" = "-x" ] && [ "${2:-}" = "spotify" ] && [ -f "$MOCK_CLIENT_RUNNING_FILE" ]; then
  exit 0
fi
exit 1
EOF

  cat >"$bin_dir/spotify" <<'EOF'
#!/bin/bash
set -euo pipefail
printf 'spotify-launch\n' >>"$MOCK_LOG_FILE"
touch "$MOCK_CLIENT_RUNNING_FILE"
EOF

  cat >"$bin_dir/xdg-open" <<'EOF'
#!/bin/bash
set -euo pipefail
printf 'xdg-open\t%s\n' "${1:-}" >>"$MOCK_LOG_FILE"
if [ "${1:-}" = "https://open.spotify.com/" ]; then
  touch "$MOCK_CLIENT_RUNNING_FILE"
fi
exit 0
EOF
  cat >"$bin_dir/spotify_player" <<'EOF'
#!/bin/bash
exit 1
EOF

  cat >"$bin_dir/fzf" <<'EOF'
#!/bin/bash
exit 0
EOF

  chmod +x "$bin_dir"/curl "$bin_dir"/playerctl "$bin_dir"/hyprctl "$bin_dir"/pgrep "$bin_dir"/spotify "$bin_dir"/xdg-open "$bin_dir"/spotify_player "$bin_dir"/fzf
}

test_revoked_token_uses_cache_without_curl_noise() {
  local tmp_dir bin_dir output

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$tmp_dir/xdg-cache"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"expired","refresh_token":"refresh","expires_at":"2000-01-01T00:00:00Z"}
EOF

  cat >"$tmp_dir/cache/spotify-player/SavedTracks_cache.json" <<'EOF'
{"spotify:track:test-track":{"id":"test-track","name":"Mock Song","artists":[{"name":"Mock Artist"}],"album":{"name":"Mock Album"}}}
EOF

  output="$(
    PATH="$bin_dir:$PATH" \
      MOCK_CURL_SCENARIO="revoked-token" \
      MOCK_LOG_FILE="$tmp_dir/mock.log" \
      MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
      XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
      SPOTIFY_FZF_AUTO_AUTH=0 \
      SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
      SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
      SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
      SPOTIFY_SAVED_TRACKS_CACHE_FILE="$tmp_dir/cache/spotify-player/SavedTracks_cache.json" \
      "$SCRIPT_PATH" --list-liked asc 2>&1
  )"

  assert_contains "$output" "Mock Song" "La cache de liked songs no se uso cuando el refresh fallo"
  assert_not_contains "$output" "curl: (22)" "Se siguieron mostrando errores crudos de curl con token revocado"
}

test_play_track_launches_client_and_targets_device() {
  local tmp_dir bin_dir log_file

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  log_file="$tmp_dir/mock.log"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$tmp_dir/xdg-cache"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"valid-token","refresh_token":"refresh","expires_at":"2999-01-01T00:00:00Z"}
EOF

  PATH="$bin_dir:$PATH" \
    MOCK_CURL_SCENARIO="autoplay-device" \
    MOCK_LOG_FILE="$log_file" \
    MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
    XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
    SPOTIFY_FZF_AUTO_AUTH=0 \
    SPOTIFY_FZF_DEVICE_WAIT_SECONDS=2 \
    SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
    SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
    SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
    "$SCRIPT_PATH" --play-track track-123 >/dev/null 2>&1

  assert_contains "$(cat "$log_file")" $'xdg-open\thttps://open.spotify.com/' "El script no intento abrir Spotify Web cuando no habia cliente activo"
  assert_contains "$(cat "$log_file")" $'PUT\thttps://api.spotify.com/v1/me/player/play?device_id=device-123' "El script no envio la reproduccion al dispositivo detectado"
}

test_play_track_falls_back_to_direct_open_when_auth_is_broken() {
  local tmp_dir bin_dir log_file output

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  log_file="$tmp_dir/mock.log"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$tmp_dir/xdg-cache"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"expired","refresh_token":"refresh","expires_at":"2000-01-01T00:00:00Z"}
EOF

  output="$(
    PATH="$bin_dir:$PATH" \
      MOCK_CURL_SCENARIO="revoked-token" \
      MOCK_LOG_FILE="$log_file" \
      MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
      XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
      SPOTIFY_FZF_AUTO_AUTH=0 \
      SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
      SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
      SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
      "$SCRIPT_PATH" --play-track test-track 2>&1
  )"

  assert_contains "$(cat "$log_file")" $'xdg-open\thttps://open.spotify.com/track/test-track' "No se intento abrir la URL web directa de Spotify"
  assert_not_contains "$output" "No se encontro un dispositivo activo" "El fallback de apertura directa no deberia terminar como error de dispositivo"
}
test_list_playlists_prefers_live_api_over_stale_cache() {
  local tmp_dir bin_dir log_file output

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  log_file="$tmp_dir/mock.log"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$tmp_dir/xdg-cache"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"valid-token","refresh_token":"refresh","expires_at":"2999-01-01T00:00:00Z"}
EOF

  cat >"$tmp_dir/cache/spotify-player/Playlists_cache.json" <<'EOF'
[{"Playlist":{"id":"stale-playlist","name":"Stale Playlist","owner":{"display_name":"Old Owner"},"tracks":{"total":1}}}]
EOF

  output="$(
    PATH="$bin_dir:$PATH" \
      MOCK_CURL_SCENARIO="playlists-api-first" \
      MOCK_LOG_FILE="$log_file" \
      MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
      XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
      SPOTIFY_FZF_AUTO_AUTH=0 \
      SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
      SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
      SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
      SPOTIFY_PLAYLISTS_CACHE_FILE="$tmp_dir/cache/spotify-player/Playlists_cache.json" \
      "$SCRIPT_PATH" --list-playlists 2>&1
  )"

  assert_contains "$output" "Fresh Playlist" "La lista de playlists no uso la respuesta viva de la API"
  assert_not_contains "$output" "Stale Playlist" "La cache vieja de spotify-player siguio tapando la lista actual"
  assert_contains "$(cat "$log_file")" $'GET\thttps://api.spotify.com/v1/me/playlists?limit=50' "El script no intento refrescar playlists desde la API"
}

test_like_uses_fresh_track_when_cache_is_stale() {
  local tmp_dir bin_dir log_file cache_dir playback_cache_file

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  log_file="$tmp_dir/mock.log"
  cache_dir="$tmp_dir/xdg-cache/spotify-fzf"
  playback_cache_file="$cache_dir/$(printf 'playback' | sha1sum | awk '{print $1}').json"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$cache_dir"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"valid-token","refresh_token":"refresh","expires_at":"2999-01-01T00:00:00Z"}
EOF

  cat >"$playback_cache_file" <<'EOF'
{"device":{"id":"stale-device","name":"Stale Player","volume_percent":10},"item":{"id":"stale-track","name":"Stale Song","artists":[{"name":"Stale Artist"}],"album":{"name":"Stale Album"}},"is_playing":true}
EOF

  PATH="$bin_dir:$PATH" \
    MOCK_CURL_SCENARIO="like-fresh-track" \
    MOCK_LOG_FILE="$log_file" \
    MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
    XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
    SPOTIFY_FZF_AUTO_AUTH=0 \
    SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
    SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
    SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
    "$SCRIPT_PATH" --playback like >/dev/null 2>&1

  assert_contains "$(cat "$log_file")" '"ids":["fresh-track"]' "Ctrl-L no uso el track actual cuando habia cache de playback vieja"
  assert_not_contains "$(cat "$log_file")" 'stale-track' "Ctrl-L siguio usando el track cacheado en vez del actual"
}
test_liked_listing_reuses_cached_orders() {
  local tmp_dir bin_dir first_output second_output first_line

  tmp_dir="$(mktemp -d)"
  bin_dir="$tmp_dir/bin"
  mkdir -p "$bin_dir" "$tmp_dir/cache/spotify-player" "$tmp_dir/config/spotify-player" "$tmp_dir/xdg-cache"
  write_common_mocks "$bin_dir"

  cat >"$tmp_dir/config/spotify-player/app.toml" <<'EOF'
client_id = "test-client-id"
EOF

  cat >"$tmp_dir/cache/spotify-player/user_client_token.json" <<'EOF'
{"access_token":"expired","refresh_token":"refresh","expires_at":"2000-01-01T00:00:00Z"}
EOF

  cat >"$tmp_dir/cache/spotify-player/SavedTracks_cache.json" <<'EOF'
{"spotify:track:old-track":{"liked_at":"2024-01-01T00:00:00Z","id":"old-track","name":"Old Song","artists":[{"name":"Old Artist"}],"album":{"name":"Old Album"}},"spotify:track:new-track":{"liked_at":"2024-02-02T00:00:00Z","id":"new-track","name":"New Song","artists":[{"name":"New Artist"}],"album":{"name":"New Album"}}}
EOF

  first_output="$(
    PATH="$bin_dir:$PATH" \
      MOCK_CURL_SCENARIO="revoked-token" \
      MOCK_LOG_FILE="$tmp_dir/mock.log" \
      MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
      XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
      SPOTIFY_FZF_AUTO_AUTH=0 \
      SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
      SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
      SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
      SPOTIFY_SAVED_TRACKS_CACHE_FILE="$tmp_dir/cache/spotify-player/SavedTracks_cache.json" \
      "$SCRIPT_PATH" --list-liked asc 2>&1
  )"

  assert_contains "$first_output" "Old Song" "La primera carga de liked songs no devolvio el orden ascendente esperado"

  cat >"$bin_dir/jq" <<'EOF'
#!/bin/bash
exit 99
EOF
  chmod +x "$bin_dir/jq"

  second_output="$(
    PATH="$bin_dir:$PATH" \
      MOCK_CURL_SCENARIO="revoked-token" \
      MOCK_LOG_FILE="$tmp_dir/mock.log" \
      MOCK_CLIENT_RUNNING_FILE="$tmp_dir/client-running" \
      XDG_CACHE_HOME="$tmp_dir/xdg-cache" \
      SPOTIFY_FZF_AUTO_AUTH=0 \
      SPOTIFY_APP_CONFIG="$tmp_dir/config/spotify-player/app.toml" \
      SPOTIFY_PLAYER_CACHE_DIR="$tmp_dir/cache/spotify-player" \
      SPOTIFY_TOKEN_FILE="$tmp_dir/cache/spotify-player/user_client_token.json" \
      SPOTIFY_SAVED_TRACKS_CACHE_FILE="$tmp_dir/cache/spotify-player/SavedTracks_cache.json" \
      "$SCRIPT_PATH" --list-liked desc 2>&1
  )"

  first_line="${second_output%%$'\n'*}"
  [ "$first_line" = $'new-track\t2024-02-02\tNew Song\tNew Artist\tNew Album\t2024-02-02 | New Song - New Artist | New Album' ] || fail "La vista descendente no reutilizo la cache renderizada de liked songs"
}

test_revoked_token_uses_cache_without_curl_noise
test_play_track_launches_client_and_targets_device
test_play_track_falls_back_to_direct_open_when_auth_is_broken
test_list_playlists_prefers_live_api_over_stale_cache
test_like_uses_fresh_track_when_cache_is_stale
test_liked_listing_reuses_cached_orders

echo "spotify-fzf tests: OK"
