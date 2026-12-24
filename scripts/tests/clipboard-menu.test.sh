#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/../clipboard-menu"

if [ ! -x "$SCRIPT_PATH" ]; then
  printf 'Fallo esperado: falta %s\n' "$SCRIPT_PATH" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
mkdir -p "$TMP_DIR/bin"

cat > "$TMP_DIR/bin/cliphist" <<'EOF'
#!/bin/bash
if [ "$1" = list ]; then
  printf '1\tprimero\n2\tsegundo\n'
elif [ "$1" = decode ]; then
  read -r selection
  printf 'decodificado:%s' "$selection"
fi
EOF
cat > "$TMP_DIR/bin/fuzzel" <<'EOF'
#!/bin/bash
cat >/dev/null
[ "${CANCEL:-0}" = 1 ] || printf '2\tsegundo\n'
EOF
cat > "$TMP_DIR/bin/wl-copy" <<'EOF'
#!/bin/bash
cat > "$COPY_LOG"
EOF
chmod +x "$TMP_DIR/bin/cliphist" "$TMP_DIR/bin/fuzzel" "$TMP_DIR/bin/wl-copy"

PATH="$TMP_DIR/bin:/usr/bin" COPY_LOG="$TMP_DIR/copied" "$SCRIPT_PATH"
test "$(cat "$TMP_DIR/copied")" = $'decodificado:2\tsegundo'

rm -f "$TMP_DIR/copied"
PATH="$TMP_DIR/bin:/usr/bin" COPY_LOG="$TMP_DIR/copied" CANCEL=1 "$SCRIPT_PATH"
test ! -e "$TMP_DIR/copied"

printf 'ok\n'
