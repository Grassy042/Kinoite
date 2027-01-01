"""Regression test for RPM verification behavior (mocked, no host changes)."""
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "files/scripts/plymouth.sh"


class PlymouthVerification(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        theme = self.root / "bgrt.plymouth"
        theme.write_text("ModuleName=two-step\nUseFirmwareBackground=true\n")
        # Change only the filesystem path for the test harness.
        self.script = self.root / "plymouth.sh"
        self.script.write_text(SCRIPT.read_text().replace(
            "theme=/usr/share/plymouth/themes/bgrt/bgrt.plymouth",
            f'theme="{theme}"'))
        self.mock("rpm", """#!/bin/bash
set -eu
if [[ "$1" == -q ]]; then
    echo plymouth-theme-spinner
    exit 0
fi
# Reproduce the OCI timestamp-only false positive unless --nomtime is passed.
[[ "$*" == "-V --noscripts --nodeps --nomtime plymouth-theme-spinner" ]] || {
    echo '.......T.    /usr/share/plymouth/themes/bgrt/bgrt.plymouth'
    exit 1
}
case "$SCENARIO" in
    mtime) exit 0 ;;
    digest) echo '..5......    /usr/share/plymouth/themes/bgrt/bgrt.plymouth'; exit 1 ;;
    missing) echo 'missing     /usr/share/plymouth/themes/spinner/throbber-0001.png'; exit 1 ;;
    error) echo 'error: RPM database unavailable'; exit 1 ;;
esac
""")
        self.mock("plymouth-set-default-theme", """#!/bin/bash
if [[ "$#" -eq 1 ]]; then
    printf '%s' "$1" > "$MOCK_ROOT/selected"
else
    cat "$MOCK_ROOT/selected"
fi
""")

    def mock(self, name, content):
        path = self.root / name
        path.write_text(content)
        path.chmod(0o755)

    def run_case(self, scenario):
        env = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}",
                   SCENARIO=scenario, MOCK_ROOT=str(self.root))
        return subprocess.run(["bash", str(self.script)], env=env,
                              text=True, capture_output=True)

    def test_timestamp_only(self):
        result = self.run_case("mtime")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "selected").read_text(), "bgrt")

    def test_real_failures(self):
        for scenario in ("digest", "missing", "error"):
            with self.subTest(scenario=scenario):
                result = self.run_case(scenario)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Stock Plymouth theme verification failed", result.stderr)
                self.assertFalse((self.root / "selected").exists())


if __name__ == "__main__":
    unittest.main()
