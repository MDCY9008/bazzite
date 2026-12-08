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

Run **Build Live ISOs** manually with `preloaded_repo` enabled. The workflow
builds a Bazzite Deck ISO from the upstream images and uploads the ISO and
SHA-256 checksum as a job artifact. The experimental ISO is unsigned.

The build imports the digest-pinned payload into an OSTree archive, adds it
to the live filesystem, and passes its path to bootc through Anaconda.
In VMware, disconnect the virtual network adapter before starting the
installer. Check that installation completes and the installed system boots.
