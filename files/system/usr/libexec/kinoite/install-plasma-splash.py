#!/usr/bin/env python3
"""Install a splash-only copy of the system Breeze theme, never edit a home."""
import json
from pathlib import Path
import re
import shutil

PACKAGE = "org.grassy042.kinoite.splash"


def install(root=Path("/")):
    base = root / "usr/share/plasma/look-and-feel"
    source = base / "org.kde.breeze.desktop/contents/splash"
    target = base / PACKAGE
    text = (source / "Splash.qml").read_text()
    text, count = re.subn(r'(?m)(source\s*:\s*)"images/plasma\.svgz"', r'\1"images/kinoite.svg"', text)
    if count != 1:
        raise RuntimeError("Unexpected upstream Breeze splash; review before building")
    dest = target / "contents/splash"
    shutil.copytree(source, dest)
    (dest / "Splash.qml").write_text(text)
    shutil.copyfile(root / "usr/share/kinoite/branding/kinoite-symbol-white.svg",
                    dest / "images/kinoite.svg")
    (target / "metadata.json").write_text(json.dumps({
        "KPackageStructure": "Plasma/LookAndFeel",
        "KPlugin": {"Id": PACKAGE, "Name": "Kinoite Splash",
                    "Description": "Breeze splash with Kinoite symbol",
                    "License": "GPL-2.0-or-later"},
        "X-KDE-PluginInfo-Name": PACKAGE,
        "X-Plasma-APIVersion": "2"
    }, indent=2) + "\n")


if __name__ == "__main__":
    install()
