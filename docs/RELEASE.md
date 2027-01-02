# Build 6.3.1 — release candidate gate

Development only. No stable tags, release or main merge yet. Keep both
development image references and the existing Cosign and NVIDIA MOK keys.
Build 6.3.1 is a stabilization milestone, not a new versioning format.

## Acceptance

- [ ] Both CI jobs publish successfully; verify the exact digest and signature
  for each image, the 6.3.1 milestone label, and distinct numeric OCI version.
- [ ] Fresh standard and NVIDIA ISOs: compare checksum and installed digest,
  verify the signed update origin, Kinoite installer, encrypted disk, and
  account creation. Stock KDE splash during initial account creation is OK.
- [ ] Standard laptop: Secure Boot, TPM unlock with recovery passphrase
  retained, Wi-Fi, Bluetooth, sound, displays and suspend/resume.
- [ ] NVIDIA desktop: verify existing MOK fingerprint, enrollment before
  TPM, Secure Boot, actual driver loading, native Steam, 32-bit libraries,
  video acceleration and reboot. See SECURITY.md.
- [ ] Discover detects and stages a distinct signed update; boot the new
  deployment and verify TPM, then boot a rollback and verify recovery.
  Generic update name/icon and unknown size are upstream cosmetic limits.
- [ ] Home Snapper snapshot and file restore; independent Vorta backup.
- [ ] Existing desktop settings survive an update; new user gets the
  intended defaults. G502 Hub and EasyEffects work; no forced Waywallen
  autostart. Default Flatpaks install and notifications settle.
- [ ] Check system and user failed services, Btrfs mounts, reboot/shutdown.

### VMM

The common recipe includes QEMU/KVM, libvirt, UEFI firmware and swtpm. The
image build checks that all required packages and commands are present and
enables modular sockets without starting VMs in CI. On the installed host:

```bash
rpm -q virt-manager qemu-kvm libvirt-daemon-kvm libvirt-client
for socket in virtqemud virtnetworkd virtstoraged virtlogd virtlockd; do
  systemctl is-enabled "$socket.socket"
done
virsh -c qemu:///system list --all
virsh -c qemu:///system net-list --all
```

Open VMM, connect to QEMU/KVM system, and create a disposable VM with the
default network and a local disk. If the connection is absent, add it via
File > Add Connection. Use normal polkit authentication; do not weaken
permissions or run the GUI as root. A guest may lack nested KVM support;
test actual acceleration on physical hardware. The build cannot verify
runtime libvirt networking or VM creation.

## Promotion (separate approved change)

Once both variants pass, review the current main branch and explicitly
configure stable image references, branch conditions for both signed jobs,
scheduled builds, and the ISO helper's stable channel. Verify that stable
and development remain separate and keep the same signing keys. A merge
alone is not sufficient: the current NVIDIA job is development-only and
ISO generation explicitly targets development. Test stable image digests,
signatures, install and update paths before publishing the v1.0.0 release.
Document personal-use branding and check Fedora trademark and artwork
permissions before public distribution (see BRANDING.md). Do not claim
official Fedora endorsement. No downstream Discover patch is planned.

## 6.3.1 targeted regression follow-up

- [ ] Fresh ISO installer log confirms root migration; no active obsolete
  root line, physical root compression preserved, other mounts unchanged.
- [ ] Existing 6.3 VM updates successfully; fstab remains per-machine.
  Use the guarded runtime migration only if still needed.
- [ ] Early boot no longer reports unknown groups from tmpfiles/udev.
  The shared initramfs build includes Fedora bootc's
  [altfiles approach](https://forge.fedoraproject.org/iot/base-images/src/commit/c80884c45d655ae6d4b8bed0076c851c312e8a6f/minimal/initramfs.yaml)
  (RHEL-49590). A late dracut module also fills the early /etc/group
  from image-resolved system IDs, preserving existing entries. Validation
  checks real NSS lookups inside the extracted archive instead of assuming
  that its nsswitch.conf matches the installed system. No installed group
  database or permissions are modified.
  Re-evaluate this workaround when the Fedora base supplies it by default.
- [ ] Verify boot flag, boot menu and manual rollback. The observed
  grub-boot-success user service fails to write on a read-only /boot.
  OSTree intentionally supports read-only /boot and temporarily remounts
  it for bootloader updates. No safe upstream-compatible automatic boot
  flag correction has been verified, so this build does not remount /boot
  permanently, disable the service, change boot policy or claim the flag
  is fixed. Treat this as an unresolved release acceptance item.
- [ ] Default nested libvirt network may be inactive when the guest is
  already on 192.168.122.0/24; use a non-overlapping network for a nested
  VM test, or test on physical hardware. Do not rewrite users' networks.
- [ ] Check Snapper timeline creation and file restore; the observed
  SELinux daemon-reload denial remains unmodified pending runtime tests.
  Do not relax SELinux or add broad policy exceptions.
