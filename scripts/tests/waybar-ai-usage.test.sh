#!/usr/bin/env bash
# claude-usage.py con un codexbar simulado: éxito, error, caché y concurrencia.
set -euo pipefail

script="$(cd "$(dirname "$0")/../.." && pwd)/waybar/.config/waybar/scripts/claude-usage.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/cache"
export XDG_CACHE_HOME="$tmp/cache" PATH="$tmp/bin:$PATH" STUB="$tmp"

cat >"$tmp/bin/codexbar" <<'EOF'
#!/usr/bin/env bash
echo "$3" >>"$STUB/calls"
cat "$STUB/$3.json"
grep -q '"error"' "$STUB/$3.json" && exit 1
exit 0
EOF
chmod +x "$tmp/bin/codexbar"

fail() { echo "FALLO: $1" >&2; exit 1; }
check() { jq -e "$2" >/dev/null <<<"$1" || fail "$2 en: $1"; }

future="$(date -u -d '+2 days' +%FT%TZ)"
past="$(date -u -d '-1 hour' +%FT%TZ)"
cat >"$tmp/claude.json" <<EOF
[{"provider":"claude","usage":{
  "primary":{"usedPercent":30,"windowMinutes":300,"resetsAt":"$past"},
  "secondary":{"usedPercent":50,"windowMinutes":10080,"resetsAt":"$future"},
  "tertiary":null,
  "extraRateWindows":[
    {"id":"a","title":"Opus & co","window":{"usedPercent":10,"windowMinutes":10080,"resetsAt":"$future"}},
    {"id":"b","title":"Oculto","usageKnown":false,"window":{"usedPercent":0}}]},
  "pace":{"secondary":{"willLastToReset":false,"etaSeconds":90000}}}]
EOF
echo '[{"provider":"codex","error":{"message":"sin <sesión>"}}]' >"$tmp/codex.json"

# Cinco barras en frío: una sola consulta por proveedor y misma salida.
for i in 1 2 3 4 5; do python3 "$script" >"$tmp/out.$i" & done
wait
[ "$(sort "$tmp/calls" | uniq -c | awk '{print $1 $2}' | xargs)" = "1claude 1codex" ] || fail "consultas duplicadas"
[ "$(cat "$tmp"/out.* | sort -u | wc -l)" = 1 ] || fail "salidas distintas"

out="$(cat "$tmp/out.1")"
check "$out" '.text | endswith(" 70%/–")'
check "$out" '.tooltip | contains("50% libre  ·  resetea en 1d 23h  ·  a este ritmo se agota en 1d ")'
check "$out" '.tooltip | contains("Opus &amp; co") and contains("sin &lt;sesión&gt;")'
check "$out" '.tooltip | contains("Oculto") | not'

# Claude falla: se conserva la ventana vigente, se descarta la ya reseteada y se ve el error.
echo '[{"provider":"claude","error":{"message":"sesión cerrada"}}]' >"$tmp/claude.json"
out="$(python3 "$script" --force)"
check "$out" '.text | endswith(" 50%/– ⏸")'
check "$out" '.tooltip | contains("sesión cerrada") and (contains("Sesión (5h)") | not)'

# Respuesta corrupta de ambos y sin caché.
rm -f "$tmp"/cache/*
echo 'basura' | tee "$tmp/claude.json" >"$tmp/codex.json"
check "$(python3 "$script" --force)" '.class == "error" and .percentage == 0'

echo "OK waybar-ai-usage"
