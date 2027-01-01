# Image and boot security

These are separate trust systems:
- Cosign verifies container images. The existing `cosign.pub` and Actions `SIGNING_SECRET` are retained.
- Secure Boot verifies the boot chain and signed NVIDIA kernel modules.
- LUKS2 + TPM2 protects disk data. Enrollment must happen separately on each installation.

## NVIDIA (experimental, manual CI)

The NVIDIA recipe builds RPM Fusion's open kernel modules for the exact embedded kernel, with NVIDIA userspace, 32-bit graphics libraries and VA-API support. RTX 3070 Ti supports open modules; actual driver loading and gaming still need physical testing. The neutral image remains our VM test target.

Create a dedicated signing key **on your own PC**, outside the checkout (not your Cosign key). If you already created this key, do not regenerate it.

```bash
(
  set -e
  umask 077
  mkdir -p "$HOME/.local/share/kinoite-mok"
  cd "$HOME/.local/share/kinoite-mok"
  test ! -e MOK.priv && test ! -e MOK.der
  openssl req -new -x509 -newkey rsa:3072 -nodes -days 3650 \
    -subj '/CN=Kinoite local NVIDIA MOK/' \
    -addext 'basicConstraints=critical,CA:FALSE' \
    -addext 'keyUsage=critical,digitalSignature' \
    -addext 'extendedKeyUsage=1.3.6.1.4.1.2312.16.1.2' \
    -keyout MOK.priv -outform DER -out MOK.der
)
```

Back up the private key securely. Only the public certificate is safe to distribute. With GitHub CLI authenticated to your repository, send the secrets directly to repository Actions secrets (never paste into chat, a commit, a public file, or a command argument):

```bash
gh secret set NVIDIA_MOK_PRIVATE_KEY --repo Grassy042/Kinoite < "$HOME/.local/share/kinoite-mok/MOK.priv"
base64 -w0 "$HOME/.local/share/kinoite-mok/MOK.der" | gh secret set NVIDIA_MOK_CERT_B64 --repo Grassy042/Kinoite
```

From Actions → bluebuild → Run workflow, select `development`, check the experimental NVIDIA build option, and run. Alternatively, run `gh workflow run build.yml --repo Grassy042/Kinoite --ref development -f build_nvidia=true`. This job does not execute for pull requests, even if opened from the development branch. Verify all trusted build code and third-party action dependencies before providing the signing key. The secret is mounted only for the NVIDIA script, which checks the certificate pair, compiles and checks the modules and their signer, deletes the copied key in the same build step, and retains the public certificate. Build caches are not pushed by the action. Audit the resulting testing image/layers and CI logs before installing. Never use the NVIDIA image if a signing check failed.

On the physical system, compare the public certificate fingerprint to the local certificate before enrollment:

```bash
openssl x509 -inform DER -in ~/.local/share/kinoite-mok/MOK.der -noout -fingerprint -sha256
openssl x509 -inform DER -in /usr/share/kinoite/keys/nvidia-mok.der -noout -fingerprint -sha256
sudo mokutil --import /usr/share/kinoite/keys/nvidia-mok.der
```

Only import a matching, expected certificate. Reboot, confirm it physically in MOK Manager, then verify `mokutil --sb-state`, `modinfo -F signer nvidia`, and `nvidia-smi`. Keep the original deployment bootable. Key enrollment is not automatic.

## TPM2

Install with LUKS2, Secure Boot, and a saved recovery passphrase. The first VM test confirmed TPM unlock after explicit PCR 7 enrollment. New installs are not enrolled automatically.

```bash
lsblk -o NAME,PATH,TYPE,FSTYPE,MOUNTPOINTS
# Replace /dev/EXAMPLE with the verified LUKS2 root partition; never guess.
sudo kinoite-tpm-enroll /dev/EXAMPLE
```

The helper verifies LUKS2, Secure Boot, existing TPM enrollment, user confirmation and passphrase before adding a TPM slot. It does not wipe an existing slot, change crypttab, or regenerate initramfs. Verify the installed system's crypttab/initramfs supports TPM unlocking and test a reboot with the passphrase available. A PCR 7 binding checks Secure Boot policy, not all boot components; changes to policy or keys can require the passphrase. Maintain a separate backup; don't remove recovery access.
