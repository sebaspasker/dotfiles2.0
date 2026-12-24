#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="${SCRIPT_DIR}/../organize-downloads-types.bash"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT
D="${TMP_DIR}/Descargas"

assert_exists() {
  if [ ! -e "$1" ]; then
    printf 'Fallo: no existe %s\n' "$1" >&2
    exit 1
  fi
}

assert_missing() {
  if [ -e "$1" ]; then
    printf 'Fallo: no debería existir %s\n' "$1" >&2
    exit 1
  fi
}

mkdir -p "$D/proyecto/sub" "$D/.carpeta-oculta"
for f in a.tar.gz b.TGZ c.tar.xz d.zip e.7z f.rar \
  g.png h.JPG i.jpeg j.mp4 k.mkv l.txt m.md n.py o.pdf p.mp3 \
  q.exe r.csv s.PDF sin_extension .oculto descarga.mp4.part chrome.crdownload; do
  printf 'x\n' > "$D/$f"
done
printf 'x\n' > "$D/proyecto/dentro.txt"

XDG_DOWNLOAD_DIR="$D" bash "$SCRIPT_PATH" >/dev/null

assert_exists "$D/compressed/tar/a.tar.gz"
assert_exists "$D/compressed/tar/b.TGZ"
assert_exists "$D/compressed/tar/c.tar.xz"
assert_exists "$D/compressed/zip/d.zip"
assert_exists "$D/compressed/other/e.7z"
assert_exists "$D/compressed/other/f.rar"
assert_exists "$D/imgs/png/g.png"
assert_exists "$D/imgs/jpg/h.JPG"
assert_exists "$D/imgs/jpeg/i.jpeg"
assert_exists "$D/videos/mp4/j.mp4"
assert_exists "$D/videos/mkv/k.mkv"
assert_exists "$D/code/txt/l.txt"
assert_exists "$D/code/md/m.md"
assert_exists "$D/code/py/n.py"
# Lo que no es comprimido/imagen/vídeo/audio/código va a Descargas/<extensión>/.
assert_exists "$D/pdf/o.pdf"
assert_exists "$D/pdf/s.PDF"
assert_exists "$D/audio/mp3/p.mp3"
assert_exists "$D/exe/q.exe"
assert_exists "$D/csv/r.csv"
assert_exists "$D/sin-extension/sin_extension"
assert_missing "$D/docs"
assert_missing "$D/others"

# Ocultos y descargas a medias no se tocan.
assert_exists "$D/.oculto"
assert_exists "$D/.carpeta-oculta"
assert_exists "$D/descarga.mp4.part"
assert_exists "$D/chrome.crdownload"

# Las carpetas del usuario van enteras a dirs/, sin ordenar su contenido.
assert_exists "$D/dirs/proyecto/dentro.txt"
assert_exists "$D/dirs/proyecto/sub"
assert_missing "$D/dirs/proyecto/code"
assert_missing "$D/proyecto"

# Idempotente: una segunda ejecución (siguiente inicio de sesión) no anida
# categorías ni mueve lo ya ordenado.
XDG_DOWNLOAD_DIR="$D" bash "$SCRIPT_PATH" >/dev/null
assert_missing "$D/compressed/compressed"
assert_missing "$D/imgs/png/imgs"
assert_exists "$D/imgs/png/g.png"
for owned in compressed imgs videos audio code pdf exe csv sin-extension; do
  assert_exists "$D/$owned"
  assert_missing "$D/dirs/$owned"
done
assert_missing "$D/dirs/dirs"

# Sin sobrescribir: un nombre repetido recibe sufijo.
printf 'nuevo\n' > "$D/g.png"
XDG_DOWNLOAD_DIR="$D" bash "$SCRIPT_PATH" >/dev/null
assert_exists "$D/imgs/png/g.png"
assert_exists "$D/imgs/png/g-1.png"

mkdir -p "$D/proyecto"
printf 'otra\n' > "$D/proyecto/otra.txt"
XDG_DOWNLOAD_DIR="$D" bash "$SCRIPT_PATH" >/dev/null
assert_exists "$D/dirs/proyecto/dentro.txt"
assert_exists "$D/dirs/proyecto-1/otra.txt"

printf 'ok\n'
