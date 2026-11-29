"""Patch the installed Anaconda module in the experimental Live ISO only."""

from pathlib import Path
import sys


def patch_installation(source):
    marker = '            log.info("ostree image deploy starting")\n'
    if source.count(marker) != 1 or "Bazzite preloaded OSTree" in source:
        raise ValueError("Anaconda's container deployment code has changed or was already patched")

    preload = '''\
            cache = "/var/lib/bz-preload"
            if self._data.transport == "containers-storage" and os.path.isfile(cache + "/config"):
                with open("/proc/cmdline", encoding="utf-8") as cmdline:
                    preload_disabled = "bazzite.ostree-preload=off" in cmdline.read().split()
                with open(cache + "/image-ref", encoding="utf-8") as image_ref:
                    preload_matches = image_ref.read().strip() == ref

                if preload_disabled or not preload_matches:
                    log.info("Bazzite preloaded OSTree skipped (disabled or image ref differs)")
                else:
                    log.info("Bazzite preloaded OSTree repository copy starting")
                    safe_exec_program("ostree", [
                        "--repo=" + self._physroot + "/ostree/repo",
                        "pull-local", cache,
                    ])
                    log.info("Bazzite preloaded OSTree repository copy complete")

'''
    return source.replace(marker, preload + marker, 1)


if __name__ == "__main__":
    path = Path(sys.argv[1])
    patched = patch_installation(path.read_text(encoding="utf-8"))
    compile(patched, str(path), "exec")
    path.write_text(patched, encoding="utf-8")
