#!/usr/bin/env bash
set -euo pipefail

json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
}

emit() {
  local text="$1"
  local tooltip="${2:-}"
  local class_name="${3:-}"

  printf '{"text":%s,"tooltip":%s,"class":%s}\n' \
    "$(printf '%s' "$text" | json_escape)" \
    "$(printf '%s' "$tooltip" | json_escape)" \
    "$(printf '%s' "$class_name" | json_escape)"
}

list_players() {
  playerctl -l 2>/dev/null || true
}

player_status() {
  local player="$1"
  playerctl -p "$player" status 2>/dev/null || true
}

player_meta() {
  local player="$1"
  local key="$2"
  playerctl -p "$player" metadata "$key" 2>/dev/null || true
}

trim() {
  sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

truncate_text() {
  local text="$1"
  local limit="${2:-30}"

  TEXT_TO_TRUNCATE="$text" python3 -c '
import os
import sys

limit = int(sys.argv[1])
text = os.environ.get("TEXT_TO_TRUNCATE", "").strip()

if len(text) <= limit:
    print(text, end="")
elif limit <= 1:
    print(text[:limit], end="")
else:
    print(text[:limit - 1].rstrip() + "…", end="")
' "$limit"
}

prettify_player_name() {
  local player="$1"
  local lower base
  lower="$(printf '%s' "$player" | tr '[:upper:]' '[:lower:]')"
  base="${lower%%.*}"

  case "$base" in
    spotify) printf 'Spotify' ;;
    firefox|firefox-esr) printf 'Firefox' ;;
    chromium) printf 'Chromium' ;;
    google-chrome|chrome) printf 'Chrome' ;;
    brave|brave-browser) printf 'Brave' ;;
    vlc) printf 'VLC' ;;
    mpv) printf 'mpv' ;;
    *)
      printf '%s' "$base" | python3 -c 'import sys; print(sys.stdin.read().strip().replace("-", " ").title())'
      ;;
  esac
}

source_from_context() {
  local player="$1"
  local url="$2"
  local title="$3"
  local lower_player lower_url lower_title
  lower_player="$(printf '%s' "$player" | tr '[:upper:]' '[:lower:]')"
  lower_url="$(printf '%s' "$url" | tr '[:upper:]' '[:lower:]')"
  lower_title="$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')"

  if [[ "$lower_player" == spotify* ]] || [[ "$lower_url" == *"spotify"* ]]; then
    printf 'Spotify'
  elif [[ "$lower_url" == *"youtube.com"* ]] || [[ "$lower_url" == *"youtu.be"* ]] || [[ "$lower_title" == *"youtube"* ]]; then
    printf 'YouTube'
  else
    prettify_player_name "$player"
  fi
}

pick_playing_player() {
  local player status

  while IFS= read -r player; do
    [[ -n "$player" ]] || continue
    status="$(player_status "$player")"
    if [[ "$status" == "Playing" ]]; then
      printf '%s\n' "$player"
      return 0
    fi
  done < <(list_players)
}

fallback_audio_info() {
  command -v pactl >/dev/null 2>&1 || return 0

  python3 <<'PY'
import json
import subprocess
import sys

commands = [
    ["pactl", "-f", "json", "list", "sink-inputs"],
    ["pactl", "--format=json", "list", "sink-inputs"],
]

def pick_stream(items):
    preferred = []
    others = []
    for item in items:
        state = str(item.get("state", "")).lower()
        if state != "running":
            continue
        props = item.get("properties") or {}
        app = props.get("application.name") or props.get("app.name") or ""
        media = props.get("media.name") or props.get("node.description") or ""
        title = props.get("application.process.binary") or props.get("application.icon_name") or ""
        record = {
            "app": app.strip(),
            "media": media.strip(),
            "extra": title.strip(),
        }
        app_lower = record["app"].lower()
        media_lower = record["media"].lower()
        if any(x in app_lower for x in ("firefox", "chrome", "chromium", "brave", "spotify", "vlc", "mpv")) or any(x in media_lower for x in ("youtube", "spotify")):
            preferred.append(record)
        else:
            others.append(record)
    return (preferred or others or [None])[0]

for cmd in commands:
    try:
        raw = subprocess.check_output(cmd, stderr=subprocess.DEVNULL, text=True)
        data = json.loads(raw)
    except Exception:
        continue
    stream = pick_stream(data if isinstance(data, list) else [])
    if not stream:
        sys.exit(0)
    print(json.dumps(stream, ensure_ascii=False))
    sys.exit(0)
PY
}

render_control() {
  local player status icon tooltip class_name
  player="$(pick_playing_player || true)"

  if [[ -z "$player" ]]; then
    emit "" "" "hidden"
    return 0
  fi

  status="$(player_status "$player")"
  if [[ "$status" == "Playing" ]]; then
    icon="󰏤"
    class_name="playing"
  else
    icon="󰐊"
    class_name="paused"
  fi

  tooltip="$(printf 'Click: pausa/reanuda\nScroll arriba: pista anterior\nScroll abajo: pista siguiente')"
  emit "$icon" "$tooltip" "$class_name group-mid"
}

render_transport() {
  local action="$1"
  local icon="$2"
  local side="$3"
  local tooltip="$4"
  local player
  player="$(pick_playing_player || true)"

  if [[ -z "$player" ]]; then
    emit "" "" "hidden"
    return 0
  fi

  emit "$icon" "$tooltip" "transport ${action} ${side}"
}

render_media_info() {
  local player title artist album url source text tooltip fallback_json fallback_source fallback_media fallback_extra
  player="$(pick_playing_player || true)"

  if [[ -n "$player" ]]; then
    title="$(player_meta "$player" xesam:title | trim)"
    artist="$(player_meta "$player" xesam:artist | paste -sd ', ' - | trim)"
    album="$(player_meta "$player" xesam:album | trim)"
    url="$(player_meta "$player" xesam:url | trim)"
    source="$(source_from_context "$player" "$url" "$title")"

    if [[ "$source" == "Spotify" && -n "$artist" && -n "$title" ]]; then
      text="${artist} - ${title}"
      tooltip="Spotify\n${artist} - ${title}"
    elif [[ "$source" == "YouTube" && -n "$title" ]]; then
      text="$title"
      tooltip="YouTube\n${title}"
    elif [[ -n "$artist" && -n "$title" && "$artist" != "$source" ]]; then
      text="${artist} - ${title}"
      tooltip="${source}\n${artist} - ${title}"
    elif [[ -n "$title" ]]; then
      text="$title"
      tooltip="${source}\n${title}"
    else
      text="${source} sonando"
      tooltip="$text"
    fi

    if [[ -n "$album" ]]; then
      tooltip="${tooltip}\nÁlbum: ${album}"
    fi

    emit "$(truncate_text "$text" 30)" "$tooltip" "media-info playing group-end"
    return 0
  fi

  fallback_json="$(fallback_audio_info || true)"
  if [[ -z "$fallback_json" ]]; then
    emit "" "" "hidden"
    return 0
  fi

  fallback_source="$(printf '%s' "$fallback_json" | python3 -c 'import json,sys; data=json.load(sys.stdin); print((data.get("app") or "Audio").strip())')"
  fallback_media="$(printf '%s' "$fallback_json" | python3 -c 'import json,sys; data=json.load(sys.stdin); print((data.get("media") or "").strip())')"
  fallback_extra="$(printf '%s' "$fallback_json" | python3 -c 'import json,sys; data=json.load(sys.stdin); print((data.get("extra") or "").strip())')"

  case "$(printf '%s %s' "$fallback_source" "$fallback_media" | tr '[:upper:]' '[:lower:]')" in
    *spotify*) fallback_source="Spotify" ;;
    *youtube*) fallback_source="YouTube" ;;
  esac

  if [[ -n "$fallback_media" && "$fallback_media" != "$fallback_source" ]]; then
    text="$fallback_media"
  else
    text="${fallback_source} sonando"
  fi

  tooltip="${fallback_source}\n${fallback_media:-$text}"
  if [[ -n "$fallback_extra" ]]; then
    tooltip="${tooltip}\nProceso: ${fallback_extra}"
  fi

  emit "$(truncate_text "$text" 30)" "$tooltip" "media-info fallback group-end"
}

control_player() {
  local action="$1"
  local player
  player="$(pick_playing_player || true)"
  [[ -n "$player" ]] || exit 0
  playerctl -p "$player" "$action" >/dev/null 2>&1 || true
}

main() {
  local mode="${1:-control}"
  case "$mode" in
    control)
      render_control
      ;;
    previous-icon)
      render_transport previous "󰒮" "group-start" "Pista anterior"
      ;;
    next-icon)
      render_transport next "󰒭" "group-mid" "Pista siguiente"
      ;;
    info)
      render_media_info
      ;;
    play-pause|next|previous)
      control_player "$mode"
      ;;
    *)
      echo "Uso: $0 {control|previous-icon|next-icon|info|play-pause|next|previous}" >&2
      exit 1
      ;;
  esac
}

main "$@"
