#!/usr/bin/env bash
set -euo pipefail

# @describe Mount an ISO image via udisks2 (no root needed). Running it again on the same image unmounts and detaches it.
# @meta require-tools losetup,findmnt
# @meta show-help-with gum format

# @arg image   Path to the ISO image
# @flag -u --unmount  Unmount instead of toggle

_err() { printf 'mount-iso: %s\n' "$*" >&2; }
_die() { _err "$@"; exit 1; }
_have() { command -v "$1" >/dev/null 2>&1; }

main() {
	local iso="${argc_image:-}"
	local unmount_only="${argc_unmount:-}"

	[ -n "$iso" ] || _die "usage: mount-iso <image.iso>"
	[ -f "$iso" ] || _die "not a file: $iso"
	iso=$(readlink -f "$iso")

	local loop
	loop=$(_find_loop "$iso")

	if [ -n "$loop" ]; then
		_detach "$loop" "$iso"
		return 0
	fi

	if [ -n "$unmount_only" ]; then
		_die "not mounted: $iso"
	fi

	_mount "$iso"
}

# Loop device already backing this file (empty if none).
_find_loop() {
	losetup -j "$1" 2>/dev/null | awk -F: 'NR == 1 { print $1 }' || true
}

_mountpoint_of() {
	findmnt -rn -S "$1" -o TARGET | awk 'NR == 1 { print; exit }' || true
}

_mount() {
	local iso="$1" loop target="" i

	if _have udisksctl; then
		udisksctl loop-setup -f "$iso"
		loop=$(_find_loop "$iso")
		[ -n "$loop" ] || _die "could not find loop device for $iso"

		# loop-setup mounts asynchronously; poll briefly before mounting ourselves.
		for i in 1 2 3 4 5; do
			target=$(_mountpoint_of "$loop")
			[ -n "$target" ] && break
			sleep 0.2
		done
		if [ -z "$target" ]; then
			udisksctl mount -b "$loop" || true # may race with the automounter
			target=$(_mountpoint_of "$loop")
		fi
		[ -n "$target" ] || _die "could not mount $loop"
		printf 'mounted %s at %s\n' "$iso" "$target"
	else
		# udisksctl unavailable: sudo mount into ~/mnt/<name> (ro).
		local name mnt
		name=$(basename "$iso")
		name=${name%.*}
		mnt="$HOME/mnt/$name"
		mkdir -p "$mnt"
		sudo mount -o loop,ro "$iso" "$mnt"
		printf 'mounted %s at %s\n' "$iso" "$mnt"
	fi
}

_detach() {
	local loop="$1" iso="$2" target
	target=$(_mountpoint_of "$loop")

	if [ -n "$target" ]; then
		if _have udisksctl; then
			udisksctl unmount -b "$loop"
		else
			sudo umount "$target"
		fi
	fi

	if _have udisksctl; then
		udisksctl loop-delete -b "$loop" || true
	else
		sudo losetup -d "$loop" || true
	fi

	printf 'unmounted %s\n' "$iso"
}

eval "$(argc --argc-eval "$0" "$@")"
