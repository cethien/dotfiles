#!/usr/bin/env bash
set -euo pipefail

# @describe Interactively wipe and format a USB drive (DESTRUCTIVE)
# @meta require-tools lsblk,wipefs,udisksctl,gum,mkfs.exfat,mkfs.ext4,mkfs.vfat,mkfs.btrfs,mkfs.ntfs
# @meta show-help-with gum format

# @arg device                Target USB device (e.g. /dev/sdc); prompts if omitted
# @option -l --label <label> Volume label; prompts if omitted
main() {
	local dev="${argc_device:-}"
	local label="${argc_label:-}"
	local dev_type dev_tran dev_size dev_model

	if [ -z "$dev" ]; then
		dev=$(_select_device) || exit 1
	fi

	_device_info "$dev" || exit 1
	_check_system_mounts "$dev" || exit 1

	if [ -z "$label" ]; then
		label=$(gum input \
			--no-show-help \
			--prompt "󱓧 label > " \
			--prompt.foreground "5" \
			--placeholder "USB" \
			--width 0) || exit 1
	fi
	label="${label:-USB}"

	local fs
	fs=$(gum choose \
		--no-show-help \
		--header="Select target filesystem (whole device)" \
		exfat ext4 fat32 btrfs ntfs) || exit 1

	local effective_label="$label"
	if [ "$fs" = "fat32" ]; then
		effective_label="${label:0:11}"
	fi

	gum style --bold --foreground 1 --margin "1 0 0 0" \
		"⚠  DESTRUCTIVE: ALL DATA ON $dev WILL BE ERASED"
	gum style --border normal --border-foreground 1 --padding "0 2" \
		"Device:       $dev" \
		"Model:        $dev_model" \
		"Size:         $dev_size" \
		"Transport:    $dev_tran" \
		"Filesystem:   $fs" \
		"Label:        $effective_label$([ "$effective_label" != "$label" ] && printf ' (FAT32 truncated from: %s)' "$label")"

	if ! gum confirm --no-show-help --affirmative="Wipe" --negative="Cancel" \
		"Wipe $dev ($dev_model, $dev_size) as $fs labeled '$effective_label'?"; then
		_warn "Aborted; nothing was written."
		exit 0
	fi

	_unmount_target "$dev" || exit 1

	_info "Clearing existing signatures on $dev..."
	sudo "$(command -v wipefs)" -a "$dev"

	local mkfs_bin
	local -a mkfs_args
	case "$fs" in
		exfat) mkfs_bin=mkfs.exfat; mkfs_args=(-L "$label") ;;
		ext4)  mkfs_bin=mkfs.ext4;  mkfs_args=(-F -L "$label") ;;
		fat32) mkfs_bin=mkfs.vfat;  mkfs_args=(-F 32 -n "$effective_label") ;;
		btrfs) mkfs_bin=mkfs.btrfs; mkfs_args=(-f -L "$label") ;;
		ntfs)  mkfs_bin=mkfs.ntfs;  mkfs_args=(-f -F -L "$label") ;;
	esac

	_info "Formatting $dev as $fs (label: $effective_label)..."
	# Absolute path: sudo resets PATH to secure_path, so the wrapper's Nix store
	# PATH would be lost otherwise.
	sudo "$(command -v "$mkfs_bin")" "${mkfs_args[@]}" "$dev"

	_info "Done: $dev is now $fs."

	if gum confirm --no-show-help --affirmative="Eject" --negative="Keep ready" \
		"Safely eject $dev now?"; then
		udisksctl power-off -b "$dev"
		_info "Ejected $dev."
	else
		_info "Leaving $dev ready to mount."
	fi
}

_select_device() {
	local choices selected
	choices=$(lsblk -dno PATH,SIZE,MODEL,TRAN | awk '
		$NF == "usb" {
			model = ""
			for (i = 3; i < NF; i++) model = model (i > 3 ? " " : "") $i
			printf "%-16s %8s  %s\n", $1, $2, model
		}
	')
	if [ -z "$choices" ]; then
		_error "No USB drives detected. Plug one in or pass a device explicitly: fmtusb /dev/sdX"
		return 1
	fi

	selected=$(printf '%s\n' "$choices" \
		| gum choose --no-show-help --header="Select USB device to WIPE") || return 1
	printf '%s\n' "$selected" | awk '{print $1}'
}

_device_info() {
	local dev="$1"

	[[ -b "$dev" ]] || { _error "Not a block device: $dev"; return 1; }

	dev_type=$(lsblk -dno TYPE "$dev" | head -n 1 | tr -d '[:space:]')
	dev_tran=$(lsblk -dno TRAN "$dev" | head -n 1 | tr -d '[:space:]')
	dev_size=$(lsblk -dno SIZE "$dev" | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
	dev_model=$(lsblk -dno MODEL "$dev" | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')

	if [ "$dev_type" != "disk" ]; then
		_error "Refusing $dev: expected a whole disk, got '$dev_type' (partitions are not supported)."
		return 1
	fi
	if [ "$dev_tran" != "usb" ]; then
		_error "Refusing $dev: transport is '$dev_tran', not 'usb'. Internal disks are not allowed."
		return 1
	fi
	[ -n "$dev_model" ] || dev_model="(unknown)"
}

_check_system_mounts() {
	local dev="$1" part mps mp
	local -a mounts
	while read -r part mps; do
		[ -n "$mps" ] || continue
		IFS=',' read -ra mounts <<< "$mps"
		for mp in "${mounts[@]}"; do
			case "$mp" in
				/|/boot|/boot/*|/efi|/efi/*|/nix/store|/nix/store/*|/proc|/proc/*|/sys|/sys/*|/dev|/dev/*)
					_error "Refusing $dev: system mount detected at $mp ($part)."
					return 1 ;;
			esac
		done
	done < <(lsblk -lnpo NAME,MOUNTPOINTS "$dev")
}

_unmount_target() {
	local dev="$1" part mps remaining
	while read -r part mps; do
		[ -n "$mps" ] || continue
		_info "Unmounting $part ($mps)..."
		if ! udisksctl unmount -b "$part"; then
			_warn "udisksctl could not unmount $part"
		fi
	done < <(lsblk -lnpo NAME,MOUNTPOINTS "$dev")

	remaining=$(lsblk -lnpo NAME,MOUNTPOINTS "$dev" | awk 'NF > 1 {print $1 " (" $2 ")"}')
	if [ -n "$remaining" ]; then
		_error "Target is still mounted: $remaining. Aborting before wipefs."
		return 1
	fi
}

_info()  { gum log --time TimeOnly --level info "$*"; }
_warn()  { gum log --time TimeOnly --level warn "$*"; }
_error() { gum log --time TimeOnly --level error "$*"; }

eval "$(argc --argc-eval "$0" "$@")"
