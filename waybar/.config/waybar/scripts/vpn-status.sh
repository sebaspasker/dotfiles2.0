#!/usr/bin/env bash

set -u

connected_text="VPN"
disconnected_text="VPN"
connected_icon="󰦝"
disconnected_icon="󰌾"

vpn_iface_pattern='^(proton[[:alnum:]_.-]*|(tun|tap|wg)[[:alnum:]_.-]*)$'
vpn_iface_route_pattern='proton[[:alnum:]_.-]*|(tun|tap|wg)[[:alnum:]_.-]*'
is_connected=1

has_active_nm_vpn_connection() {
  nmcli -t -f TYPE,STATE connection show --active 2>/dev/null |
    grep -Eiq '^(vpn|wireguard):activated$'
}

has_active_nm_vpn_device() {
  nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null |
    awk -F: -v pattern="$vpn_iface_pattern" '
      tolower($1) ~ pattern && tolower($3) ~ /^connected/ { found = 1 }
      END { exit(found ? 0 : 1) }
    '
}

has_vpn_default_route() {
  ip route show default 2>/dev/null |
    grep -Eiq " dev (${vpn_iface_route_pattern})( |$)"
}

has_vpn_interface() {
  ip -o link show up 2>/dev/null |
    awk -F': ' -v pattern="$vpn_iface_pattern" '
      tolower($2) ~ pattern { found = 1 }
      END { exit(found ? 0 : 1) }
    '
}

if command -v nmcli >/dev/null 2>&1; then
  if has_active_nm_vpn_connection || has_active_nm_vpn_device; then
    is_connected=0
  fi
fi

if [ "$is_connected" -ne 0 ] && command -v ip >/dev/null 2>&1; then
  if has_vpn_default_route || has_vpn_interface; then
    is_connected=0
  fi
fi

if [ "$is_connected" -eq 0 ]; then
  printf '{"text":"%s","tooltip":"VPN conectada\\nClick: abrir ProtonVPN","class":"connected"}\n' "${connected_icon} ${connected_text}"
else
  printf '{"text":"%s","tooltip":"VPN desconectada\\nClick: abrir ProtonVPN","class":"disconnected"}\n' "${disconnected_icon} ${disconnected_text}"
fi
