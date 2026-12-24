#!/bin/bash

set -euo pipefail

readonly VENDOR_ID="0bda"
readonly PRODUCT_ID="b832"
readonly DRIVER="rtw88_8822bu"
readonly MODULES=(rtw88_usb rtw88_8822b "$DRIVER")
readonly KDIR="/lib/modules/$(uname -r)"

if [ ! -d "$KDIR" ]; then
  echo "ERROR: no existen módulos para el kernel $(uname -r)" >&2
  echo "Kernels disponibles:" >&2
  ls /lib/modules/ >&2
  echo "Reinicia con un kernel que tenga módulos instalados." >&2
  exit 1
fi

for mod in "${MODULES[@]}"; do
  if ! modinfo -n "$mod" &>/dev/null; then
    echo "ERROR: módulo $mod no encontrado en $KDIR" >&2
    exit 1
  fi
  modprobe "$mod"
done

if [ -w "/sys/bus/usb/drivers/$DRIVER/new_id" ]; then
  echo "$VENDOR_ID $PRODUCT_ID" >"/sys/bus/usb/drivers/$DRIVER/new_id" 2>/dev/null || true
fi

udevadm trigger \
  --subsystem-match=usb \
  --attr-match=idVendor="$VENDOR_ID" \
  --attr-match=idProduct="$PRODUCT_ID" || true
