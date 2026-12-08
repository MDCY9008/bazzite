#!/usr/bin/env bash
set -euo pipefail

payload=/usr/share/bazzite-preload
image=${INSTALL_IMAGE_PAYLOAD:?}
registry=${image%:*}
digest=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$image")
[[ $digest =~ ^sha256:[0-9a-f]{64}$ ]]
pinned="$registry@$digest"

install -m 0755 /src/experiments/bootc-preloaded-repo/bin/bootc /usr/bin/bootc
bootc --version
ostree --repo="$payload" init --mode=archive
ostree container image pull --ostree-digestfile="$payload/commit" "$payload" \
    "ostree-unverified-registry:$pinned"
commit=$(<"$payload/commit")
[[ $commit =~ ^[0-9a-f]{64}$ ]]
printf '%s\n' "$pinned" >"$payload/image-ref"
labels=$(ostree --repo="$payload" ls -dX "$commit" /usr/lib/systemd/systemd)
[[ $labels == *security.selinux* ]]
ostree --repo="$payload" fsck
du -sh "$payload"
