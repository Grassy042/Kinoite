# Build 6.3.1 release candidate: standalone installation

Development image references:
- Standard: `ghcr.io/grassy042/kinoite-testing:br-development-45`
- NVIDIA: `ghcr.io/grassy042/kinoite-nvidia-testing:br-development-45`

These are personal testing images, not official Fedora products. Do not install
on important hardware until clean VM installations, recovery and physical GPU
tests pass. Back up all important data before repartitioning.

## Generate both offline ISOs

On a mutable Fedora build PC, check out development. Install the host tools and, if VM testing on this PC, the full virtualization group:

```bash
sudo dnf install skopeo podman openssl
sudo dnf install @virtualization edk2-ovmf swtpm swtpm-tools
sudo systemctl enable --now virtqemud.socket virtnetworkd.socket virtstoraged.socket virtlogd.socket virtlockd.socket
virsh -c qemu:///system list --all
```

Install Cosign
([official Sigstore installation guide](https://docs.sigstore.dev/cosign/system_config/installation/)),
Skopeo, Podman and OpenSSL, and ensure enough disk space. The helper prints
missing dependencies and progress instead of exiting silently. BlueBuild CLI
is no longer required for generating an ISO; the helper invokes the same
underlying [build-container-installer](https://github.com/JasonN3/build-container-installer/tree/v1.5.0)
directly with its Kinoite variant and explicit certificate configuration.
Use the trusted repository `cosign.pub`. Wait until the desired Build 6.3.1 image job has published successfully before running the matching command:

```bash
git switch development
git pull --ff-only
bash scripts/generate-iso.sh standard
bash scripts/generate-iso.sh nvidia
```

The builder version is locked to v1.5.0 and its resolved digest is recorded.
It runs a privileged container, as BlueBuild's generator did; only use this
trusted builder on your build PC. Anaconda retains the stock Kinoite variant.
No custom installer binaries, PLM modifications or automatic partitioning.

The script verifies the source image digest against the repository's public
Cosign key, checks the signed image milestone (6.3.1) and version label, checks for tag changes around the build,
and writes versioned ISO files, a SHA-256 checksum and a source manifest
(`.image`) to `output/`. For NVIDIA, it also exports a **public** certificate
sidecar from the verified OCI image. If the original public MOK is present
under ~/.local/share/kinoite-mok/MOK.der, the helper compares exact bytes.
No private key is required. The image payload is fetched by the verified
digest while the installed update reference remains the development tag.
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

The generated NVIDIA ISO contains the verified **public** project MOK and
uses the builder's standard post-install MokManager enrollment request. The
standard ISO explicitly supplies no MOK (no Universal Blue certificate).
The temporary confirmation code is in the NVIDIA ISO's `.mok-password`
sidecar. It is also embedded in the installer and is not a secret; never use
a disk or account password as the MOK confirmation code.

Compare the public certificate fingerprint with the original MOK.der before
installing. Keep a verified recovery passphrase for any encrypted OS.
On the first installed boot, confirm only the matching project certificate
in MokManager with the sidecar code. Do not accept an unrelated key. If the
firmware prompt is absent, use Security Setup on the installed OS (or enroll
the verified public DER from trusted Fedora live media with
`sudo mokutil --import /path/to/nvidia-mok.der`). The upstream installer
request is best-effort; actual firmware enrollment requires manual
confirmation. Already-enrolled systems do not need to enroll again.
**Complete MOK enrollment before TPM enrollment.**

On the installed NVIDIA system check actual membership:

```bash
sudo /usr/libexec/kinoite/check-mok /usr/share/kinoite/keys/nvidia-mok.der
```

Do not rely only on the exit status of mokutil --test-key. The helper checks
its exact response and independently compares the exported enrolled DER.
If graphics are unavailable before enrollment, use a text console
(Ctrl+Alt+F3) or a trusted live Fedora environment. No universal fallback
has been verified on physical hardware.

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
  and delegates to the TPM helper, which authenticates once using systemd-cryptenroll. An existing
  TPM slot is left untouched. TPM enrollment is optional and uses PCR 7.
  Keep the recovery passphrase; verify keyslot and actual automatic unlocking
  by reboot. The utility displays an explicit final message and Enter closes its launcher window. The helper does not rewrite crypttab/initramfs or change keyslots
  other than adding the new token. Complex layouts are deliberately refused.
  If unlocking fails, use the recovery passphrase and investigate before
  attempting any replacement enrollment.

## Acceptance tests (before main)

See [RELEASE.md](RELEASE.md) for the release gate, including the libvirt
checks and both physical hardware variants.

Use disposable Q35 VMs with UEFI/OVMF, Secure Boot, virtual TPM2, a separate
virtual disk and a snapshot. Test both ISO variants separately.

- Check Anaconda identity (Kinoite, not Sway), manual partitioning, LUKS2,
  user creation, offline boot, and that no unexpected MOK is accepted.
- Compare `sudo bootc status` and `rpm-ostree status` with the ISO manifest.
  Ensure the installed variant tracks its own development tag and the
  signature policy is enforced (`ostree-image-signed:docker://...`).
  If installer policy is not correct, do not declare the ISO ready; verify
  the image and switch to the signed policy as documented below.
- Check first-login hostname, Flatpak service state (all six apps; no manual directory creation), standard BGRT geometry with the white wordmark, and default post-login Kinoite splash and its System Settings preview. Check user failed services; the NVIDIA settings autostart should skip the no-GPU VM.
- Check the normal KDE login, new-user panel, Fastfetch (logo + hardware and physical sysroot disk),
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
ordinary updates. Fresh ISO installations attempt the guarded offline Btrfs root migration; check /var/log/kinoite-install-rootflags.log and the booted mounts. See [FILESYSTEM.md](FILESYSTEM.md) for the guarded Fedora 45
Btrfs root migration; OS rollback and data snapshots are distinct.
