#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# CONFIGURATION
# ==========================================
# Thresholds (%). Each fires once per discharge cycle.
CRITICAL_LEVELS=(20 15 10 5 4 3 2 1)

APP_NAME="battery-checker"
STATE_FILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/battery-checker.state"

# ==========================================
# HARDWARE GUARD
# ==========================================
BAT_PATH=""
for p in /sys/class/power_supply/BAT*; do
  if [ -d "$p" ]; then
    BAT_PATH="$p"
    break
  fi
done
[ -n "$BAT_PATH" ] || exit 0

# ==========================================
# READ CURRENT STATE
# ==========================================
CURRENT_STATUS=$(cat "$BAT_PATH/status" 2>/dev/null || echo "Unknown")
CURRENT_CAPACITY=$(cat "$BAT_PATH/capacity" 2>/dev/null || echo "100")
# sanitize capacity to integer
if ! [[ "$CURRENT_CAPACITY" =~ ^[0-9]+$ ]]; then
  CURRENT_CAPACITY=100
fi

is_on_ac() {
  case "$1" in
    Charging|Full|"Not charging") return 0 ;;
    *) return 1 ;;
  esac
}

CURRENT_AC=0
if is_on_ac "$CURRENT_STATUS"; then
  CURRENT_AC=1
fi

# ==========================================
# LOAD PREVIOUS STATE
# ==========================================
LAST_AC=""
LAST_STATUS=""
# per-level notified flags (e.g. NOTIFIED_10=0)
for lvl in "${CRITICAL_LEVELS[@]}"; do
  eval "NOTIFIED_${lvl}=0"
done

if [ -f "$STATE_FILE" ]; then
  # shellcheck source=/dev/null
  source "$STATE_FILE" || true
fi

STATE_CHANGED=0

notify_critical() {
  local level="$1"
  local title msg
  if [ "$level" -le 5 ]; then
    title="Battery Critical"
    msg="Battery at ${level}%. Plug in now."
  else
    title="Battery Low"
    msg="Battery at ${level}%."
  fi
  notify-send -u critical -a "$APP_NAME" -i battery-caution -t 0 "$title" "$msg"
}

send_osd() {
  local message="$1"
  local icon="$2"
  if command -v swayosd-client >/dev/null 2>&1; then
    swayosd-client --custom-message "$message" --custom-icon "$icon" >/dev/null 2>&1 || true
  else
    # Fallback if OSD unavailable
    notify-send -u low -a "$APP_NAME" -t 3000 "Power" "$message" || true
  fi
}

# ==========================================
# PLUG / UNPLUG TRANSITION (OSD)
# ==========================================
if [ -n "$LAST_AC" ] && [ "$CURRENT_AC" != "$LAST_AC" ]; then
  if [ "$CURRENT_AC" -eq 1 ]; then
    send_osd "Power connected" "battery-full-charging-symbolic"
  else
    send_osd "Power disconnected" "battery-missing-symbolic"
  fi
  STATE_CHANGED=1
fi

# initialize on first run without spamming
if [ -z "$LAST_AC" ]; then
  STATE_CHANGED=1
fi

LAST_AC="$CURRENT_AC"
LAST_STATUS="$CURRENT_STATUS"

# ==========================================
# BATTERY THRESHOLD LOGIC
# ==========================================
if [ "$CURRENT_AC" -eq 0 ]; then
  # discharge cycle: notify for each configured level once
  for lvl in "${CRITICAL_LEVELS[@]}"; do
    notified_var="NOTIFIED_${lvl}"
    notified_val="${!notified_var:-0}"
    if [ "$CURRENT_CAPACITY" -le "$lvl" ] && [ "$notified_val" -eq 0 ]; then
      notify_critical "$lvl"
      eval "NOTIFIED_${lvl}=1"
      STATE_CHANGED=1
    fi
  done
else
  # on AC: reset notification flags so they can fire next discharge cycle
  for lvl in "${CRITICAL_LEVELS[@]}"; do
    notified_var="NOTIFIED_${lvl}"
    notified_val="${!notified_var:-0}"
    if [ "$notified_val" -ne 0 ]; then
      eval "NOTIFIED_${lvl}=0"
      STATE_CHANGED=1
    fi
  done
fi

# ==========================================
# SAVE STATE
# ==========================================
if [ "$STATE_CHANGED" -eq 1 ]; then
  tmp="$(mktemp "${STATE_FILE}.tmp.XXXXXX")"
  {
    printf 'LAST_AC=%q\n' "$LAST_AC"
    printf 'LAST_STATUS=%q\n' "$LAST_STATUS"
    for lvl in "${CRITICAL_LEVELS[@]}"; do
      notified_var="NOTIFIED_${lvl}"
      printf 'NOTIFIED_%s=%q\n' "$lvl" "${!notified_var:-0}"
    done
  } > "$tmp"
  mv "$tmp" "$STATE_FILE"
fi
