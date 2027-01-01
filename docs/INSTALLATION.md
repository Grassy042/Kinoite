# Offline ISO and VM validation

Development image: `ghcr.io/grassy042/kinoite-testing:br-development-45`. NVIDIA testing image: `ghcr.io/grassy042/kinoite-nvidia-testing:br-development-45` (only available when signed CI succeeds). Do not install on important hardware until VM and physical GPU tests pass.

## Generate an offline installer

From the repository checkout on Fedora, install the BlueBuild CLI using https://blue-build.org/how-to/install-cli/ and ensure Podman and sufficient free space are available. Verify the image against the trusted repository public key, then build the ISO:

```bash
cosign verify --key cosign.pub ghcr.io/grassy042/kinoite-testing:br-development-45
sudo bluebuild generate-iso --iso-name kinoite-testing.iso image ghcr.io/grassy042/kinoite-testing:br-development-45
```

The current BlueBuild installer has been tested in a VM. Installer branding may differ from the deployed KDE desktop, and it may request an unrelated MOK; do not enroll unexpected keys. The installer is a separate artifact and is not yet custom-branded. Review [SECURITY.md](SECURITY.md) for the NVIDIA image certificate and TPM setup.

## Virt-Manager

Use a disposable Q35 VM, UEFI/OVMF, Secure Boot, a virtual TPM2, and a separate virtual disk. Test LUKS2, login, default system Flatpaks after networking, signed updates, reboot, rollback, and snapshots. Keep a VM snapshot before testing filesystem changes. If required, verify the image and switch to the signed policy:

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/grassy042/kinoite-testing:br-development-45
sudo reboot
```

After a new image publishes, use Discover to detect and stage the update, or `sudo bootc upgrade` and reboot. Verify with `sudo bootc status` and `rpm-ostree status`. No new ISO is needed for an image update.

See [FILESYSTEM.md](FILESYSTEM.md) for the guarded default Btrfs-root migration on existing Fedora 45 installations. Snapper is for home data, not atomic OS rollback. Keep independent backups.
