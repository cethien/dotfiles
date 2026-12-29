#!/usr/bin/env bash
set -euo pipefail

# yazi-audio-open - default opener for audio files.
#
# One file: hand it to the inline player of the running Yazi instance (the
# header widget updates, Yazi stays usable). The plugin action re-splits its
# argument shell-style, so the path has to be quoted for it.
#
# Several files: hand the whole selection to termusic with its mpv backend,
# blocking the terminal until it is closed.

if [[ $# -eq 1 && -n ${1:-} ]]; then
	exec ya emit-to "${YAZI_ID:?YAZI_ID is not set}" plugin audio-player "play $(printf '%q' "$1")"
fi

if [[ $# -eq 0 || -z ${1:-} ]]; then
	echo "yazi-audio-open: nothing to play" >&2
	exit 1
fi

exec termusic-open "$@"
