#!/usr/bin/env bash
set -euo pipefail
# Cosmetic metadata only. Keep Fedora ID, major version, platform, repo and
# OSTree stateroot unchanged. Existing installations merge /etc on upgrade.
python3 - <<'PY'
from pathlib import Path
import re
path = Path("/usr/lib/os-release")
text = path.read_text()
updates = {
    "PRETTY_NAME": '"Personal Kinoite (Fedora Linux 45)"',
    "VARIANT": '"Personal Kinoite"',
    "HOME_URL": '"https://github.com/Grassy042/Kinoite"',
    "DOCUMENTATION_URL": '"https://github.com/Grassy042/Kinoite/tree/development/docs"',
    "BUG_REPORT_URL": '"https://github.com/Grassy042/Kinoite/issues"',
}
for key, value in updates.items():
    pattern = rf"(?m)^{re.escape(key)}=.*$"
    text, count = re.subn(pattern, lambda _: f"{key}={value}", text)
    if count == 0:
        text = text.rstrip("\n") + f"\n{key}={value}\n"
    elif count != 1:
        raise SystemExit(f"Duplicate os-release key: {key}")
path.write_text(text)
PY
# /etc/os-release is normally a symlink; update a regular build-time copy too.
if [[ -f /etc/os-release && ! -L /etc/os-release ]]; then
    cp /usr/lib/os-release /etc/os-release
fi
