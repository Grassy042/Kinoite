"""Filesystem fixture: no actual host paths or package databases are changed."""
import base64
import importlib.util
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

script = Path(__file__).resolve().parents[1] / "files/system/usr/libexec/kinoite/brand-image.py"
spec = importlib.util.spec_from_file_location("brand_image", script)
brand = importlib.util.module_from_spec(spec)
spec.loader.exec_module(brand)

SAMPLE = """NAME="Fedora Remix"
VERSION="45 (KDE Plasma)"
ID=fedora
ID_LIKE="fedora"
VERSION_ID=45
VERSION_CODENAME=""
PLATFORM_ID="platform:f45"
PRETTY_NAME="Fedora Remix 45"
VARIANT="Kinoite"
VARIANT_ID=kinoite
BUILD_ID=20270101
IMAGE_ID=fedora-kinoite
IMAGE_VERSION=45.20270101
LOGO=fedora-logo-icon
CPE_NAME="cpe:/o:fedoraproject:fedora:45"
"""
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jr1sAAAAASUVORK5CYII=")


class BrandingTest(unittest.TestCase):
    def test_release_identity_and_idempotence(self):
        result, version = brand.update_os_release(SAMPLE)
        self.assertEqual(version, "45")
        self.assertIn('NAME="Personal Kinoite"\n', result)
        self.assertIn('PRETTY_NAME="Personal Kinoite 45"\n', result)
        self.assertIn('VARIANT="KDE Plasma"\n', result)
        self.assertIn("LOGO=personal-kinoite\n", result)
        for key in ("ID", "ID_LIKE", "VERSION", "VERSION_ID", "VERSION_CODENAME", "VARIANT_ID",
                    "PLATFORM_ID", "BUILD_ID", "IMAGE_ID", "IMAGE_VERSION", "CPE_NAME"):
            before = next(line for line in SAMPLE.splitlines() if line.startswith(key + "="))
            after = next(line for line in result.splitlines() if line.startswith(key + "="))
            self.assertEqual(before, after)
        self.assertEqual((result, version), brand.update_os_release(result))
        with self.assertRaises(ValueError):
            brand.update_os_release(SAMPLE + 'NAME="duplicate"\n')

    def test_sandbox_and_logo(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            release = root / "usr/lib/os-release"
            release.parent.mkdir(parents=True)
            release.write_text(SAMPLE)
            etc = root / "etc/os-release"
            etc.parent.mkdir(parents=True)
            etc.symlink_to("../usr/lib/os-release")
            png = root / brand.LOGO.lstrip("/")
            png.parent.mkdir(parents=True)
            png.write_bytes(PNG)
            icons = root / brand.ICON_DIR.lstrip("/")
            (icons / "apps").mkdir(parents=True)
            (icons / "places").mkdir()
            shared = icons / "apps/shared.svg"
            shared.write_text("unrelated original")
            (icons / "apps/start-here.svg").symlink_to("shared.svg")
            (icons / "places/start-here.svg").write_text("legacy")
            (icons / "apps/fedora-logo-icon.svg").write_text("legacy")
            user = root / "home/test/.config/plasma-org.kde.plasma.desktop-appletsrc"
            user.parent.mkdir(parents=True)
            user.write_text("custom user layout")
            self.assertEqual(brand.brand(root), "45")
            self.assertTrue(etc.is_symlink())
            self.assertEqual(etc.read_text(), release.read_text())
            self.assertEqual(shared.read_text(), "unrelated original")
            self.assertEqual(user.read_text(), "custom user layout")
            svg = (icons / "apps/personal-kinoite.svg").read_text()
            self.assertEqual(png.read_bytes(), PNG)
            xml = ET.fromstring(svg)
            self.assertEqual(xml.attrib["viewBox"], "0 0 1 1")
            image = xml.find("{http://www.w3.org/2000/svg}image")
            self.assertEqual(base64.b64decode(image.attrib["{http://www.w3.org/1999/xlink}href"].split(",", 1)[1]), PNG)
            self.assertFalse((icons / "apps/start-here.svg").is_symlink())
            for alias in brand.LEGACY_ICONS:
                self.assertEqual((icons / alias).read_text(), svg)
            # Also handle a regular /etc/os-release build-time copy.
            etc.unlink()
            etc.write_text(SAMPLE)
            brand.brand(root)
            self.assertEqual(etc.read_text(), release.read_text())
            self.assertEqual((icons / "apps/personal-kinoite.svg").read_text(), svg)


if __name__ == "__main__":
    unittest.main()
