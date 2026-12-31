player="${SCREENSAVER_PLAYER:-soloist}"

while true; do
	status="$(playerctl --player="$player" status 2>/dev/null || true)"

	if [[ "$status" == "Playing" ]]; then
		(
			while [[ "$(playerctl --player="$player" status 2>/dev/null || true)" == "Playing" ]]; do
				sleep 1
			done
			pkill -INT -P $$ cava 2>/dev/null || true
		) &
		watcher=$!
		cava || true
		kill "$watcher" 2>/dev/null || true
	else
		(
			while [[ "$(playerctl --player="$player" status 2>/dev/null || true)" != "Playing" ]]; do
				sleep 1
			done
			pkill -INT -P $$ asciiquarium 2>/dev/null || true
		) &
		watcher=$!
		asciiquarium || true
		kill "$watcher" 2>/dev/null || true
	fi

	new_status="$(playerctl --player="$player" status 2>/dev/null || true)"
	if [[ "$status" == "$new_status" ]]; then
		exit 0
	fi

	printf '\033[?1049l\033[?25h\033[0m'
	stty sane 2>/dev/null || true
done
