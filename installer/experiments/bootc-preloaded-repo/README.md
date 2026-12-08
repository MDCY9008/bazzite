# bootc OSTree preload experiment

This experiment applies a patch to bootc at the commit pinned in the GitHub
Actions workflow. It builds bootc, runs the bootc library tests, and checks that
`bootc install to-filesystem` exposes `--preloaded-repo`.

The new test imports a local OCI fixture into OSTree, copies it to an archive
repository, and then imports that repository into a fresh target. It tests
rejection of a request whose digest matches the sidecar but differs from the
merge commit's manifest digest. The import test uses a registry name reserved
for invalid domains and has no registry dependency.

The archive repository is part of the trusted installation media. It must
contain the imported image merge commit, OSTree layer refs, and two sidecar
files, `image-ref` (a pullspec pinned by SHA-256) and `commit` (the merge commit
checksum). The manifest digest check binds the requested digest to the digest
recorded in the imported commit metadata. Authenticity relies on the integrity
of the installation media.

The ISO job builds a Bazzite Deck live image using the upstream desktop
runtime and Deck stable payload. It pins the payload digest, packages the
archive and patched bootc, and passes the archive path through Anaconda.
Titanoboa packages the image as an ISO and the job uploads it with SHA-256
checksums. The last step checks unattended installation and first boot on an
empty 40 GiB UEFI virtual disk in a VM with no network adapter.
