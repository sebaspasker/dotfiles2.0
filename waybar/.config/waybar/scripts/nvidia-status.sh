#!/usr/bin/env bash

set -euo pipefail

mode="${1:-gpu}"
idle_vram_threshold_mb="${WAYBAR_NVIDIA_IDLE_VRAM_THRESHOLD_MB:-256}"

json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
}

emit() {
  local text="$1"
  local tooltip="$2"
  local class_name="$3"
  printf '{"text":%s,"tooltip":%s,"class":"%s"}\n' \
    "$(printf '%s' "$text" | json_escape)" \
    "$(printf '%s' "$tooltip" | json_escape)" \
    "$class_name"
}

emit_hidden() {
  emit "" "" "hidden"
}

proc_gpu_info() {
  local info_file
  info_file="$(find /proc/driver/nvidia/gpus -maxdepth 2 -name information 2>/dev/null | head -n1 || true)"
  [ -n "$info_file" ] || return 1
  cat "$info_file"
}

proc_gpu_name() {
  proc_gpu_info | sed -n 's/^Model:[[:space:]]*NVIDIA //p' | head -n1
}

if ! command -v nvidia-smi >/dev/null 2>&1; then
  name="$(proc_gpu_name || true)"
  [ -n "$name" ] || name="NVIDIA"
  case "$mode" in
    gpu) emit "󰢮 ${name}" "GPU Nvidia detectada por procfs\nnvidia-smi no disponible\nClick: abrir nvtop" "degraded" ;;
    vram) emit "󰍛 VRAM" "VRAM Nvidia\nnvidia-smi no disponible\nClick: abrir nvtop" "degraded" ;;
    *) emit "?" "Modo desconocido: $mode" "error" ;;
  esac
  exit 0
fi

line="$(nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,name --format=csv,noheader,nounits 2>&1 | head -n1 || true)"

trim() {
  printf '%s' "$1" | sed 's/^ *//;s/ *$//'
}

is_int() {
  case "$1" in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

if [ -z "$line" ] || ! printf '%s' "$line" | grep -q ','; then
  name="$(proc_gpu_name || true)"
  [ -n "$name" ] || name="NVIDIA"
  case "$mode" in
    gpu) emit "󰢮 ${name}" "GPU Nvidia detectada, pero NVML/driver fallan\n$line\nClick: abrir nvtop" "degraded" ;;
    vram) emit "󰍛 VRAM" "VRAM Nvidia\nNVML/driver fallan\n$line\nClick: abrir nvtop" "degraded" ;;
    *) emit "?" "Modo desconocido: $mode" "error" ;;
  esac
  exit 0
fi

IFS=',' read -r util_raw mem_used_raw mem_total_raw temp_raw name_raw <<EOF2
$line
EOF2

util="$(trim "$util_raw")"
mem_used="$(trim "$mem_used_raw")"
mem_total="$(trim "$mem_total_raw")"
temp="$(trim "$temp_raw")"
name="$(trim "$name_raw")"

if ! is_int "$util" || ! is_int "$mem_used" || ! is_int "$mem_total" || ! is_int "$temp"; then
  fallback_name="$(proc_gpu_name || true)"
  [ -n "$fallback_name" ] || fallback_name="NVIDIA"
  case "$mode" in
    gpu) emit "󰢮 ${fallback_name}" "GPU Nvidia detectada, pero los datos no son válidos\n$line\nClick: abrir nvtop" "degraded" ;;
    vram) emit "󰍛 VRAM" "VRAM Nvidia\nDatos NVML inválidos\n$line\nClick: abrir nvtop" "degraded" ;;
    *) emit "?" "Modo desconocido: $mode" "error" ;;
  esac
  exit 0
fi

mem_pct=0
if [ "$mem_total" -gt 0 ]; then
  mem_pct=$(( mem_used * 100 / mem_total ))
fi

mem_used_gb="$(awk -v m="$mem_used" 'BEGIN { printf "%.1f", m/1024 }')"
mem_total_gb="$(awk -v m="$mem_total" 'BEGIN { printf "%.1f", m/1024 }')"

tooltip="${name}\nGPU: ${util}%\nVRAM: ${mem_used_gb}/${mem_total_gb} GiB (${mem_pct}%)\nTemp: ${temp}°C\nClick: abrir nvtop"

if [ "$util" -eq 0 ] && [ "$mem_used" -lt "$idle_vram_threshold_mb" ]; then
  emit_hidden
  exit 0
fi

case "$mode" in
  gpu)
    emit "󰢮 ${util}%" "$tooltip" "gpu"
    ;;
  vram)
    emit "󰍛 ${mem_pct}%" "$tooltip" "gpu"
    ;;
  *)
    emit "?" "Modo desconocido: $mode" "error"
    ;;
esac
