#!/usr/bin/env bash
set -euo pipefail

iso=${1:?Usage: verify-ostree-preload-iso.sh /path/to/image.iso}
scratch=$(mktemp -d)
cleanup() {
    if mountpoint -q "$scratch/live"; then
        umount "$scratch/live"
    fi
    if mountpoint -q "$scratch/iso"; then
        umount "$scratch/iso"
    fi
    rmdir "$scratch/live" "$scratch/iso" "$scratch"
}
trap cleanup EXIT
mkdir "$scratch/iso" "$scratch/live"

mount -o loop,ro "$iso" "$scratch/iso"
mount -o loop,ro "$scratch/iso/LiveOS/squashfs.img" "$scratch/live"

repo="$scratch/live/var/lib/bz-preload"
ref=$(ostree --repo="$repo" refs | grep '^ostree/container/image/')
test -s "$repo/image-ref"
info=$(ostree --repo="$repo" ls -dX "$ref" /usr/lib/systemd/systemd)
printf '%s\n' "$info"
if [[ $info != *'security.selinux'*'system_u:object_r:init_exec_t:s0'* ]]; then
    printf '%s\n' 'The preloaded systemd binary lost its SELinux label during ISO packaging.' >&2
    exit 1
fi

ostree --repo="$repo" fsck
