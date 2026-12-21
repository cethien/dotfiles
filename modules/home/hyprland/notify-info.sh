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

has_internet() {
  if command -v nmcli &>/dev/null; then
    local connectivity
    connectivity=$(nmcli -t -f CONNECTIVITY g 2>/dev/null)
    [ "$connectivity" = "full" ] && return 0
    [ "$connectivity" = "limited" ] && return 1
  fi
  ping -c1 -W1 1.1.1.1 >/dev/null 2>&1
}

get_vpn_status() {
  if command -v tailscale &>/dev/null && tailscale status --peers=false &>/dev/null; then
    echo "󰖂"
  fi
}

get_network_status() {
  local iface ssid signal icon
  iface=$(ip route | awk '/^default/ {print $5; exit}')

  if [ -z "$iface" ]; then
    echo "󰖪 no internet"
    return
  fi

  if [[ "$iface" == wl* ]]; then
    ssid=""
    signal=0
    if command -v nmcli &>/dev/null; then
      read -r ssid signal <<<"$(nmcli -t -f active,ssid,signal dev wifi | awk -F: '$1=="yes"{print $2, $3}')"
    fi

    if [ "$signal" -ge 76 ]; then
      icon="󰤥"
    elif [ "$signal" -ge 51 ]; then
      icon="󰤢"
    elif [ "$signal" -ge 26 ]; then
      icon="󰤟"
    else
      icon="󰤯"
    fi

    if [ -n "$ssid" ]; then
      echo "${icon} ${ssid}"
    else
      echo "󰖩 ${iface}"
    fi
    return
  fi

  # LAN / other: hide interface, only report when no internet
  if ! has_internet; then
    echo "󰖪 no internet"
  fi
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

row3=$(join_parts "$SEPARATOR" "$(get_battery_status)" "$(get_vpn_status)" "$(get_network_status)")
[ -n "$row3" ] && sections+=("$row3")

panel=$(printf '%s\n' "${sections[@]}")
panel=${panel%$'\n'}

notify-send -u low -t 5000 "$panel"
