"""Offline mock of installer invocation and signed source validation."""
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
        shutil.copytree(SCRIPT.parent / "installer", self.root / "scripts/installer")
        (self.root / "cosign.pub").write_text("mock trusted key")
        self.out = self.root / "out"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        mocks = {
            "skopeo": '''case "$*" in
*io.github.grassy042.kinoite.build*) echo "${MILESTONE:-6.3.1}";;
*Labels*) echo 45.20270101.123456;;
*) if [[ -f "$MOCK/moved" ]]; then echo "sha256:$(printf '%064d' 0)"; else echo "$DIGEST"; fi;;
esac''',
            "cosign": '''[[ "$*" == *"@$DIGEST" ]] || exit 1
[[ "${FAIL_SIGN:-no}" != yes ]]''',
            "sudo": '[[ "$1" != -- ]] || shift; exec "$@"',
            "podman": '''case "$1" in
pull|rm) :;;
create) echo mock-container;;
cp) echo mock-public-cert > "$3";;
run)
    work= iso= source= url= password=
    for arg in "$@"; do
      case "$arg" in
        *:/build-container-installer/build:Z) work="${arg%%:*}";;
        ISO_NAME=build/*) iso="${arg#ISO_NAME=build/}";;
        IMAGE_SRC=*) source="${arg#IMAGE_SRC=}";;
        SECURE_BOOT_KEY_URL=*) url="${arg#SECURE_BOOT_KEY_URL=}";;
        ENROLLMENT_PASSWORD=*) password="${arg#ENROLLMENT_PASSWORD=}";;
      esac
    done
    [[ "$*" == *"VARIANT=Kinoite"* && "$*" == *"IMAGE_SIGNED=true"* && "$source" == *"@$DIGEST" ]]
    [[ -f "$work/rootflags.tmpl" ]]
    if [[ "$source" == *nvidia* ]]; then
       [[ "$url" == file:///build-container-installer/build/nvidia-mok.der && -s "$work/nvidia-mok.der" && "$password" == 123456abcdef ]]
    else
       [[ -z "$url" && -z "$password" ]]
    fi
    printf 'mock iso' > "$work/$iso"
    if [[ "${MOVE_TAG:-no}" == yes ]]; then touch "$MOCK/moved"; fi;;
*) exit 1;;
esac''',
            "openssl": 'if [[ "$1" == rand ]]; then echo 123456abcdef; else echo "SHA256 Fingerprint=TEST"; fi',
        }
        for name, body in mocks.items():
            p = self.bin / name
            p.write_text("#!/bin/bash\nset -e\n" + body + "\n")
            p.chmod(0o755)

    def run_iso(self, variant, **env):
        return subprocess.run(["bash", str(self.root / "scripts/generate-iso.sh"),
                               variant, str(self.out)], text=True, capture_output=True,
                              env=dict(os.environ, PATH=f"{self.bin}:{os.environ['PATH']}",
                                       MOCK=str(self.root), DIGEST=DIGEST, HOME=str(self.root), **env))

    def test_both_variants(self):
        for variant in ("standard", "nvidia"):
            p = self.run_iso(variant)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            iso = self.out / f"kinoite-{variant}-45.20270101.123456.iso"
            self.assertTrue(iso.is_file())
            self.assertIn(DIGEST, Path(str(iso)+".image").read_text())
            self.assertTrue(Path(str(iso)+".sha256").is_file())
            self.assertEqual(Path(str(iso)+".nvidia-mok.der").exists(), variant == "nvidia")
            self.assertEqual(Path(str(iso)+".mok-password").exists(), variant == "nvidia")

    def test_unverified_or_moved_tag(self):
        self.assertNotEqual(self.run_iso("standard", FAIL_SIGN="yes").returncode, 0)
        self.assertNotEqual(self.run_iso("standard", MILESTONE="6.3").returncode, 0)
        self.assertNotEqual(self.run_iso("standard", MOVE_TAG="yes").returncode, 0)
        self.assertEqual(list(self.out.glob("*.iso")), [])


if __name__ == "__main__":
    unittest.main()
