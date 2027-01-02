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


if __name__ == "__main__":
    unittest.main()
