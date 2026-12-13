#!/usr/bin/env bash
set -euo pipefail

ICON=" "
TITLE="launch"

# Combined launcher: tmux sessions + vm-curator VMs (prefixed with "vm ").
# With an argument, launch that VM directly (old vm-launch behaviour).
#
# History file: name<TAB>count<TAB>last_used (epoch seconds).
# Menu order: most recently used on top, then most often used,
# never-used entries last (alphabetical).

HIST_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/rofi-launch"
HIST_FILE="$HIST_DIR/history"
mkdir -p "$HIST_DIR"
touch "$HIST_FILE"

record() {
	local name="$1" now tmp
	now=$(date +%s)
	tmp=$(mktemp "$HIST_DIR/.history.XXXXXX")
	awk -F'\t' -v OFS='\t' -v name="$name" -v now="$now" '
		$1 == name { $2 += 1; $3 = now; found = 1 }
		{ print }
		END { if (!found) print name, 1, now }
	' "$HIST_FILE" >"$tmp"
	mv "$tmp" "$HIST_FILE"
}

order() {
	printf '%s\n' "$@" | awk -v hist="$HIST_FILE" '
		BEGIN {
			while ((getline line < hist) > 0) {
				if (split(line, f, "\t") >= 3) {
					count[f[1]] = f[2]
					last[f[1]] = f[3]
				}
			}
			close(hist)
		}
		{
			names[++n] = $0
			if (last[$0] + 0 > newest) {
				newest = last[$0] + 0
				recent = $0
			}
		}
		END {
			for (i = 1; i <= n; i++) {
				name = names[i]
				c = count[name] + 0
				l = last[name] + 0
				if (name == recent && l > 0)
					printf "0\t0\t%d\t%s\n", l, name
				else if (c > 0)
					printf "1\t%d\t%d\t%s\n", c, l, name
				else
					printf "2\t0\t0\t%s\n", name
			}
		}
	' | sort -t $'\t' -k1,1n -k2,2nr -k3,3nr -k4 | cut -f4-
}

# --- tmux sessions ---

tmux start-server 2>/dev/null || true
SESSIONS=$(tmux list-sessions -F "#S" 2>/dev/null || true)

# --- VMs from vm-curator's configured library ---

config="${XDG_CONFIG_HOME:-$HOME/.config}/vm-curator/config.toml"
library=""
if [[ -f "$config" ]]; then
	library="$(sed -n 's/^[[:space:]]*vm_library_path[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$config" | head -n1)"
fi
library="${library:-$HOME/.vm-curator}"
library="${library/#\~/$HOME}"

vm_names=()
vm_dirs=()
if [[ -d "$library" ]]; then
	while IFS= read -r -d '' script; do
		dir="$(dirname "$script")"
		display="$(sed -n 's/^[[:space:]]*display_name[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$dir/vm-curator.toml" 2>/dev/null | head -n1)"
		vm_names+=("${display:-$(basename "$dir")}")
		vm_dirs+=("$dir")
	done < <(find "$library" -mindepth 2 -maxdepth 2 -type f -name launch.sh -print0 2>/dev/null | sort -z)
fi

entries=()
if [[ -n "$SESSIONS" ]]; then
	while IFS= read -r session; do
		entries+=("$session")
	done <<<"$SESSIONS"
fi
for name in "${vm_names[@]}"; do
	entries+=("vm $name")
done

if (( ${#entries[@]} == 0 )); then
	notify-send "$ICON $TITLE" "no tmux sessions or VMs found"
	exit 1
fi

launch_vm() {
	local requested="$1" i
	shift
	for i in "${!vm_dirs[@]}"; do
		if [[ "${vm_dirs[$i]}" == "$library/$requested" || "${vm_names[$i]}" == "$requested" ]]; then
			record "vm ${vm_names[$i]}"
			exec "${vm_dirs[$i]}/launch.sh" "$@"
		fi
	done
	notify-send "$ICON $TITLE" "no VM named $requested"
	exit 1
}

# --- direct launch: rofi-launch <vm-name> ---

if (( $# > 0 )); then
	launch_vm "$@"
fi

# --- combined menu ---

ROFI_THEME="
entry{placeholder:'$TITLE';}
"
CHOICE=$(order "${entries[@]}" | rofi -dmenu -p "$ICON" -theme menu -theme-str "$ROFI_THEME") || exit 0
[[ -z "$CHOICE" ]] && exit 0

if [[ "$CHOICE" == "vm "* ]]; then
	launch_vm "${CHOICE#vm }"
fi

record "$CHOICE"

CLASS="tmux_$CHOICE"
if hyprctl clients | grep -q "class: $CLASS"; then
	hyprctl dispatch focuswindow "class:$CLASS"
else
	exec kitty --class "$CLASS" -e tmux attach-session -t "$CHOICE"
fi
