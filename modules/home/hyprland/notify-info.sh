#!/usr/bin/env bash

SEPARATOR="─"

get_datetime() {
  local time date_str
  time=$(date "+%H:%M")
  date_str=$(date "+%a, %d. %B %Y")
  echo "󰥔 ${time}  ${SEPARATOR}  󰃭 ${date_str}"
}

get_system_stats() {
  local cpu ram
  cpu="󰍛 CPU: $(awk 'NR==1 {usage=($2+$4)*100/($2+$4+$5); printf "%d%%", usage}' /proc/stat)"
  ram="󰍛 RAM: $(free -h | awk '/Mem:/ {print $3 "/" $2}')"
  echo "${cpu}  ${SEPARATOR}  ${ram}"
}

get_battery_path() {
  for bat in /sys/class/power_supply/BAT*; do
    [ -d "$bat" ] && { echo "$bat"; return 0; }
  done
  return 1
}

get_battery_status() {
  local bat_path percentage status icons icon index
  bat_path=$(get_battery_path) || return 0

  percentage=$(cat "$bat_path/capacity")
  status=$(cat "$bat_path/status" | tr '[:upper:]' '[:lower:]')
  icons=("󰂃" "󰁺" "󰁻" "󰁼" "󰁽" "󰁾" "󰁿" "󰂀" "󰂁" "󰁹")
  index=$((percentage / 10))
  [ "$index" -gt 9 ] && index=9

  if [ "$status" = "charging" ]; then
    icon="󰂄"
  else
    icon=${icons[index]}
  fi

  echo "${icon} ${percentage}%"
}

join_parts() {
  local sep="$1"
  shift
  local out="" part
  for part in "$@"; do
    [ -z "$part" ] && continue
    if [ -z "$out" ]; then
      out="$part"
    else
      out="${out}  ${sep}  ${part}"
    fi
  done
  echo "$out"
}

# Main
sections=()
sections+=("$(get_datetime)")
sections+=("$(get_system_stats)")

# Network status from central checker (JSON -> presentation)
status_json='{}'
if command -v network-status >/dev/null 2>&1; then
  status_json="$(network-status 2>/dev/null || echo '{}')"
fi

code="$(printf '%s' "$status_json" | jq -r '.code // ""')"
ts="$(printf '%s' "$status_json" | jq -r '.tailscale // "down"')"
wifi_ssid="$(printf '%s' "$status_json" | jq -r '.wifi.ssid // ""')"
wifi_signal="$(printf '%s' "$status_json" | jq -r '.wifi.signal // 0')"

net_part=""
ts_part=""
[ "$ts" = "up" ] && ts_part="󰖂"

case "$code" in
  OK)
    if [ -n "$wifi_ssid" ] && [ "$wifi_ssid" != "null" ]; then
      if [ "$wifi_signal" -ge 76 ]; then icon="󰤥"
      elif [ "$wifi_signal" -ge 51 ]; then icon="󰤢"
      elif [ "$wifi_signal" -ge 26 ]; then icon="󰤟"
      else icon="󰤯"; fi
      net_part="$icon $wifi_ssid"
    fi
    ;;
  VPN_ONLY) net_part="󰖪 VPN only" ;;
  NO_NET) net_part="󰖪 no network" ;;
  NO_WAN) net_part="󰖪 no internet" ;;
  LAN_DEGRADED) net_part="󰖪 LAN degraded" ;;
  "") ;;
  *) net_part="󰖪 $code" ;;
esac

row3=$(join_parts "$SEPARATOR" "$(get_battery_status)" "$ts_part" "$net_part")
[ -n "$row3" ] && sections+=("$row3")

panel=$(printf '%s\n' "${sections[@]}")
panel=${panel%$'\n'}

notify-send -u low -t 5000 "$panel"
