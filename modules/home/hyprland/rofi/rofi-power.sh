#!/usr/bin/env bash
set -euo pipefail

CHOICES="__CHOICES__"
FONT="__FONT__"
COLOR="__COLOR__"

case "${1:-}" in
  shutdown) exec systemctl poweroff ;;
  suspend) exec systemctl suspend ;;
  reboot) exec systemctl reboot ;;
esac

uptime_text() {
  if uptime -p >/dev/null 2>&1; then
    uptime -p | sed 's/^up //'
    return
  fi

  awk '
    {
      t = int($1)
      d = int(t / 86400)
      h = int((t % 86400) / 3600)
      m = int((t % 3600) / 60)
      out = ""
      if (d > 0) out = out (out ? ", " : "") d " day" (d == 1 ? "" : "s")
      if (h > 0) out = out (out ? ", " : "") h " hour" (h == 1 ? "" : "s")
      if (m > 0) out = out (out ? ", " : "") m " minute" (m == 1 ? "" : "s")
      if (out == "") out = "less than a minute"
      print out
    }
  ' /proc/uptime
}

uptime="$(uptime_text)"
host="$(hostname 2>/dev/null || printf 'unknown')"

printf '\0prompt\037%s\n' "$host"
printf '\0message\037%s | Uptime: %s\n' "$host" "$uptime"
printf '\0markup-rows\037true\n'
printf '\0no-custom\037true\n'

row() {
  local key="$1" glyph="$2" label="$3"
  printf '%s\0display\037<span color="%s" font_desc="%s 42">%s</span> <span font_desc="%s 12">%s</span>\n' \
    "$key" "$COLOR" "$FONT" "$glyph" "$FONT" "$label"
}

IFS='/' read -ra options <<< "$CHOICES"
for option in "${options[@]}"; do
  case "$option" in
    shutdown) row shutdown '' 'shutdown' ;;
    suspend) row suspend '' 'suspend' ;;
    reboot) row reboot '' 'reboot' ;;
  esac
done
