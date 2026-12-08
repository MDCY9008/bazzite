#!/usr/bin/env bash
set -euo pipefail

script_dir=$(dirname "${BASH_SOURCE[0]}")
module=$(find /usr/lib /usr/lib64 -path '*/pyanaconda/modules/payloads/payload/rpm_ostree/installation.py' -print -quit)
test -n "$module"

# Insert the flag before the positional root argument in DeployBootcTask.
python3 - "$module" <<'PY'
import ast
from pathlib import Path
import sys

module = Path(sys.argv[1])
source = module.read_text()
line = '            "--source-imgref=" + self._data.sourceImgRef,\n'
if source.count(line) != 1:
    raise SystemExit(f"Could not locate the bootc source argument in {module}")
source = source.replace(line, line + '            "--preloaded-repo=/usr/share/bazzite-preload",\n')
ast.parse(source, filename=str(module))
module.write_text(source)
PY

install -D -m 0644 "$script_dir/offline-smoke.service" /usr/lib/systemd/system/bazzite-preload-smoke.service
install -D -m 0755 "$script_dir/offline-smoke.sh" /usr/libexec/bazzite-preload-smoke
systemctl enable bazzite-preload-smoke.service
