#!/usr/bin/env bash
set -euo pipefail

image=${INSTALL_IMAGE_PAYLOAD:?}
payload=/var/lib/bz-preload
work=$(mktemp -d /var/tmp/bazzite-bootc-preload.XXXXXXXX)
mkdir -p "$payload"

# Resolve once so the OCI config, root filesystem and recorded digest agree.
digest=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$image")
[[ $digest =~ ^sha256:[a-f0-9]{64}$ ]]
pinned="${image%:*}@$digest"
skopeo inspect --config "docker://$pinned" | jq -e '.config' > "$work/config.json"
jq -er '.Labels["org.opencontainers.image.version"] | strings | select(length > 0)' \
    "$work/config.json" > "$payload/image-version"

ostree --repo="$work/repo" init --mode=bare
ostree container image pull --ostree-digestfile="$work/commit" "$work/repo" \
    "ostree-unverified-registry:$pinned"
commit=$(<"$work/commit")
[[ $commit =~ ^[a-f0-9]{64}$ ]]

# A bootc-readable OCI layout with one encapsulated OSTree commit. The local
# tar blob carries ownership and xattrs independently of the Live filesystem.
ostree container encapsulate --repo="$work/repo" --config="$work/config.json" \
    "$commit" "oci:$payload/oci"
printf '%s\n' "$image" > "$payload/image-ref"
printf '%s\n' "$digest" > "$payload/source-digest"
printf '%s\n' "$commit" > "$payload/commit"
printf 'Bootc preload: %s (%s), OSTree commit %s\n' "$image" "$digest" "$commit"
du -sh "$payload"
rm -r -- "$work"
