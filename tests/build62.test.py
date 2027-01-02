"""Offline regression tests; never use real mounts, devices or firmware."""
import importlib.machinery
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "files/system/usr/libexec/kinoite"


def load(name):
    loader = importlib.machinery.SourceFileLoader(name, str(LIB / name))
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


fs = load("fix-installed-rootflags")
gpu = load("nvidia-settings-autostart")


class Installer(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name)
        self.physical = root / "sysimage"
        self.deployment = root / "sysroot"
        self.boot_checksum = "a" * 64
        self.deploy_path = self.physical / "ostree/deploy/default/deploy" / ("b" * 64 + ".0")
        self.deploy_path.mkdir(parents=True)
        self.deployment.symlink_to(self.deploy_path, target_is_directory=True)
        for version in (0, 1):
            # Match libostree's two levels of relative boot links.
            link = self.physical / f"ostree/boot.{version}.1/default" / self.boot_checksum / "0"
            link.parent.mkdir(parents=True)
            link.symlink_to("../../../deploy/default/deploy/" + self.deploy_path.name,
                            target_is_directory=True)
            (self.physical / f"ostree/boot.{version}").symlink_to(f"boot.{version}.1")
        (self.physical / "boot/loader/entries").mkdir(parents=True)
        (self.physical / "ostree/repo").mkdir(parents=True)
        (self.physical / "ostree/repo/config").touch()
        (self.deployment / "etc").mkdir(parents=True)
        (self.deployment / "boot").symlink_to(self.physical / "boot")
        self.uuid = "1234-abcd"
        self.fstab = self.deployment / "etc/fstab"
        self.original = (
            "UUID=1234-abcd / btrfs subvol=root,compress=zstd:1 0 0\n"
            "UUID=1234-abcd /var/home btrfs subvol=home,compress=zstd:1 0 0\n"
            "UUID=abcd /boot ext4 defaults 0 2\n")
        self.fstab.write_text(self.original)
        self.bls = self.physical / "boot/loader/entries/ostree.conf"
        self.bls.write_text("options root=UUID=1234-abcd " + fs.OLD +
                            f" rd.luks.uuid=luks-example ostree=/ostree/boot.1/default/{self.boot_checksum}/0 rw\n")
        self.real_run = subprocess.run

    def mount(self, path):
        return ["btrfs", self.uuid, "/root" if path == self.physical else "/root/" + str(self.deploy_path.relative_to(self.physical))]

    def run_command(self, args, **kwargs):
        if args[0] == "ostree":
            self.assertIn("--sysroot=" + str(self.physical), args)
            self.assertIn("--merge", args)
            self.assertIn("--replace=" + fs.NEW, args)
            self.bls.write_text(self.bls.read_text().replace(fs.OLD, fs.NEW).replace("ostree=/ostree/boot.1/", "ostree=/ostree/boot.0/"))
            return subprocess.CompletedProcess(args, 0)
        return self.real_run(args, **kwargs)

    def test_success_and_other_mounts_untouched(self):
        with patch.object(fs, "mounted", side_effect=self.mount), patch.object(fs.subprocess, "run", side_effect=self.run_command):
            fs.migrate(self.physical, self.deployment)
        self.assertEqual(self.fstab.with_name("fstab.kinoite-installer-backup").read_text(), self.original)
        self.assertTrue(self.fstab.read_text().endswith("".join(self.original.splitlines(keepends=True)[1:])))
        self.assertIn("# UUID=1234-abcd / btrfs", self.fstab.read_text())
        self.assertIn(fs.NEW, self.bls.read_text())
        self.assertIn("rd.luks.uuid=luks-example", self.bls.read_text())
        self.assertIn("ostree=/ostree/boot.0/", self.bls.read_text())

    def test_reject_boot_reference_to_different_deployment(self):
        wrong = self.physical / "ostree/deploy/default/deploy" / ("c" * 64 + ".0")
        wrong.mkdir()
        link = self.physical / "ostree/boot.0/default" / self.boot_checksum / "0"
        link.unlink()
        link.symlink_to(wrong)
        with patch.object(fs, "mounted", side_effect=self.mount), patch.object(fs.subprocess, "run", side_effect=self.run_command):
            with self.assertRaisesRegex(ValueError, "does not resolve"):
                fs.migrate(self.physical, self.deployment)
        self.assertEqual(self.fstab.read_text(), self.original)

    def test_reject_missing_boot_reference(self):
        link = self.physical / "ostree/boot.0/default" / self.boot_checksum / "0"
        link.unlink()
        with patch.object(fs, "mounted", side_effect=self.mount), patch.object(fs.subprocess, "run", side_effect=self.run_command):
            with self.assertRaises(FileNotFoundError):
                fs.migrate(self.physical, self.deployment)
        self.assertEqual(self.fstab.read_text(), self.original)

    def test_no_change_when_wrong_mount(self):
        with patch.object(fs, "mounted", return_value=["btrfs", "other", "/root"]), patch.object(fs.subprocess, "run") as command:
            with self.assertRaises(ValueError):
                fs.migrate(self.physical, self.deployment)
            command.assert_not_called()
        self.assertEqual(self.fstab.read_text(), self.original)

    def test_no_fstab_edit_if_kargs_unchanged(self):
        with patch.object(fs, "mounted", side_effect=self.mount), patch.object(fs.subprocess, "run"):
            with self.assertRaises(ValueError):
                fs.migrate(self.physical, self.deployment)
        self.assertEqual(self.fstab.read_text(), self.original)

    def test_no_fstab_edit_if_other_kargs_lost(self):
        def modified(args, **kwargs):
            result = self.run_command(args, **kwargs)
            self.bls.write_text(self.bls.read_text().replace("rd.luks.uuid=luks-example ", ""))
            return result
        with patch.object(fs, "mounted", side_effect=self.mount), patch.object(fs.subprocess, "run", side_effect=modified):
            with self.assertRaises(ValueError):
                fs.migrate(self.physical, self.deployment)
        self.assertEqual(self.fstab.read_text(), self.original)


class Autostart(unittest.TestCase):
    def test_hardware_guard(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            devices = root / "devices"
            device = devices / "0000:01:00.0"
            device.mkdir(parents=True)
            (device / "vendor").write_text("0x10de\n")
            (device / "class").write_text("0x030200\n")
            self.assertFalse(gpu.has_nvidia_gpu(devices))
            for driver in ("nouveau", "nvidia"):
                (root / driver).mkdir()
                (device / "driver").unlink(missing_ok=True)
                (device / "driver").symlink_to(root / driver)
                self.assertEqual(gpu.has_nvidia_gpu(devices), driver == "nvidia")
            (device / "class").write_text("0x040300\n")
            self.assertFalse(gpu.has_nvidia_gpu(devices))
            (device / "class").write_text("0x030000\n")
            (device / "vendor").write_text("0x8086\n")
            self.assertFalse(gpu.has_nvidia_gpu(devices))

    def test_defaults_and_installer(self):
        rc = ROOT / "files/system/etc/skel/.config/ksplashrc"
        self.assertIn("Theme=org.grassy042.kinoite.splash", rc.read_text())
        template = (ROOT / "scripts/installer/rootflags.tmpl").read_text()
        self.assertIn("%post --nochroot", template)
        self.assertIn("/mnt/sysroot/usr/libexec/kinoite/fix-installed-rootflags", template)


if __name__ == "__main__":
    unittest.main()
