#!/usr/bin/env bash
set -euo pipefail

# yazi-audio-send <socket> <json> - deliver one mpv IPC command.
#
# Waits briefly for the socket to appear (the player may still be starting),
# then writes the request. A timeout exit means socat already delivered the
# command but did not close in time, which is still a success for us.

sock=$1
request=$2

for _ in {1..100}; do
	if [[ -S $sock ]]; then
		if printf '%s\n' "$request" | timeout 1 socat - "UNIX-CONNECT:$sock" >/dev/null 2>&1; then
			exit 0
		else
			code=$?
			if [[ $code -eq 124 ]]; then
				exit 0
			fi
			exit "$code"
		fi
	fi
	sleep 0.02
done

exit 1
