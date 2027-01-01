# Image and boot security

These are separate trust systems:
- Cosign verifies container images. The existing `cosign.pub` and Actions `SIGNING_SECRET` are retained.
- Secure Boot verifies the boot chain and signed NVIDIA kernel modules.
- LUKS2 + TPM2 protects disk data. Enrollment must happen separately on each installation.

## NVIDIA (experimental, signed CI)

The NVIDIA recipe builds RPM Fusion's open kernel modules for the exact embedded kernel, with NVIDIA userspace, 32-bit graphics libraries and VA-API support. RTX 3070 Ti supports open modules; actual driver loading and gaming still need physical testing. The neutral image remains our VM test target.

Fedora 45 RPM Fusion publishes two akmod source packages. The NVIDIA userspace requires the `nvidia-kmod` capability provided by regular `akmod-nvidia`, while the separate `akmod-nvidia-open` provides `nvidia-open-kmod`. The regular RPM Fusion spec bundles both source trees and supports the `%_with_kmod_nvidia_open 1` macro, which explicitly selects `kernel-open` independent of the CI host GPU. We install only the regular source package, exclude the separate open package, and require the resulting module's actual `Dual MIT/GPL` license. See the [driver spec](https://github.com/rpmfusion/xorg-x11-drv-nvidia/blob/master/xorg-x11-drv-nvidia.spec) and [kernel spec](https://github.com/rpmfusion/nvidia-kmod/blob/master/nvidia-kmod.spec). The dedicated NVIDIA subset remains temporarily enabled with RPM signature checks intact.

Fedora [bug 2459819](https://bugzilla.redhat.com/show_bug.cgi?id=2459819) documents the legacy OSTree akmod post-install hook attempting a root build in bootc containers. The NVIDIA build stages the akmods tools first, temporarily defers only NVIDIA's automatic post-install build calls, and restores the original package-owned helpers in the same layer. All RPM scriptlets remain enabled. The explicit `akmodsbuild --kernels ... --outputdir ...` build runs as the unprivileged `akmods` account after the persistent signing key is installed. The build inspects the exact kernel-specific RPM payload, installs that local RPM with DNF5, confirms the installed RPM identity, and checks actual module files as well as name-based lookup after `depmod`. On failure CI reports the installed package/module inventory and bounded compiler/RPM errors before cleaning transient files. Repository RPM signature checks are unchanged. The exact kernel, open license and detached signatures remain mandatory. Any failure prevents publication. The neutral recipe is unchanged.

A transient GHCR connection reset while fetching the BlueBuild CLI is unrelated to RPM Fusion or MOK signing. Retry the failed job from Actions if it recurs; do not change keys or disable signature checks.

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

After the two secrets are present, every trusted push to `development` builds both the hardware-neutral and NVIDIA images. A push without keys skips the NVIDIA build; a manually requested NVIDIA build without keys fails clearly. From Actions → bluebuild → Run workflow, select `development`, check the experimental NVIDIA build option, and run. Alternatively, run `gh workflow run build.yml --repo Grassy042/Kinoite --ref development -f build_nvidia=true`. This job does not execute for pull requests, even if opened from the development branch. Verify all trusted build code and third-party action dependencies before providing the signing key. The secret is mounted only for the NVIDIA script, which checks the certificate pair, compiles and checks the modules and their signer, deletes the copied key in the same build step, and retains the public certificate. A separate secret-free validation step verifies the required open-driver packages, exact kernel vermagic, module presence, and each module's detached cryptographic signature against the published certificate. The workflow pins BlueBuild's action revision; review its transitive dependencies before adding secrets. Build caches are not pushed by the action. Audit the resulting testing image/layers and CI logs before installing. Never use the NVIDIA image if a signing check failed.

Keep using the same key for subsequent builds; switching keys requires enrolling the replacement on each machine. Do not disable Secure Boot. Before switching an existing physical installation to the NVIDIA image, verify the image signature and bootable rollback. On the physical system, compare the public certificate fingerprint to the local certificate before enrollment (copy only the public DER file from the original machine if needed):

```bash
openssl x509 -inform DER -in ~/.local/share/kinoite-mok/MOK.der -noout -fingerprint -sha256
openssl x509 -inform DER -in /usr/share/kinoite/keys/nvidia-mok.der -noout -fingerprint -sha256
sudo mokutil --import /usr/share/kinoite/keys/nvidia-mok.der
```

Only import a matching, expected certificate. Reboot, confirm it physically in MOK Manager, then verify `mokutil --sb-state`, `modinfo -F signer nvidia`, and `nvidia-smi`. Keep the original deployment bootable. Actual firmware key enrollment always requires manual physical confirmation; Build 6.1 NVIDIA ISOs request the project certificate at installation. The first boot before MOK enrollment may have reduced graphics functionality or no usable NVIDIA display; enroll from the neutral deployment before switching when possible, using the verified public DER from the local key-generation directory. The TPM policy may require the recovery passphrase if Secure Boot policy changes. Never remove the existing LUKS recovery passphrase. For the VM without PCI passthrough, verify packages and module signatures rather than expecting nvidia-smi to detect hardware.

## Build 6.1 guided setup

After installing, open **Kinoite Security Setup** or run
`sudo kinoite-security-setup` from a console. The utility authenticates via
sudo, checks Secure Boot and pending shim requests, skips NVIDIA enrollment
on the neutral image, shows the exact public certificate fingerprint for
comparison, and offers a manual enrollment request only when the certificate
is not enrolled. It returns immediately after requesting a MOK so TPM setup
cannot happen until the next boot. Use the installer instructions for
pre-enrollment before first graphical boot on new NVIDIA hardware.
The wizard checks exact DER membership using mokutil export, not just the test-key exit code. It displays a final close prompt. The manual helper below also checks pending firmware state and NVIDIA MOK membership. The guided utility
detects only a unique LUKS2 sysroot; it refuses ambiguous or unsupported
layouts. Enrollment does not guarantee boot-time unlock until tested.
Existing TPM slots are never replaced automatically.

## TPM2

Install with LUKS2, Secure Boot, and a saved recovery passphrase. The first VM test confirmed TPM unlock after explicit PCR 7 enrollment. New installs are not enrolled automatically.

```bash
lsblk -o NAME,PATH,TYPE,FSTYPE,MOUNTPOINTS
# Replace /dev/EXAMPLE with the verified LUKS2 root partition; never guess.
sudo kinoite-tpm-enroll /dev/EXAMPLE
```

The helper verifies LUKS2, Secure Boot, existing TPM enrollment, a recovery password slot and user confirmation; systemd-cryptenroll authenticates the existing passphrase once before adding a TPM slot. It does not wipe an existing slot, change crypttab, or regenerate initramfs. Verify the installed system's crypttab/initramfs supports TPM unlocking and test a reboot with the passphrase available. A PCR 7 binding checks Secure Boot policy, not all boot components; changes to policy or keys can require the passphrase. Maintain a separate backup; don't remove recovery access.
