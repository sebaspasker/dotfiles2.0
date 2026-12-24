#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2"
  [[ "$haystack" == *"$needle"* ]] || fail "expected output to contain: $needle"
}

magick -size 2x2 xc:red "$TMP_DIR/sample.png"

[[ -x "$PROJECT_DIR/lf/preview.sh" ]] || fail "lf/preview.sh must exist and be executable"
preview_output="$($PROJECT_DIR/lf/preview.sh "$TMP_DIR/sample.png" 20 10)"
[[ -n "$preview_output" ]] || fail "lf preview output is empty"

imgs_output="$($PROJECT_DIR/scripts/ls-imgs.bash "$TMP_DIR")"
assert_contains "$imgs_output" "1 image(s)"
assert_contains "$imgs_output" "sample"
assert_contains "$imgs_output" ".png"

echo "lf image tools tests: OK"
