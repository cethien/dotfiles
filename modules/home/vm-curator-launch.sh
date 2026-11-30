# Discover VMs from vm-curator's configured library and launch them.
# With an argument, launch that VM directly (used by the desktop entries).

ICON=" "

config="${XDG_CONFIG_HOME:-$HOME/.config}/vm-curator/config.toml"
library=""
if [[ -f "$config" ]]; then
	library="$(sed -n 's/^[[:space:]]*vm_library_path[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$config" | head -n1)"
fi
library="${library:-$HOME/.vm-curator}"
library="${library/#\~/$HOME}"

notify() {
	printf '%s\n' "$1" >&2
	if command -v notify-send >/dev/null 2>&1; then
		notify-send "VM Launcher" "$1" || true
	fi
}

names=()
dirs=()
if [[ -d "$library" ]]; then
	while IFS= read -r -d '' script; do
		dir="$(dirname "$script")"
		display="$(sed -n 's/^[[:space:]]*display_name[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$dir/vm-curator.toml" 2>/dev/null | head -n1)"
		names+=("${display:-$(basename "$dir")}")
		dirs+=("$dir")
	done < <(find "$library" -mindepth 2 -maxdepth 2 -type f -name launch.sh -print0 2>/dev/null | sort -z)
fi

if (( ${#dirs[@]} == 0 )); then
	notify "No VMs found in $library"
	exit 1
fi

if (( $# > 0 )); then
	requested="$1"
	for i in "${!dirs[@]}"; do
		if [[ "${dirs[$i]}" == "$library/$requested" || "${names[$i]}" == "$requested" ]]; then
			exec "${dirs[$i]}/launch.sh" "${@:2}"
		fi
	done
	notify "No VM named $requested"
	exit 1
fi

choice="$(printf '%s\n' "${names[@]}" | rofi -dmenu -p "$ICON" -theme menu -theme-str 'entry{placeholder:"launch VM...";}')" || exit 0
[[ -z "$choice" ]] && exit 0

for i in "${!names[@]}"; do
	if [[ "${names[$i]}" == "$choice" ]]; then
		exec "${dirs[$i]}/launch.sh"
	fi
done
