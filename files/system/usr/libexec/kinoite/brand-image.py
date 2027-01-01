#!/usr/bin/env python3
"""Build-time desktop branding; no runtime migration or deployment changes."""
from pathlib import Path
import re
import shlex
import xml.etree.ElementTree as ET

ASSET_DIR = "/usr/share/kinoite/branding"
WORDMARK = "kinoite-wordmark.svg"
SYMBOL = "kinoite-symbol.svg"
LAUNCHER = "kinoite-launcher.svg"
SYSTEM_ICON_NAME = "kinoite-remix"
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
        "NAME": '"Fedora Kinoite"',
        "PRETTY_NAME": f'"Fedora Kinoite {version[0]}"',
        "VARIANT": '"Custom Remix"',
        "LOGO": SYSTEM_ICON_NAME,
        "DEFAULT_HOSTNAME": "fedora-kinoite",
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


def read_svg(path):
    # Only self-contained vector artwork; no raster embeds, external
    # resources, script, foreign objects or font references.
    svg = path.read_text(encoding="utf-8")
    root = ET.fromstring(svg)
    ns = "{http://www.w3.org/2000/svg}"
    if root.tag != ns + "svg" or not root.get("viewBox"):
        raise ValueError(f"Invalid SVG: {path}")
    allowed = {"svg", "g", "path", "defs", "metadata", "title", "desc"}
    for item in root.iter():
        if item.tag.startswith(ns) and item.tag[len(ns):] not in allowed:
            raise ValueError(f"Unexpected SVG element in {path}: {item.tag}")
        if any(key.rsplit("}", 1)[-1].lower().startswith("on")
               or key.rsplit("}", 1)[-1] == "href" for key in item.attrib):
            raise ValueError(f"Unexpected SVG reference in {path}")
    if not root.findall(".//" + ns + "path"):
        raise ValueError(f"No vector paths in {path}")
    return svg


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
    read_svg(at(f"{ASSET_DIR}/{WORDMARK}"))
    symbol = read_svg(at(f"{ASSET_DIR}/{SYMBOL}"))
    svg = read_svg(at(f"{ASSET_DIR}/{LAUNCHER}"))
    write_icon(at(f"{ICON_DIR}/apps/{SYSTEM_ICON_NAME}.svg"), symbol)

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
