#!/usr/bin/env bash
set -euo pipefail

archive=/usr/share/bazzite-preload
image=${INSTALL_IMAGE_PAYLOAD:?}
digest=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$image")
[[ $digest =~ ^sha256:[0-9a-f]{64}$ ]]
pinned="${image%:*}@$digest"

install -m 0755 /src/bootc-preload-bin /usr/bin/bootc
bootc install to-filesystem --help | grep -F -- '--preloaded-repo <DIR>'

work=$(mktemp -d /var/tmp/bazzite-preload.XXXXXX)
trap 'rm -r -- "$work"' EXIT
ostree --repo="$work/bare" init --mode=bare
bootc internals ostree-container image pull --ostree-digestfile="$work/commit" \
    "$work/bare" "ostree-unverified-registry:$pinned"

ostree --repo="$archive" init --mode=archive
ostree --repo="$archive" pull-local "$work/bare"
commit=$(<"$work/commit")
[[ $commit =~ ^[0-9a-f]{64}$ ]]
printf '%s\n' "$commit" >"$archive/commit"
printf '%s\n' "$pinned" >"$archive/image-ref"
labels=$(ostree --repo="$archive" ls -dX "$commit" /usr/lib/systemd/systemd)
[[ $labels == *security.selinux* ]]
ostree --repo="$archive" fsck
