#!/usr/bin/env python3
"""Build-time desktop branding; no runtime migration or deployment changes."""
import base64
from pathlib import Path
import re
import shlex
import struct

LOGO = "/usr/share/pixmaps/fedora-remix-logos/Fedora-Remix-Transparent-Blue.png"
ICON_NAME = "personal-kinoite"
ICON_DIR = "/usr/share/icons/hicolor/scalable"
# Only the known legacy generic desktop icons, not Plymouth or installer artwork.
LEGACY_ICONS = ("apps/start-here.svg", "places/start-here.svg", "apps/fedora-logo-icon.svg")


def update_os_release(text):
    values = dict(re.findall(r"(?m)^([A-Z][A-Z0-9_]*)=(.*)$", text))
    version = shlex.split(values["VERSION_ID"])
    if len(version) != 1 or not re.fullmatch(r"[0-9]+", version[0]):
        raise ValueError("Unexpected VERSION_ID; refusing to change branding")
    updates = {
        "NAME": '"Personal Kinoite"',
        "PRETTY_NAME": f'"Personal Kinoite {version[0]}"',
        "VARIANT": '"KDE Plasma"',
        "LOGO": ICON_NAME,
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
            raise ValueError(f"Duplicate os-release key: {key}")
    return text, version[0]


def logo_svg(png):
    # Embed the ORIGINAL packaged mark unchanged, with its intrinsic ratio.
    # SVG wrapper lets the existing scalable icon names stay valid in Qt.
    if png[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR":
        raise ValueError("Expected a PNG Fedora Remix logo")
    width, height = struct.unpack(">II", png[16:24])
    if not (0 < width <= 4096 and 0 < height <= 4096):
        raise ValueError("Unexpected logo dimensions")
    encoded = base64.b64encode(png).decode("ascii")
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
        f'<image width="{width}" height="{height}" preserveAspectRatio="xMidYMid meet" '
        f'xlink:href="data:image/png;base64,{encoded}"/></svg>\n'
    )


def write_icon(path, svg):
    # Replace a legacy symlink itself, never modify its shared target.
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        path.unlink()
    path.write_text(svg, encoding="utf-8")
    path.chmod(0o644)


def brand(root=Path("/")):
    def at(path):
        return root / path.lstrip("/")

    os_release = at("/usr/lib/os-release")
    updated, version = update_os_release(os_release.read_text())
    svg = logo_svg(at(LOGO).read_bytes())

    write_icon(at(f"{ICON_DIR}/apps/{ICON_NAME}.svg"), svg)
    # The old account may have saved start-here or fedora-logo-icon; map only
    # inherited system aliases, leaving home config and user icons untouched.
    for relative_path in LEGACY_ICONS:
        path = at(f"{ICON_DIR}/{relative_path}")
        if path.exists() or path.is_symlink():
            write_icon(path, svg)
        else:
            print(f"Legacy desktop icon not present: {relative_path}")

    os_release.write_text(updated)
    etc_release = at("/etc/os-release")
    if etc_release.is_file() and not etc_release.is_symlink():
        etc_release.write_text(updated)

    return version


if __name__ == "__main__":
    brand()
