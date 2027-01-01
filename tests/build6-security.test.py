"""Exercise the guided enrollment with fake firmware, mounts and devices.
The tests never touch host UEFI variables, disks, MOKs or TPMs.
"""
from pathlib import Path
import os
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "files/system/usr/bin/kinoite-security-setup"


class SecuritySetup(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for name in ("mapper", "luks", "tpmrm0"):
            (self.root / name).touch()
        (self.root / "efi").mkdir()
        # Substitute only filesystem/device checks and interactive/root guards.
        # Control flow and all command arguments are otherwise unchanged.
        s = SCRIPT.read_text().replace("if (( EUID != 0 )); then", "if false; then")
        s = s.replace("[[ -t 0 && -t 1 ]]", "true")
        s = s.replace("/usr/share/kinoite/keys/nvidia-mok.der", str(self.root / "cert"))
        s = s.replace("/sys/firmware/efi/efivars", str(self.root / "efi"))
        s = s.replace('/dev/* && -b "$source"', f'{self.root}/* && -e "$source"')
        s = s.replace('[[ -b "$device" ]]', '[[ -e "$device" ]]')
        s = s.replace("/dev/tpmrm[0-9]* /dev/tpm[0-9]*", str(self.root / "tpmrm[0-9]*"))
        s = s.replace("/usr/bin/kinoite-tpm-enroll", str(self.root / "kinoite-tpm-enroll"))
        self.script = self.root / "setup.sh"
        self.script.write_text(s)
        mocks = {
            "mokutil": '''case "$1" in
--sb-state) echo "SecureBoot ${SB:-enabled}";;
--test-key) [[ "${ENROLLED:-no}" == yes ]];;
--import) echo import >>"$LOG";;
--list-new|--list-delete) :;;
*) exit 1;;
esac''',
            "openssl": "echo 'SHA256 Fingerprint=TEST'",
            "rpm": "exit 1",
            "modinfo": "exit 1",
            "findmnt": '''case "$*" in
*FSTYPE*) echo btrfs;;
*SOURCE*) echo "$MOCK/mapper[/root]";;
*) :;;
esac''',
            "btrfs": 'echo "Total devices ${DEVICES:-1} FS bytes used 123"',
            "lsblk": '''echo "$MOCK/mapper btrfs"
if [[ "${LUKS:-yes}" == yes ]]; then echo "$MOCK/luks crypto_LUKS"; fi''',
            "cryptsetup": "exit 0",
            "systemd-cryptenroll": '''if [[ "$1" == --tpm2-device=list ]]; then echo TPM; else
echo '0 password'
if [[ "${SLOT:-no}" == yes ]]; then echo '1 tpm2'; fi
fi
exit 0''',
            "kinoite-tpm-enroll": 'printf "enroll %s\\n" "$1" >>"$LOG"',
        }
        for name, body in mocks.items():
            p = self.root / name
            p.write_text("#!/bin/bash\n" + body + "\n")
            p.chmod(0o755)

    def run_setup(self, text="", **env):
        self.log = self.root / "actions"
        self.log.unlink(missing_ok=True)
        e = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}",
                 MOCK=str(self.root), LOG=str(self.log), **env)
        p = subprocess.run(["bash", str(self.script)], env=e, text=True,
                           input=text, capture_output=True)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        return self.log.read_text() if self.log.exists() else ""

    def test_neutral_root(self):
        self.assertEqual(self.run_setup(), f"enroll {self.root}/luks\n")

    def test_nvidia_enrollment_then_reboot(self):
        (self.root / "cert").touch()
        self.assertEqual(self.run_setup(), "")
        self.assertEqual(self.run_setup("ENROLL\n"), "import\n")
        self.assertEqual(self.run_setup(ENROLLED="yes"), f"enroll {self.root}/luks\n")

    def test_pending_and_existing_slot(self):
        (self.root / "efi/MokNew-guid").touch()
        self.assertEqual(self.run_setup(), "")
        (self.root / "efi/MokNew-guid").unlink()
        self.assertEqual(self.run_setup(SLOT="yes"), "")

    def test_unsafe_or_unsupported(self):
        self.assertEqual(self.run_setup(SB="disabled"), "")
        self.assertEqual(self.run_setup(DEVICES="2"), "")
        self.assertEqual(self.run_setup(LUKS="no"), "")
        (self.root / "tpmrm0").unlink()
        self.assertEqual(self.run_setup(), "")


if __name__ == "__main__":
    unittest.main()
