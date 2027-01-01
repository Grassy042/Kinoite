# Standalone installation and VM tests

Development image: `ghcr.io/grassy042/kinoite-testing:latest`. Do not install on your main computer until the build, signature and VM tests succeed.

## Generate an offline installer

On Fedora, install BlueBuild CLI using the official guide https://blue-build.org/how-to/install-cli/ and ensure Podman and adequate disk space are available. Verify the published image with the repository's trusted public key:

```bash
cosign verify --key cosign.pub ghcr.io/grassy042/kinoite-testing:latest
sudo bluebuild generate-iso --iso-name kinoite-testing.iso image ghcr.io/grassy042/kinoite-testing:latest
```

This is BlueBuild's documented ISO mechanism. It embeds the OS image, not the Flatpaks. It has not yet been exercised against the new Fedora Remix preview; check Anaconda, LUKS2, user creation, actual bootc image reference and offline behavior. If the image tag changes between verification and creation, reverify the installed digest. Do not assume Ventoy or Secure Boot compatibility until tested.

## Virt-Manager

Create a disposable Q35 VM with UEFI/OVMF, 8 vCPUs, 8 GB RAM, 80–100 GB disk, Virtio graphics/network, emulated TPM 2.0. Test with Secure Boot enabled. Install onto the **VM virtual disk only**. Test encrypted installation, graphical login, native Discover, application autoinstall after networking, updates, reboot and rollback.

```bash
bootc status
rpm-ostree status
```

If the installer didn't set up signature enforcement for subsequent updates, verify the image and use the following before relying on it:

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/grassy042/kinoite-testing:latest
sudo systemctl reboot
```

Check `bootc status` and test Discover image updates explicitly. If Discover cannot stage the custom OCI image, use `sudo bootc upgrade` and reboot. Retain an older bootable deployment and test `bootc rollback` in the VM.

## Filesystem and software

Use bootc for the OS, Discover for Flatpaks, and the repository for native packages. Snapper is intended for data subvolumes only (e.g. a Btrfs home subvolume), not atomic OS rollback. Keep independent Vorta backups. No device-specific encryption/boot configuration is baked in.
