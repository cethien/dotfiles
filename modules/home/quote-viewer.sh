#!/usr/bin/env bash
# @describe Interactive full-screen quote card viewer
# @flag -p --plain  Print a single random line without full-screen TUI
# @arg cmd!         Generator command to produce a random quote

# shellcheck disable=SC2154
eval "$(argc --argc-eval "$0" "$@")"

if [[ "${argc_plain:-0}" -eq 1 ]]; then
	eval "$argc_cmd"
	exit 0
fi

printf '\033[?1049h\033[?25l'
cleanup() {
	printf '\033[?1049l\033[?25h'
}
trap cleanup EXIT INT TERM

render() {
	clear
	local msg cols rows box_w box box_h top left
	msg="$(eval "$argc_cmd")"
	cols=$(tput cols 2>/dev/null || echo 80)
	rows=$(tput lines 2>/dev/null || echo 24)
	box_w=$((cols * 80 / 100))
	if [[ "$box_w" -gt 65 ]]; then
		box_w=65
	fi

	box=$(gum style \
		--border rounded \
		--border-foreground "#7aa2f7" \
		--foreground "#c0caf5" \
		--padding "1 3" \
		--width "$box_w" \
		--align center \
		"$msg")

	box_h=$(printf '%s\n' "$box" | wc -l)
	top=$(((rows - box_h - 2) / 2))
	left=$(((cols - box_w - 2) / 2))
	if [[ "$top" -lt 0 ]]; then top=0; fi
	if [[ "$left" -lt 0 ]]; then left=0; fi

	gum style --margin "$top $left" "$box"
	gum style --width "$cols" --align center --foreground "#565f89" \
		"[Space / →] nächster   •   [q / Esc] beenden"
}

render
while true; do
	IFS= read -rsn1 key || break
	case "$key" in
	q | Q) break ;;
	" " | "" | $'\n' | $'\r') render ;;
	$'\e')
		if IFS= read -rsn2 -t 0.05 seq; then
			case "$seq" in
			"[A" | "[B" | "[C" | "[D") render ;;
			esac
		else
			break
		fi
		;;
	esac
done
