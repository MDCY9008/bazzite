#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} == --mounted-live ]]; then
    live=${2:?Expected a mounted Live root}
else
    iso=${1:?Usage: verify-ostree-preload-iso.sh /path/to/image.iso [verifier-image]}
    verifier_image=${2:-}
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
    stat --format='Final ISO: %s bytes' "$iso"
    live=$scratch/live

    if [[ -n $verifier_image ]]; then
        # Reuse the OSTree tools that built the archive, without fetching packages.
        podman run --rm --pull=never --network=none --read-only --security-opt label=disable \
            -v "$live:/live:ro" -v "$(realpath -- "$0"):/verify.sh:ro" \
            --entrypoint /usr/bin/bash "$verifier_image" /verify.sh --mounted-live /live
        exit
    fi
fi

repo="$live/var/lib/bz-preload"
ref=$(ostree --repo="$repo" refs | grep '^ostree/container/image/')
image_ref=$(cat "$repo/image-ref")
commit=$(cat "$repo/commit")
[[ -n $image_ref && $commit =~ ^[0-9a-f]{64}$ ]]
test "$commit" = "$(ostree --repo="$repo" rev-parse "$ref")"
grep -Fx -- "ostreecontainer --url=$image_ref --transport=containers-storage --no-signature-verification" \
    "$live/usr/share/anaconda/interactive-defaults.ks"
grep -Fx -- "bootc switch --mutate-in-place --enforce-container-sigpolicy --transport registry \"$image_ref\"" \
    "$live/usr/share/anaconda/post-scripts/install-configure-upgrade.ks"
info=$(ostree --repo="$repo" ls -dX "$ref" /usr/lib/systemd/systemd)
printf '%s\n' "$info"
if [[ $info != *'security.selinux'*'system_u:object_r:init_exec_t:s0'* ]]; then
    printf '%s\n' 'The preloaded systemd binary lost its SELinux label during ISO packaging.' >&2
    exit 1
fi

ostree --repo="$repo" fsck
