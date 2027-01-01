# Image and boot security

These are separate trust systems:
- Cosign verifies container images. The existing `cosign.pub` and GitHub Actions `SIGNING_SECRET` are retained.
- Secure Boot validates EFI/kernel and signed NVIDIA kernel modules.
- LUKS2 + TPM2 protects disk data. TPM enrollment must happen separately on each installation.

## NVIDIA (experimental, not enabled by the default workflow yet)

The optional recipe compiles RPM Fusion's open NVIDIA modules for the exact base kernel. Before running it, create a dedicated MOK private key and matching DER certificate **locally**, in a secure directory outside this checkout (not your Cosign key):

```bash
umask 077
mkdir -p "$HOME/.local/share/kinoite-mok"
cd "$HOME/.local/share/kinoite-mok"
openssl req -new -x509 -newkey rsa:3072 -nodes -days 3650 \
  -subj '/CN=Kinoite local NVIDIA MOK/' -keyout MOK.priv -outform DER -out MOK.der
```

Only the public certificate may be distributed. Back up the private key securely. Supply private PEM and base64 DER certificate as `NVIDIA_MOK_PRIVATE_KEY` and `NVIDIA_MOK_CERT_B64` through BlueBuild's secret mount mechanism on a trusted builder. Never commit the private key, put it in a build arg, print it, or share it in chat. For CI we must explicitly pass these as repository Actions secrets into the build environment and restrict signing builds to trusted branches (not untrusted PRs); that wiring is deliberately not enabled until the key exists.

The experimental script checks the key pair, builds against the image's kernel, checks module signers, removes the private key and keeps only the public enrollment certificate. Audit the resulting layers for secret leakage before publishing or using on hardware. A failed kernel build should fail the pipeline, not silently replace a working deployment. On the successfully tested physical install, import the public certificate with `sudo mokutil --import /usr/share/kinoite/keys/nvidia-mok.der`, reboot and confirm it physically in MOK Manager. Verify Secure Boot state and module signatures before using NVIDIA. No promise of compatibility until verified.

## TPM2
The image includes TPM/LUKS utilities and generic dracut support. Install with LUKS2 and retain a working recovery passphrase. Do not enroll against an unidentified volume, remove existing keyslots, or disable Secure Boot to force TPM unlock. Test the actual root volume, crypttab, PCR policy, fallback and successful unlock across updates in a disposable VM first. Since disk layout and PCR choices change the security properties, enrollment is not automated in this image.
