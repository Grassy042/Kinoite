# Personal Kinoite

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="files/system/usr/share/kinoite/branding/kinoite-wordmark-white.svg">
  <img alt="Fedora Kinoite" src="files/system/usr/share/kinoite/branding/kinoite-wordmark.svg" width="320">
</picture>

A personal Fedora KDE Atomic desktop image, managed declaratively with BlueBuild, bootc and GitHub Actions. The base is the Fedora Atomic Desktops SIG's KDE Remix preview (Fedora 45), **not** Aurora, Bazzite or Universal Blue. Its upstream status is preview, so test it and monitor Fedora's migration to official bootable desktop containers. Keep native KDE Discover and Konsole.

This is an unofficial modified Fedora-based image, not endorsed by Red Hat or the Fedora Project. Fedora and Fedora Remix are trademarks of Red Hat, Inc. The development desktop tests user-supplied Kinoite branding; see [branding and trademark caveats](docs/BRANDING.md) before public release.

## Development status

`main` is the original template until the development image is proven; this branch builds a separate testing image:

- `ghcr.io/grassy042/kinoite-testing:br-development-45` — common image for VM and hardware-neutral tests
- `ghcr.io/grassy042/kinoite-nvidia-testing:br-development-45` — separate experimental NVIDIA recipe, requires signing secrets; automatically rebuilt on trusted development pushes after MOK secrets are configured

See [Actions](https://github.com/Grassy042/Kinoite/actions). Neither image should be considered production-ready until tested. Stable promotion will be separate.

## Configuration

Build 6.3.1 addresses the observed installer boot-reference swap and missing initramfs NSS account maps. Build 6.3 was the initial final development release candidate: it requires the complete libvirt backend and validates socket activation in both images. Build 6.2 improved fresh installs: verified NVIDIA MOK requests, guarded default Btrfs root migration targeting the physical sysroot, Flatpak state creation, and revised boot/login splash branding and hardware-conditional NVIDIA settings autostart. See the installation guide. Both image variants are still pre-release.

The main recipe in `recipes/recipe.yml` imports modules for desktop, repositories/codecs, terminal, gaming, virtualization, recovery, audio, hardware, security and Flatpaks. Native Steam, Virt-Manager, EasyEffects, G502 Hub and system dependencies are built into the image. Everyday apps including Brave, Discord, Surfshark, Waywallen, Vorta and ProtonPlus are declared by the Flatpak module and downloaded after deployment.

The pinned G502 Hub release is installed with upstream device permission rules. Its optional game LIGHTSYNC DLL bridge is not built yet. No per-host secrets or user settings are committed. The default Flatpak module is patched to notify only for missing app IDs (plain application IDs only). Plymouth uses a clone of Fedora's packaged BGRT theme (manufacturer firmware logo, stock spinner, white Kinoite wordmark); the initramfs includes Plymouth and TPM support. Firmware and installer branding are separate.

## Installation and operation

- [Standalone offline ISO and VM tests](docs/INSTALLATION.md)
- [Image signing, NVIDIA MOK, TPM and disk encryption](docs/SECURITY.md)
- [Desktop, terminal, audio and Waywallen personalization](docs/PERSONALIZATION.md)
- [Branding and Discover limitations](docs/BRANDING.md)
- [Guarded Fedora 45 root mount migration](docs/FILESYSTEM.md)
- [Release candidate acceptance and stable promotion](docs/RELEASE.md)

Verify any published image before use:

```bash
cosign verify --key cosign.pub ghcr.io/grassy042/kinoite-testing:br-development-45
```

A successful VM install has confirmed the baseline image, LUKS2/TPM2 unlock, signed bootc switch, native packages and the default system Flatpaks. A distinct signed image update, TPM unlock after the update, G502 Hub launcher icon, and automatic home Snapper retention/timers have also passed the VM test. Discover update detection and graphical installation, and manual home snapshot creation have passed. Rollback boot and snapshot restore still need testing.

Updates: `sudo bootc upgrade`, then reboot. Discover manages Flatpaks and uses its rpm-ostree backend to inspect OCI version labels via skopeo. CI stamps both OCI version labels with a numeric UTC build version (`45.YYYYMMDD.HHMMSS`) instead of inheriting the base image version. For local builds, run `bash scripts/stamp-image-version.sh` before BlueBuild. Discover successfully detected and staged a new image in the VM. Its native backend uses the OSTree stateroot name (often `default`) for the update title and a hardcoded icon and unknown size; branding improves os-release and OCI metadata without renaming the deployed stateroot or patching KDE. Do not layer RPMs on the host. All system-level additions go in the appropriate recipe module.
