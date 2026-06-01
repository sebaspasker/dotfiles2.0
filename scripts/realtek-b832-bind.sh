#!/bin/bash

set -euo pipefail

readonly VENDOR_ID="0bda"
readonly PRODUCT_ID="b832"
readonly DRIVER="rtw88_8822bu"

modprobe rtw88_usb
modprobe rtw88_8822b
modprobe "$DRIVER"

if [ -w "/sys/bus/usb/drivers/$DRIVER/new_id" ]; then
  echo "$VENDOR_ID $PRODUCT_ID" >"/sys/bus/usb/drivers/$DRIVER/new_id" 2>/dev/null || true
fi

udevadm trigger --subsystem-match=usb --attr-match=idVendor="$VENDOR_ID" --attr-match=idProduct="$PRODUCT_ID" || true

