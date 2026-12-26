#!/bin/bash
# Behavior test for hyprland/.config/hypr/monitors.lua: per-profile monitor layouts and active-profile lookup.
set -euo pipefail

MODULE_DIR="$(cd "$(dirname "$0")/../.." && pwd)/hyprland/.config/hypr"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

XDG_RUNTIME_DIR="$tmp" lua - "$MODULE_DIR" "$tmp" <<'EOF'
local dir, tmp = arg[1], arg[2]
package.path = dir .. "/?.lua;" .. package.path
local applied
hl = { monitor = function(spec) applied[spec.output] = spec end }
local monitors = require("monitors")
local benq = "desc:BNQ BenQ GL2580 73K03865SL0"
local function check(ok, msg) if not ok then io.stderr:write("FALLO: " .. msg .. "\n"); os.exit(1) end end
local function apply(profile) applied = {}; monitors.apply(profile); return applied end

local p = apply("portable")
check(p["eDP-2"].disabled == false and p["eDP-2"].position == "0x0", "portátil: eDP encendido en 0x0")
check(p["HDMI-A-1"].disabled == true and p[benq].disabled == true, "portátil: HDMI y BenQ apagados")

local g = apply("gaming")
check(g[benq].disabled == false and g[benq].transform == 3 and g[benq].position == "2560x-480", "juego: BenQ vertical encendido")
check(g["HDMI-A-1"].disabled == false and g["HDMI-A-1"].vrr == 3, "juego: HDMI encendido con VRR")
check(g["eDP-2"].disabled == false and g["eDP-2"].position == "3640x0" and g["eDP-2"].vrr == 3, "juego: eDP a la derecha del BenQ con VRR")

local d = apply("desktop")
for _, output in ipairs({ "HDMI-A-1", benq, "eDP-2" }) do
  check(d[output].disabled == false, "escritorio: " .. output .. " encendido")
end
check(d[benq].transform == 3 and d[benq].position == "2560x-480", "escritorio: BenQ vertical")
check(d["eDP-2"].position == "3640x0", "escritorio: eDP a la derecha")

-- active() sigue el estado que escribe desktop-profile; sin estado o con basura, escritorio.
check(monitors.active() == "desktop", "sin estado debe ser escritorio")
local f = io.open(tmp .. "/desktop-profile", "w"); f:write("gaming\n"); f:close()
check(monitors.active() == "gaming", "debe leer gaming del estado")
f = io.open(tmp .. "/desktop-profile", "w"); f:write("basura\n"); f:close()
check(monitors.active() == "desktop", "un estado desconocido debe ser escritorio")
EOF
echo "OK hypr-monitors"
