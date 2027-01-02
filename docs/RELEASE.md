# Build 6.3 — release candidate gate

Development only. No stable tags, release or main merge yet. Keep both
development image references and the existing Cosign and NVIDIA MOK keys.
Build 6.3 is a stabilization milestone, not a new versioning format.

## Acceptance

- [ ] Both CI jobs publish successfully; verify the exact digest and signature
  for each image, the 6.3 milestone label, and distinct numeric OCI version.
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
