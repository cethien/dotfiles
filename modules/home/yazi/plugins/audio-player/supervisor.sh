#!/usr/bin/env bash
set -euo pipefail

# yazi-audio-supervisor - run one headless mpv per Yazi instance.
#
# usage: yazi-audio-supervisor <yazi_pid> <runtime_dir> <mpv> <mpv_script>
#
# The first invocation re-executes itself in a new session (setsid), then the
# detached copy starts mpv and waits for either mpv or Yazi to die. Because it
# is detached from Yazi's process tree, it also survives a SIGKILL of Yazi and
# can clean up the mpv process and the per-instance runtime directory.

if [[ ${1:-} != "--detached" ]]; then
	setsid -f "$0" --detached "$@" </dev/null >/dev/null 2>&1
	exit 0
fi
shift

yazi_pid=$1
dir=$2
mpv=$3
mpv_script=$4
sock=$dir/mpv.sock

mkdir -p "$dir"

# Reuse the backend if this Yazi instance already has a live one; otherwise
# clean up leftovers (e.g. a stale socket after a supervisor crash).
if [[ -f $dir/mpv.pid ]] && kill -0 "$(cat "$dir/mpv.pid")" 2>/dev/null; then
	exit 0
fi
rm -f "$sock" "$dir/state" "$dir/state.tmp" "$dir/mpv.pid"

export YAZI_AUDIO_DIR=$dir

"$mpv" \
	--no-config \
	--no-video \
	--idle=yes \
	--force-window=no \
	--terminal=no \
	--really-quiet \
	--input-ipc-server="$sock" \
	--script="$mpv_script" &
mpv_pid=$!
echo "$mpv_pid" > "$dir/mpv.pid"

cleanup() {
	kill "$mpv_pid" 2>/dev/null || true
	wait "$mpv_pid" 2>/dev/null || true
	rm -rf "$dir"
}

trap cleanup EXIT
trap 'exit 0' HUP INT TERM

while kill -0 "$mpv_pid" 2>/dev/null; do
	if ! kill -0 "$yazi_pid" 2>/dev/null; then
		break
	fi
	sleep 0.5
done
