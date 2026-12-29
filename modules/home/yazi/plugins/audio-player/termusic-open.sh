#!/usr/bin/env bash
set -euo pipefail

# yazi-termusic-open - queue a selection in termusic (mpv backend).
#
# termusic 0.13.2 accepts one MUSIC_DIRECTORY positional argument and loads its
# playback queue from ~/.config/termusic/playlist.log when termusic-server
# starts. Stage the selected files (or the audio files in a directory) there,
# then launch the TUI blocking the terminal.

if [[ $# -eq 0 || -z ${1:-} ]]; then
	echo "yazi-termusic-open: nothing to play" >&2
	exit 1
fi

abs_path() {
	case $1 in
		/*) printf '%s\n' "$1" ;;
		*) printf '%s/%s\n' "$PWD" "$1" ;;
	esac
}

configDir="${XDG_CONFIG_HOME:-$HOME/.config}/termusic"
playlistFile="$configDir/playlist.log"
mkdir -p "$configDir"

# A running termusic-server keeps its own queue and would ignore the freshly
# written playlist.log, so stop it before launching termusic.
pkill -x termusic-server 2>/dev/null || true

musicDir=$(abs_path "$1")
{
	printf '0\n'
	if [[ $# -eq 1 && -d $1 ]]; then
		while IFS= read -r -d '' track; do
			printf '%s\n' "$(abs_path "$track")"
		done < <(
			find "$1" -type f -iregex '.*\.\(mp3\|flac\|ogg\|opus\|m4a\|aac\|wav\|aiff\|wma\|ape\|wv\)' -print0 | sort -z
		)
	else
		for track in "$@"; do
			printf '%s\n' "$(abs_path "$track")"
		done
	fi
} > "$playlistFile"

# --disable-cover: Kitty has no sixel and tmux 3.8 cannot render Kitty graphics,
# so cover art inside tmux is broken until tmux 3.9 is released. Disabling it also
# skips viuer's escape-sequence probes and ueberzug (invisible on Wayland).
exec termusic --backend mpv --disable-cover "$musicDir"
