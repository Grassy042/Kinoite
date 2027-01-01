#!/usr/bin/env bash
# Run before BlueBuild, also usable for local builds (modifies recipe files).
set -euo pipefail
cd "$(dirname "$0")/.."
# Capture one UTC timestamp to avoid rolling over midnight between calls.
version="45.$(date -u +%Y%m%d.%H%M%S)"
python3 - "$version" <<'PY'
from pathlib import Path
import re
import sys

version = sys.argv[1]
for path in (Path("recipes/recipe.yml"), Path("recipes/recipe-nvidia.yml")):
    text = path.read_text()
    for label in ("org.opencontainers.image.version", "version"):
        pattern = r'(?m)^  ' + re.escape(label) + r': "45\.[0-9]+\.[0-9]+"$'
        text, count = re.subn(pattern, f'  {label}: "{version}"', text)
        if count != 1:
            raise SystemExit(f"{path}: expected exactly one {label} label")
    path.write_text(text)
print(f"Kinoite OCI version: {version}")
PY
