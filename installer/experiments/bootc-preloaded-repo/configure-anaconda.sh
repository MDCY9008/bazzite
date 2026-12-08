#!/usr/bin/env bash
set -euo pipefail

module=$(find /usr/lib /usr/lib64 -path '*/pyanaconda/modules/payloads/payload/rpm_ostree/installation.py' -print -quit)
test -n "$module"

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
