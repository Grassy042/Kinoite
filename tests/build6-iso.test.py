"""Offline mock of BlueBuild invocation and signed source validation."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/generate-iso.sh"
DIGEST = "sha256:" + "a" * 64


class ISO(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        (self.root / "scripts").mkdir()
        shutil.copy(SCRIPT, self.root / "scripts/generate-iso.sh")
        (self.root / "cosign.pub").write_text("mock trusted key")
        self.out = self.root / "out"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        mocks = {
            "skopeo": '''case "$*" in
*Labels*) echo 45.20270101.123456;;
*) if [[ -f "$MOCK/moved" ]]; then echo "sha256:$(printf '%064d' 0)"; else echo "$DIGEST"; fi;;
esac''',
            "cosign": '''[[ "$*" == *"@$DIGEST" ]] || exit 1
[[ "${FAIL_SIGN:-no}" != yes ]]''',
            "bluebuild": '''if [[ "$2" == --help ]]; then echo --variant; exit 0; fi
[[ "$2" == --variant && "$3" == kinoite && "$4" == --iso-name ]] || exit 1
printf 'mock iso' > "$5"
if [[ "${MOVE_TAG:-no}" == yes ]]; then touch "$MOCK/moved"; fi''',
            "sudo": '[[ "$1" != -- ]] || shift; exec "$@"',
            "podman": '''case "$1" in
pull|rm) :;;
create) echo mock-container;;
cp) echo mock-public-cert > "$3";;
*) exit 1;;
esac''',
            "openssl": "echo 'SHA256 Fingerprint=TEST'",
        }
        for name, body in mocks.items():
            p = self.bin / name
            p.write_text("#!/bin/bash\nset -e\n" + body + "\n")
            p.chmod(0o755)

    def run_iso(self, variant, **env):
        return subprocess.run(["bash", str(self.root / "scripts/generate-iso.sh"),
                               variant, str(self.out)], text=True, capture_output=True,
                              env=dict(os.environ, PATH=f"{self.bin}:{os.environ['PATH']}",
                                       MOCK=str(self.root), DIGEST=DIGEST, **env))

    def test_both_variants(self):
        for variant in ("standard", "nvidia"):
            p = self.run_iso(variant)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            iso = self.out / f"kinoite-{variant}-45.20270101.123456.iso"
            self.assertTrue(iso.is_file())
            self.assertIn(DIGEST, Path(str(iso)+".image").read_text())
            self.assertTrue(Path(str(iso)+".sha256").is_file())
            self.assertEqual(Path(str(iso)+".nvidia-mok.der").exists(), variant == "nvidia")

    def test_unverified_or_moved_tag(self):
        self.assertNotEqual(self.run_iso("standard", FAIL_SIGN="yes").returncode, 0)
        self.assertNotEqual(self.run_iso("standard", MOVE_TAG="yes").returncode, 0)
        self.assertEqual(list(self.out.glob("*.iso")), [])


if __name__ == "__main__":
    unittest.main()
