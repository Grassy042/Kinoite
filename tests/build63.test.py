"""Offline image-configuration checks using mock tools; no real systemd writes."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOCKETS = ("virtqemud.socket", "virtnetworkd.socket", "virtstoraged.socket",
           "virtlogd.socket", "virtlockd.socket")


class Virtualization(unittest.TestCase):
    def run_script(self, **extra):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            log = root / "commands"
            handlers = {
                "rpm": '[[ "$*" != *plasma-discover-packagekit* ]] || exit 1\n[[ "${MISSING_PACKAGE:-no}" != yes ]]',
                "systemctl": '''echo "$*" >> "$LOG"
case "$1" in
enable) [[ "${MISSING_SOCKET:-no}" != yes ]] || exit 1;;
is-enabled) if [[ "$2" == "${DISABLED_SOCKET:-none}" ]]; then echo disabled; exit 1; fi; echo enabled;;
esac''',
            }
            for cmd in ("rpm", "systemctl", "dnf5", "virsh", "virt-manager",
                        "bootc", "plasma-discover", "systemd-cryptenroll"):
                path = root / cmd
                path.write_text("#!/bin/bash\nset -e\n" + handlers.get(cmd, ":") + "\n")
                path.chmod(0o755)
            result = subprocess.run(["bash", str(ROOT / "files/scripts/configure-image.sh")],
                                    env=dict(os.environ, PATH=f"{root}:{os.environ['PATH']}",
                                             LOG=str(log), **extra),
                                    text=True, capture_output=True)
            return result, log.read_text() if log.exists() else ""

    def test_success(self):
        result, log = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("enable " + " ".join(SOCKETS), log)
        for socket in SOCKETS:
            self.assertIn("is-enabled " + socket, log)
        self.assertNotIn("--now", log)
        self.assertIn("enable kinoite-snapper-home.service", log)
        self.assertIn("--global mask user-flatpak-setup.timer", log)

    def test_fail_closed(self):
        for extra in ({"MISSING_PACKAGE": "yes"}, {"MISSING_SOCKET": "yes"},
                      {"DISABLED_SOCKET": "virtstoraged.socket"}):
            with self.subTest(extra=extra):
                result, _ = self.run_script(**extra)
                self.assertNotEqual(result.returncode, 0)

    def test_both_recipes_and_milestone(self):
        common = (ROOT / "recipes/modules/common.yml").read_text()
        self.assertIn("modules/virtualization.yml", common)
        self.assertIn("configure-image.sh", common)
        for name in ("recipe.yml", "recipe-nvidia.yml"):
            recipe = (ROOT / "recipes" / name).read_text()
            self.assertIn('io.github.grassy042.kinoite.build: "6.3.1"', recipe)
            self.assertIn("modules/common.yml", recipe)
        workflow = (ROOT / ".github/workflows/build.yml").read_text()
        self.assertEqual(workflow.count("python3 tests/build63.test.py"), 2)
        self.assertIn("verify-nvidia.sh", (ROOT / "recipes/modules/nvidia.yml").read_text())


class InitramfsGroups(unittest.TestCase):
    groups = ("audio", "disk", "kvm", "utmp", "clock", "tty", "kmem",
              "input", "video", "render", "sgx", "lp")

    def run_module(self, initial, missing=""):
        module = ROOT / "files/system/usr/lib/dracut/modules.d/99zz-kinoite-nss/module-setup.sh"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "etc").mkdir()
            target = root / "etc/group"
            target.write_text(initial)
            mock = root / "getent"
            cases = "\n".join(f'{name}) echo "{name}:x:{i+100}:builduser";;'
                                for i, name in enumerate(self.groups))
            mock.write_text('#!/bin/bash\n[[ "$2" != "$MISSING" ]] || exit 2\n'
                            'case "$2" in\n' + cases + '\n*) exit 2;;\nesac\n')
            mock.chmod(0o755)
            result = subprocess.run(["bash", "-c", 'dfatal() { echo "$*" >&2; }; '
                                     'inst_multiple() { :; }; source "$1"; install && install',
                                     "_", str(module)],
                                    env=dict(os.environ, PATH=f"{root}:{os.environ['PATH']}",
                                             initdir=str(root), MISSING=missing),
                                    text=True, capture_output=True)
            return result, target.read_text()

    def test_missing_groups_are_added_once_without_members(self):
        result, content = self.run_module("root:x:0:\naudio:x:100:\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(content.splitlines()[0], "root:x:0:")
        for i, name in enumerate(self.groups):
            self.assertEqual(content.splitlines().count(f"{name}:x:{i+100}:"), 1)
        self.assertNotIn("builduser", content)

    def test_conflicting_or_missing_group_fails_closed(self):
        for initial, missing in (("audio:x:999:\n", ""), ("root:x:0:\n", "disk")):
            with self.subTest(initial=initial, missing=missing):
                result, _ = self.run_module(initial, missing)
                self.assertNotEqual(result.returncode, 0)

    def test_final_archive_lookup_is_required(self):
        script = (ROOT / "files/scripts/initramfs.sh").read_text()
        self.assertIn("zz-kinoite-nss", script)
        self.assertIn('lsinitrd --unpack "$image"', script)
        self.assertIn('chroot "$checkroot" /usr/bin/getent', script)
        self.assertIn('args=(-s files)', script)


if __name__ == "__main__":
    unittest.main()
