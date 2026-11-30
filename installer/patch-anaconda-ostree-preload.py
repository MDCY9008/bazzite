"""Patch the installed Anaconda module in the experimental Live ISO only.

The experimental ISO ships the install payload as a preloaded OSTree archive
repo (``/var/lib/bz-preload``) instead of an OCI image in containers-storage.
Anaconda's container payload path therefore has to be redirected: instead of
``ostree container image deploy`` (which needs the OCI image/manifest), it
imports the preloaded objects into the target repo and performs a plain
``ostree admin deploy`` of the merge commit that was resolved at build time.

The patch refuses to run if the expected Anaconda branch has changed.
"""

from pathlib import Path
import sys

# Anchors in Anaconda's DeployOSTreeTask.run(). START is kept, everything up to
# END (also kept) is replaced. Only the two log lines and the if/else structure
# are matched, which are far more stable across Anaconda versions than the
# exact list of arguments passed to `ostree container image deploy`.
START = '''\
        if self._data.is_container():
            log.info("ostree image deploy starting")
'''
END = '''\
        else:
            log.info("ostree admin deploy starting")
'''

NEW_BODY = '''\
            import re
            from pathlib import Path
            from tempfile import NamedTemporaryFile

            cache = Path("/var/lib/bz-preload")
            with open("/proc/cmdline", encoding="utf-8") as cmdline:
                preload_disabled = "bazzite.ostree-preload=off" in cmdline.read().split()
            if preload_disabled:
                raise PayloadInstallationError(
                    "This archive-only Bazzite ISO cannot install with "
                    "bazzite.ostree-preload=off")
            try:
                image_ref = (cache / "image-ref").read_text(encoding="utf-8").strip()
                commit = (cache / "commit").read_text(encoding="utf-8").strip()
            except OSError as error:
                raise PayloadInstallationError(
                    "Bazzite preloaded OSTree metadata is missing") from error
            if self._data.transport != "containers-storage" or image_ref != ref:
                raise PayloadInstallationError(
                    "Bazzite preloaded OSTree does not match requested image: " + ref)
            if not re.fullmatch(r"[0-9a-f]{64}", commit):
                raise PayloadInstallationError("Invalid Bazzite preloaded OSTree commit")

            # Import the preloaded archive objects into the target repo. This is
            # the actual speedup: no OCI layer unpacking / manifest fetch needed.
            log.info("Bazzite preloaded OSTree repository copy starting")
            safe_exec_program(
                "ostree",
                ["--repo=" + self._physroot + "/ostree/repo",
                 "pull-local", str(cache)]
            )
            log.info("Bazzite preloaded OSTree repository copy complete")

            # Let OSTree write the origin beside the deployment. Keep the same
            # signed registry policy as the installer's bootc switch in %post.
            with NamedTemporaryFile(mode="w", encoding="utf-8") as origin:
                origin.write("[origin]\\ncontainer-image-reference="
                             "ostree-image-signed:docker://" + image_ref + "\\n")
                origin.flush()
                safe_exec_program(
                    "ostree",
                    ["admin", "--sysroot=" + self._physroot, "deploy",
                     "--os=" + stateroot, "--origin-file=" + origin.name, commit]
                )
            safe_exec_program(
                "bootc",
                ["internals", "bootc-install-completion", self._physroot, stateroot]
            )
'''


def patch_installation(source):
    """Return the patched module source, or raise if the layout is unexpected."""
    if "Bazzite preloaded OSTree" in source:
        raise ValueError("Anaconda installation.py is already patched")

    if source.count(START) != 1 or source.count(END) != 1:
        raise ValueError(
            "Anaconda's container deployment anchors were not found exactly once; "
            "the Anaconda version may have changed"
        )

    start = source.index(START)
    end = source.index(END, start)
    return source[:start] + START + NEW_BODY + source[end:]


if __name__ == "__main__":
    path = Path(sys.argv[1])
    patched = patch_installation(path.read_text(encoding="utf-8"))
    compile(patched, str(path), "exec")
    path.write_text(patched, encoding="utf-8")
