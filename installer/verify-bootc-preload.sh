#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} != --mounted-live ]]; then
    iso=${1:?Expected ISO path}
    verifier=${2:?Expected a local verifier image}
    scratch=$(mktemp -d "${3:-/var/tmp}/bz-verify.XXXXXXXX")
    cleanup() {
        for path in "$scratch/live" "$scratch/iso"; do
            if mountpoint -q "$path"; then
                umount "$path" || return 1
            fi
        done
        rm -r -- "$scratch"
    }
    trap cleanup EXIT
    mkdir "$scratch/iso" "$scratch/live" "$scratch/work"
    mount -o loop,ro "$iso" "$scratch/iso"
    squashfs="$scratch/iso/LiveOS/squashfs.img"
    stat --format='%n: %s bytes' "$iso" "$squashfs"
    mount -o loop,ro "$squashfs" "$scratch/live"
    podman run --rm --pull=never --network=none --read-only --security-opt label=disable \
        -v "$scratch/live:/live:ro" -v "$scratch/work:/work" -v "$(realpath -- "$0"):/verify.sh:ro" \
        --env TMPDIR=/work --entrypoint /usr/bin/bash "$verifier" /verify.sh --mounted-live /live /work
    exit
fi

live=${2:?Expected mounted live root}
work=${3:?Expected writable workspace}
payload="$live/var/lib/bz-preload"
image=$(<"$payload/image-ref")
version=$(<"$payload/image-version")
digest=$(<"$payload/source-digest")
commit=$(<"$payload/commit")
[[ -n $image && -n $version && $digest =~ ^sha256:[a-f0-9]{64}$ && $commit =~ ^[a-f0-9]{64}$ ]]
grep -Fx -- "bootc --source-imgref=oci:/var/lib/bz-preload/oci --target-imgref=$image" \
    "$live/usr/share/anaconda/interactive-defaults.ks"

oci="oci:$payload/oci"
skopeo inspect --raw "$oci" | jq -e '.layers | length == 1'
skopeo inspect --config "$oci" | jq -e --arg commit "$commit" --arg version "$version" \
    '.config.Labels["org.opencontainers.image.version"] == $version and
     .config.Labels["ostree.commit"] == $commit and .config.Labels["ostree.final-diffid"] == .rootfs.diff_ids[0]'
# Preserve SELinux labels as OSTree metadata without setting security.selinux on disk.
ostree --repo="$work/repo" init --mode=bare-user
ostree container unencapsulate --quiet --repo="$work/repo" --write-ref=preload \
    "ostree-unverified-image:$oci"
test "$(ostree --repo="$work/repo" rev-parse preload)" = "$commit"
label=$(ostree --repo="$work/repo" ls -dX preload /usr/lib/systemd/systemd)
printf '%s\n' "$label"
[[ $label == *'security.selinux'*'system_u:object_r:init_exec_t:s0'* ]]
ostree --repo="$work/repo" fsck
