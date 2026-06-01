#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
SCRIPT_PATH="${REPO_ROOT}/organize-downloads-types.bash"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

assert_exists() {
  local path="$1"

  if [ ! -e "$path" ]; then
    printf 'Fallo: no existe %s\n' "$path" >&2
    exit 1
  fi
}

mkdir -p "${TMP_DIR}/Descargas/proyecto-a" "${TMP_DIR}/Descargas/proyecto-b"

printf 'archive\n' >"${TMP_DIR}/Descargas/discord.tar.gz"
printf 'html\n' >"${TMP_DIR}/Descargas/index.html"
printf 'mystery\n' >"${TMP_DIR}/Descargas/thing.unknown"

printf 'hola\n' >"${TMP_DIR}/Descargas/proyecto-a/notas.txt"
printf 'binary\n' >"${TMP_DIR}/Descargas/proyecto-a/archivo.zip"
printf '#!/bin/bash\n' >"${TMP_DIR}/Descargas/proyecto-a/script.sh"
printf '???\n' >"${TMP_DIR}/Descargas/proyecto-a/datos.weird"
mkdir -p "${TMP_DIR}/Descargas/proyecto-a/fotos"

printf 'paper\n' >"${TMP_DIR}/Descargas/proyecto-b/manual.pdf"
printf 'img\n' >"${TMP_DIR}/Descargas/proyecto-b/cover.png"
printf 'sheet\n' >"${TMP_DIR}/Descargas/proyecto-b/table.csv"
mkdir -p "${TMP_DIR}/Descargas/proyecto-b/misc"

XDG_DOWNLOAD_DIR="${TMP_DIR}/Descargas" bash "${SCRIPT_PATH}"

assert_exists "${TMP_DIR}/Descargas/compressed/discord.tar.gz"
assert_exists "${TMP_DIR}/Descargas/code/index.html"
assert_exists "${TMP_DIR}/Descargas/others/thing.unknown"
assert_exists "${TMP_DIR}/Descargas/proyecto-a"
assert_exists "${TMP_DIR}/Descargas/proyecto-b"

assert_exists "${TMP_DIR}/Descargas/proyecto-a/txt/notas.txt"
assert_exists "${TMP_DIR}/Descargas/proyecto-a/compressed/archivo.zip"
assert_exists "${TMP_DIR}/Descargas/proyecto-a/code/script.sh"
assert_exists "${TMP_DIR}/Descargas/proyecto-a/others/datos.weird"
assert_exists "${TMP_DIR}/Descargas/proyecto-a/folders/fotos"

assert_exists "${TMP_DIR}/Descargas/proyecto-b/pdf/manual.pdf"
assert_exists "${TMP_DIR}/Descargas/proyecto-b/images/cover.png"
assert_exists "${TMP_DIR}/Descargas/proyecto-b/documents/table.csv"
assert_exists "${TMP_DIR}/Descargas/proyecto-b/folders/misc"

printf 'ok\n'
