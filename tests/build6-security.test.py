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
        s = s.replace("/usr/libexec/kinoite/check-mok", str(self.root / "check-mok"))
        for helper in ("check-mok", "check-mok-pending"):
            src = ROOT / "files/system/usr/libexec/kinoite" / helper
            dest = self.root / helper
            dest.write_text(src.read_text().replace("/sys/firmware/efi/efivars", str(self.root / "efi")))
            dest.chmod(0o755)
        self.script = self.root / "setup.sh"
        self.script.write_text(s)
        mocks = {
            "mokutil": '''case "$1" in
--sb-state) echo "SecureBoot ${SB:-enabled}";;
--test-key)
  case "${ENROLLED:-no}" in
    yes) echo "$2 is already enrolled";;
    no) echo "$2 is not enrolled"; exit "${NEGATIVE_STATUS:-0}";;
    weird) echo "unexpected";;
  esac;;
--export) if [[ "${EXPORT_MATCH:-yes}" == yes ]]; then cp "$MOCK/cert" MOK-0001.der; else echo wrong > MOK-0001.der; fi;;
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

    def run_setup(self, text="", expected=0, **env):
        self.log = self.root / "actions"
        self.log.unlink(missing_ok=True)
        e = dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}",
                 MOCK=str(self.root), LOG=str(self.log), **env)
        p = subprocess.run(["bash", str(self.script)], env=e, text=True,
                           input=text, capture_output=True)
        self.assertEqual(p.returncode, expected, p.stdout + p.stderr)
        return self.log.read_text() if self.log.exists() else ""

    def test_neutral_root(self):
        self.assertEqual(self.run_setup(), f"enroll {self.root}/luks\n")

    def test_nvidia_enrollment_then_reboot(self):
        (self.root / "cert").write_text("mock certificate")
        self.assertEqual(self.run_setup(), "")
        self.assertEqual(self.run_setup("ENROLL\n"), "import\n")
        self.assertEqual(self.run_setup(ENROLLED="yes"), f"enroll {self.root}/luks\n")
        self.assertEqual(self.run_setup("ENROLL\n", NEGATIVE_STATUS="1"), "import\n")
        self.assertEqual(self.run_setup(expected=1, ENROLLED="weird"), "")
        self.assertEqual(self.run_setup(expected=1, ENROLLED="yes", EXPORT_MATCH="no"), "")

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
