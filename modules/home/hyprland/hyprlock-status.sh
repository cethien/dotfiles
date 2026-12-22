#!/usr/bin/env bash

# --- NETWORK / VPN (from central checker) ---
TS_LABEL=""
NET_LABEL=""

if command -v network-status >/dev/null 2>&1; then
	status_json="$(network-status 2>/dev/null || echo '{}')"
	code="$(printf '%s' "$status_json" | jq -r '.code // ""')"
	ts="$(printf '%s' "$status_json" | jq -r '.tailscale // "down"')"
	wifi_ssid="$(printf '%s' "$status_json" | jq -r '.wifi.ssid // ""')"
	wifi_signal="$(printf '%s' "$status_json" | jq -r '.wifi.signal // 0')"

	[ "$ts" = "up" ] && TS_LABEL="󰖂"

	case "$code" in
	OK)
		if [ -n "$wifi_ssid" ] && [ "$wifi_ssid" != "null" ]; then
			if [ "$wifi_signal" -ge 76 ]; then icon="󰤥"
			elif [ "$wifi_signal" -ge 51 ]; then icon="󰤢"
			elif [ "$wifi_signal" -ge 26 ]; then icon="󰤟"
			else icon="󰤯"; fi
			NET_LABEL="$icon $wifi_ssid"
		fi
		;;
	VPN_ONLY) NET_LABEL="󰖪 VPN only" ;;
	NO_NET) NET_LABEL="󰖪 no network" ;;
	NO_WAN) NET_LABEL="󰖪 no internet" ;;
	LAN_DEGRADED) NET_LABEL="󰖪 LAN degraded" ;;
	"") ;;
	*) NET_LABEL="󰖪 $code" ;;
	esac
else
	# Fallback if checker not installed
	if command -v tailscale &>/dev/null && tailscale status --peers=false &>/dev/null; then
		TS_LABEL="󰖂"
	fi
	iface=$(ip route | awk '/^default/ {print $5; exit}')
	if [ -z "$iface" ]; then
		NET_LABEL="󰖪 no network"
	elif ! ping -c1 -W1 1.1.1.1 >/dev/null 2>&1; then
		NET_LABEL="󰖪 no internet"
	fi
fi

# --- BATTERY ---
BAT_LABEL=""
BAT_PATH="/sys/class/power_supply/BAT0"
if [ -d "$BAT_PATH" ]; then
	BAT_PERCENT=$(cat "$BAT_PATH/capacity")
	BAT_STATUS=$(cat "$BAT_PATH/status" | tr '[:upper:]' '[:lower:]')

	CHARGING_ICONS=("󰢜" "󰂆" "󰂇" "󰂈" "󰢝" "󰂉" "󰢞" "󰂊" "󰂋" "󰂅")
	DISCHARGING_ICONS=("󰂃" "󰁺" "󰁻" "󰁼" "󰁽" "󰁾" "󰁿" "󰂀" "󰂁" "󰁹")

	ICON_INDEX=$((BAT_PERCENT / 11))
	[ $ICON_INDEX -gt 9 ] && ICON_INDEX=9

	if [ "$BAT_PERCENT" -ge 100 ] && [ "$BAT_STATUS" != "discharging" ]; then
		BAT_LABEL="󰂅 FULL"
	else
		[ "$BAT_STATUS" = "charging" ] && BAT_ICON=${CHARGING_ICONS[ICON_INDEX]} || BAT_ICON=${DISCHARGING_ICONS[ICON_INDEX]}
		BAT_LABEL="${BAT_ICON} ${BAT_PERCENT}%"
	fi
fi

# --- OUTPUT (JOINING) ---
SEPERATOR=""
OUTPUT=""
for item in "$TS_LABEL" "$NET_LABEL" "$BAT_LABEL"; do
	if [ -n "$item" ]; then
		if [ -z "$OUTPUT" ]; then
			OUTPUT="$item"
		else
			OUTPUT="$OUTPUT  ${SEPERATOR}  $item"
		fi
	fi
done

echo "$OUTPUT"
