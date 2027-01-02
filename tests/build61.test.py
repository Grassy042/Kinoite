"""Offline regression tests for installer guards, branding and setup defaults."""
import importlib.machinery
import importlib.util
from pathlib import Path
import tempfile
import unittest
import json
import shutil
import gzip

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "files/system/usr/libexec/kinoite"


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


fs = load("rootflags", LIB / "fix-installed-rootflags")
splash = load("splash", LIB / "install-plasma-splash.py")
UUID = "UUID=1234-abcd"
ENTRY = UUID + " / btrfs subvol=root,compress=zstd:1,ro 0 0\n"
HOME = UUID + " /var/home btrfs subvol=home,compress=zstd:1 0 0\n"


class Build61(unittest.TestCase):
    def test_root_guard(self):
        self.assertEqual(fs.root_entry(HOME + ENTRY)[:2], (UUID, 1))
        for entry in (ENTRY.replace("subvol=root", "subvol=custom"),
                      ENTRY.replace("compress=zstd:1", "compress=lzo"),
                      ENTRY.replace("btrfs", "ext4"), ENTRY + ENTRY, HOME):
            with self.assertRaises(ValueError):
                fs.root_entry(entry)
        raw = ["root=" + UUID, "rd.luks.uuid=luks-abc", "ostree=/ostree/boot.1/default/abc/0", fs.OLD]
        self.assertEqual(fs.verify_args(raw, UUID), fs.OLD)
        self.assertEqual(fs.verify_args(raw[:-1] + [fs.NEW], UUID), fs.NEW)
        for args in (raw + [fs.OLD], raw[:-1], raw[:-1] + ["rootflags=subvol=custom"],
                     ["root=UUID=wrong"] + raw[1:]):
            with self.assertRaises(ValueError):
                fs.verify_args(args, UUID)

    def test_bls(self):
        with tempfile.TemporaryDirectory() as temp:
            boot = Path(temp)
            entries = boot / "loader/entries"
            entries.mkdir(parents=True)
            conf = entries / "ostree.conf"
            conf.write_text("title Kinoite\noptions root=" + UUID + " ostree=/ostree/boot.1/default/abc/0 " + fs.OLD + "\n")
            self.assertEqual(fs.verify_args(fs.bls_args(boot), UUID), fs.OLD)
            (entries / "extra.conf").write_text(conf.read_text())
            with self.assertRaises(ValueError):
                fs.bls_args(boot)

    def test_splash_copy_and_preserve(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            src = root / "usr/share/plasma/look-and-feel/org.kde.breeze.desktop/contents/splash"
            (src / "images").mkdir(parents=True)
            original = 'Image { source: "images/plasma.svgz" }\nImage { source: "images/kde.svgz" }'
            (src / "Splash.qml").write_text(original)
            (src / "images/plasma.svgz").write_text("upstream")
            for name in ("busywidget.svgz", "kde.svgz"):
                (src / "images" / name).write_bytes(gzip.compress(b'<svg xmlns="http://www.w3.org/2000/svg"/>'))
            assets = root / "usr/share/kinoite/branding"
            shutil.copytree(ROOT / "files/system/usr/share/kinoite/branding", assets)
            splash.install(root)
            target = src.parents[2] / splash.PACKAGE
            self.assertEqual((src / "Splash.qml").read_text(), original)
            self.assertIn('source: "images/kinoite.svg"', (target / "contents/splash/Splash.qml").read_text())
            self.assertIn('source: "images/kde.svgz"', (target / "contents/splash/Splash.qml").read_text())
            self.assertEqual((target / "contents/splash/images/kinoite.svg").read_bytes(),
                             (assets / "kinoite-symbol-white.svg").read_bytes())
            self.assertTrue((target / "contents/previews/splash.svg").is_file())
            meta = json.loads((target / "metadata.json").read_text())
            self.assertEqual(meta["KPlugin"]["Id"], splash.PACKAGE)

    def test_defaults(self):
        root = ROOT / "files/system"
        self.assertIn("StateDirectory=fedora-third-party", (root / "usr/lib/systemd/system/system-flatpak-setup.service.d/10-kinoite-state.conf").read_text())
        self.assertIn("/var/lib/fedora-third-party", (root / "usr/lib/tmpfiles.d/kinoite-fedora-third-party.conf").read_text())
        self.assertNotIn("--hold", (root / "usr/share/applications/kinoite-security-setup.desktop").read_text())
        self.assertNotIn("--test-passphrase", (root / "usr/bin/kinoite-tpm-enroll").read_text())
        config = json.loads((root / "etc/skel/.config/fastfetch/config.jsonc").read_text())
        self.assertIn({"type": "disk", "folders": "/sysroot"}, config["modules"])


if __name__ == "__main__":
    unittest.main()
