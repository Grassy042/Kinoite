#!/usr/bin/env python3
"""Install a splash-only copy of the system Breeze theme, never edit a home."""
import base64
import gzip
import json
from pathlib import Path
import re
import shutil

PACKAGE = "org.grassy042.kinoite.splash"


def preview_image(path, x, y, width, height):
    data = path.read_bytes()
    if path.suffix == ".svgz":
        data = gzip.decompress(data)
    uri = base64.b64encode(data).decode("ascii")
    return (f'<image x="{x}" y="{y}" width="{width}" height="{height}" '
            f'href="data:image/svg+xml;base64,{uri}"/>')


def create_preview(dest, target):
    # Use the actual packaged splash artwork, not a screenshot of a user session.
    # Static representative frame, matching black background and central layout.
    preview = target / "contents/previews"
    preview.mkdir()
    pieces = [
        '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="640" height="360" viewBox="0 0 640 360">',
        '<rect width="640" height="360" fill="black"/>',
        preview_image(dest / "images/kinoite.svg", 290, 147, 60, 66),
        preview_image(dest / "images/busywidget.svgz", 309, 249, 22, 22),
        '<text x="600" y="345" font-family="sans-serif" font-size="10" fill="#eff0f1" text-anchor="end">Plasma 30th Anniversary Edition by KDE</text>',
        preview_image(dest / "images/kde.svgz", 605, 331, 20, 20),
        '</svg>',
    ]
    (preview / "splash.svg").write_text("\n".join(pieces).replace(' href=', ' xlink:href=') + "\n")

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
    create_preview(dest, target)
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
