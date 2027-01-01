# Build 6 release candidate: standalone installation

Development image references:
- Standard: `ghcr.io/grassy042/kinoite-testing:br-development-45`
- NVIDIA: `ghcr.io/grassy042/kinoite-nvidia-testing:br-development-45`

These are personal testing images, not official Fedora products. Do not install
on important hardware until clean VM installations, recovery and physical GPU
tests pass. Back up all important data before repartitioning.

## Generate both offline ISOs

On the Fedora build PC, check out development. Install the BlueBuild CLI
([official guide](https://blue-build.org/how-to/install-cli/)), Cosign, Skopeo,
Podman and OpenSSL, and ensure enough disk space. Use the trusted repository
`cosign.pub` (verify it independently if necessary). Wait until **both** Build 6
image jobs have published successfully before running:

```bash
git switch development
git pull --ff-only
bash scripts/generate-iso.sh standard
bash scripts/generate-iso.sh nvidia
```

The helper explicitly selects `--variant kinoite` in BlueBuild's
[ISO generator](https://blue-build.org/how-to/generate-iso/) (which uses
build-container-installer). This is the supported installer variant option,
rather than patching Anaconda binaries or the installed OS. The actual
Anaconda product name, stock logo, welcome screen and installation paths
still require VM verification. If the CLI doesn't expose that option, the
script fails; don't silently fall back to Sway. Full custom Anaconda artwork
and an integrated enrollment spoke are not implemented.

The script verifies the source image digest against the repository's public
Cosign key, checks the version label, checks for tag changes around the build,
and writes versioned ISO files, a SHA-256 checksum and a source manifest
(`.image`) to `output/`. For NVIDIA, it also exports a **public** certificate
sidecar from the verified OCI image. No private key is required.
The installer uses a tag so the installed system can track normal updates;
the pre/post-build checks do not make a tag immutable. Verify the installed
digest against the manifest and signed update policy before accepting the ISO.
A checksum verifies transfer integrity, not provenance; keep it and the
source manifest on trusted storage. The ISO files are generated locally,
not published by the container-image workflow.

```bash
cd output
sha256sum -c kinoite-<variant>-<version>.iso.sha256
```

Replace the placeholders with the actual filename. Flash the ISO using Fedora
Media Writer or attach it **as read-only CD-ROM** in VMM. No automatic
partitioning or secrets are baked into the ISO. The installer embeds the
OS image, not Flatpaks; network is needed to fetch those after installation.

## NVIDIA: prepare Secure Boot first

On an already-installed machine with the matching project's MOK enrolled,
no repeat enrollment is needed. Check with
`sudo mokutil --test-key /path/to/verified/nvidia-mok.der`.

On new hardware: prefer enrolling the independently verified public certificate
**before installing** using the existing Fedora system or a trusted
Secure Boot-capable Fedora live environment with mokutil. Copy only the
public DER sidecar to accessible removable storage. Compare its SHA-256
fingerprint to the original certificate from the key-generation machine
(as in [SECURITY.md](SECURITY.md)), then request enrollment:

```bash
openssl x509 -inform DER -in /path/to/verified/nvidia-mok.der -noout -subject -fingerprint -sha256
sudo mokutil --import /path/to/verified/nvidia-mok.der
```

Choose your own temporary password. Reboot through Fedora's shim, confirm
the expected MOK in MokManager, then check it is enrolled. Do not enroll
unknown keys (the generator may offer its own unrelated certificate).
Save the LUKS recovery passphrase of any existing encrypted OS first;
firmware trust changes may invalidate its TPM policy.

If no earlier Fedora system is available, install with LUKS and **do not
enroll TPM yet**. On the installed system, run the Security Setup launcher.
If NVIDIA graphics are unavailable, use a text console (Ctrl+Alt+F3) and
run `sudo kinoite-security-setup`. If that console is unusable, return to
trusted live media and enroll the verified certificate there. The integrated
Anaconda enrollment UI is not yet implemented; no universal first-boot
graphics fallback has been validated.

## After installation: Security Setup

Open **Kinoite Security Setup** in the application launcher (or use
`sudo kinoite-security-setup` in a terminal). It opens an interactive
Konsole session with sudo authentication. It checks Secure Boot, pending
MOK requests, NVIDIA certificate and the encrypted sysroot, and prompts
before any enrollment. It never disables Secure Boot, clears firmware keys,
stores a password, guesses a disk, or deletes an existing LUKS slot.

- NVIDIA: if its exact certificate is missing, verify its fingerprint and
  choose ENROLL, then reboot and confirm in MokManager. Reopen the utility.
- Standard: skips NVIDIA enrollment.
- TPM: once MOK state is settled, it detects a single encrypted LUKS2 root
  and delegates to the existing passphrase-checking TPM helper. An existing
  TPM slot is left untouched. TPM enrollment is optional and uses PCR 7.
  Keep the recovery passphrase; verify keyslot and actual automatic unlocking
  by reboot. The helper does not rewrite crypttab/initramfs or change keyslots
  other than adding the new token. Complex layouts are deliberately refused.
  If unlocking fails, use the recovery passphrase and investigate before
  attempting any replacement enrollment.

## Acceptance tests (before main)

Use disposable Q35 VMs with UEFI/OVMF, Secure Boot, virtual TPM2, a separate
virtual disk and a snapshot. Test both ISO variants separately.

- Check Anaconda identity (Kinoite, not Sway), manual partitioning, LUKS2,
  user creation, offline boot, and that no unexpected MOK is accepted.
- Compare `sudo bootc status` and `rpm-ostree status` with the ISO manifest.
  Ensure the installed variant tracks its own development tag and the
  signature policy is enforced (`ostree-image-signed:docker://...`).
  If installer policy is not correct, do not declare the ISO ready; verify
  the image and switch to the signed policy as documented below.
- Check the normal KDE login, new-user panel, Fastfetch (logo + hardware),
  About this System, G502, EasyEffects, Discover and eventual Flatpaks.
- Test MOK cancellation, already-enrolled, standard image skip, TPM skip,
  successful TPM enrollment and passphrase recovery. Never clear physical
  TPM keys merely for a test. A VM without GPU passthrough cannot validate
  actual NVIDIA acceleration.
- On the RTX 3070 Ti, check `mokutil --sb-state`, `modinfo -F signer nvidia`,
  `nvidia-smi`, Steam and video acceleration. Test automatic TPM unlocking
  after a normal signed update and retain a bootable rollback.
- Stage a new image using Discover or `sudo bootc upgrade`, reboot,
  verify distinct digest, then exercise rollback. Verify Snapper restore
  separately (home data) and independent Vorta backups. Check Plymouth on
  physical firmware too.

Only on a disposable test system, if the installer did not configure the
signed policy, verify the correct image and use (standard example):

```bash
cosign verify --key cosign.pub ghcr.io/grassy042/kinoite-testing:br-development-45
sudo bootc switch --enforce-container-sigpolicy ghcr.io/grassy042/kinoite-testing:br-development-45
sudo reboot
```

For NVIDIA use the NVIDIA reference instead. Do not switch variants without
planning hardware support and MOK enrollment. No new ISO is required for
ordinary updates. See [FILESYSTEM.md](FILESYSTEM.md) for the guarded Fedora 45
Btrfs root migration; OS rollback and data snapshots are distinct.
