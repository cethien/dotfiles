#!/usr/bin/env bash
# @describe Central network status checker (JSON)

set -eu
eval "$(argc --argc-eval "$0" "$@")"

# Outputs JSON:
# {
#   "code": "OK|NO_NET|VPN_ONLY|LAN_DEGRADED|NO_WAN",
#   "network": "up|down|vpn_only",
#   "internet": "online|offline|unknown",
#   "tailscale": "up|down",
#   "iface": "...",
#   "gateway": "...",
#   "wifi": {"ssid":"...","signal":N} | null
# }

ENABLE_LAN_DEGRADED_CHECK="${NETWORK_STATUS_LAN_DEGRADED_CHECK:-0}"

is_ignored_iface() {
  case "$1" in
    lo|tailscale*|ts*|wg*|docker*|br-*|virbr*|veth*|tun*|tap*) return 0 ;;
    *) return 1 ;;
  esac
}

iface_has_carrier() {
  local iface="$1" carrier oper
  [ -d "/sys/class/net/$iface" ] || return 1
  oper=$(cat "/sys/class/net/$iface/operstate" 2>/dev/null || true)
  carrier=$(cat "/sys/class/net/$iface/carrier" 2>/dev/null || true)
  [ "$carrier" = "1" ] && return 0
  [ "$oper" = "up" ] || [ "$oper" = "unknown" ]
}

underlay_link_up() {
  local iface
  for iface in /sys/class/net/*; do
    [ -e "$iface" ] || continue
    iface=$(basename "$iface")
    is_ignored_iface "$iface" && continue
    if iface_has_carrier "$iface"; then
      echo "$iface"
      return 0
    fi
  done
  return 1
}

underlay_default_route() {
  local line iface
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    iface=$(printf '%s\n' "$line" | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
    [ -n "$iface" ] || continue
    is_ignored_iface "$iface" && continue
    printf '%s\n' "$line"
    return 0
  done < <(ip route show default 2>/dev/null)
  return 1
}

route_iface() {
  printf '%s\n' "$1" | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}'
}

route_gateway() {
  printf '%s\n' "$1" | awk '{for(i=1;i<=NF;i++) if($i=="via"){print $(i+1); exit}}'
}

ts_cmd() {
  if command -v tailscale >/dev/null 2>&1; then echo tailscale; return 0; fi
  if [ -x /run/current-system/sw/bin/tailscale ]; then echo /run/current-system/sw/bin/tailscale; return 0; fi
  return 1
}

tailscale_up() {
  local ts out
  ts=$(ts_cmd) || return 1
  out=$("$ts" status --peers=false 2>/dev/null) || return 1
  printf '%s' "$out" | grep -qi "stopped" && return 1
  return 0
}

wifi_info() {
  local iface="$1" line ssid signal
  [[ "$iface" == wl* ]] || return 1
  command -v nmcli >/dev/null 2>&1 || return 1
  line=$(nmcli -t -f active,ssid,signal dev wifi 2>/dev/null | awk -F: '$1=="yes"{print $2" "$3; exit}' || true)
  [ -n "${line:-}" ] || return 1
  ssid=${line% *}
  signal=${line##* }
  [ -n "${ssid:-}" ] || return 1
  printf '%s\t%s\n' "$ssid" "${signal:-0}"
}

wan_ip_ok() {
  ping -c1 -W1 1.1.1.1 >/dev/null 2>&1 || ping -c1 -W1 223.5.5.5 >/dev/null 2>&1
}

wan_dns_ok() {
  if command -v getent >/dev/null 2>&1; then
    getent ahosts example.com >/dev/null 2>&1 && return 0
  fi
  if command -v nslookup >/dev/null 2>&1; then
    nslookup -timeout=1 example.com >/dev/null 2>&1 && return 0
  fi
  return 1
}

gateway_probe_ok() {
  local gw="$1"
  [ -n "$gw" ] || return 1
  ping -c1 -W1 "$gw" >/dev/null 2>&1 && return 0
  if command -v timeout >/dev/null 2>&1; then
    timeout 1 bash -c "</dev/tcp/$gw/53" >/dev/null 2>&1 && return 0
    timeout 1 bash -c "</dev/tcp/$gw/443" >/dev/null 2>&1 && return 0
  fi
  return 1
}

emit() {
  jq -cn \
    --arg code "$CODE" \
    --arg network "$NETWORK" \
    --arg internet "$INTERNET" \
    --arg tailscale "$TS_STATE" \
    --arg iface "$IFACE" \
    --arg gateway "$GATEWAY" \
    --argjson wifi "$WIFI_JSON" \
    '{
      code: $code,
      network: $network,
      internet: $internet,
      tailscale: $tailscale,
      iface: $iface,
      gateway: $gateway,
      wifi: $wifi
    }'
}

# defaults
CODE="NO_NET"
NETWORK="down"
INTERNET="unknown"
TS_STATE="down"
IFACE=""
GATEWAY=""
WIFI_JSON="null"

# tailscale (cheap enough)
if tailscale_up; then
  TS_STATE="up"
fi

link_iface=$(underlay_link_up || true)
ul_route=$(underlay_default_route || true)

if [ -n "$ul_route" ]; then
  IFACE=$(route_iface "$ul_route")
  GATEWAY=$(route_gateway "$ul_route")
elif [ -n "$link_iface" ]; then
  IFACE="$link_iface"
fi

# wifi metadata only when on wifi
if [ -n "$IFACE" ] && [[ "$IFACE" == wl* ]]; then
  winfo=$(wifi_info "$IFACE" || true)
  if [ -n "$winfo" ]; then
    ssid=$(printf '%s' "$winfo" | awk -F'\t' '{print $1}')
    signal=$(printf '%s' "$winfo" | awk -F'\t' '{print $2}')
    WIFI_JSON=$(jq -cn --arg ssid "$ssid" --argjson signal "${signal:-0}" '{ssid:$ssid, signal:$signal}')
  fi
fi

# No underlay route/link
if [ -z "$ul_route" ]; then
  if [ -z "$link_iface" ]; then
    if [ "$TS_STATE" = "up" ]; then
      CODE="VPN_ONLY"; NETWORK="vpn_only"; INTERNET="unknown"
    else
      CODE="NO_NET"; NETWORK="down"; INTERNET="unknown"
    fi
    emit; exit 0
  fi

  # carrier/link exists but no underlay default route
  if [ "$TS_STATE" = "up" ]; then
    CODE="VPN_ONLY"; NETWORK="vpn_only"; INTERNET="unknown"
  elif [ "$ENABLE_LAN_DEGRADED_CHECK" = "1" ]; then
    CODE="LAN_DEGRADED"; NETWORK="degraded"; INTERNET="unknown"
  else
    CODE="NO_NET"; NETWORK="down"; INTERNET="unknown"
  fi
  emit; exit 0
fi

# Underlay route exists
NETWORK="up"

# Optional LAN degraded check (tms-bso only)
if [ "$ENABLE_LAN_DEGRADED_CHECK" = "1" ]; then
  if [ -z "$GATEWAY" ]; then
    CODE="LAN_DEGRADED"; NETWORK="degraded"; INTERNET="unknown"; emit; exit 0
  fi
  if ! gateway_probe_ok "$GATEWAY"; then
    CODE="LAN_DEGRADED"; NETWORK="degraded"; INTERNET="unknown"; emit; exit 0
  fi
fi

# WAN check only when local network is up
if wan_ip_ok || wan_dns_ok; then
  CODE="OK"; INTERNET="online"
else
  CODE="NO_WAN"; INTERNET="offline"
fi

emit
