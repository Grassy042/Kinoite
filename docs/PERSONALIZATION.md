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

## Build 5: new-account defaults

Both development images share the same personalization. On account creation,
the installer/useradd seeds /etc/skel: Fedora Dark with the exported palette
and blue accent, Dolphin preferences, one virtual desktop, translucent windows,
Konsole's Zsh profile, Zsh keybindings, Starship prompt and Fastfetch. Fzf and
the Zsh plugins are installed in the image. The dark theme follows the normal
Fedora wallpaper behavior; no local wallpaper or lock screen path is copied.

The default Fedora Plasma layout is extended by a build-time script, not by
copying a saved appletsrc. It retains upstream widgets and sets a bottom
floating 46px panel with Dolphin, Brave, native Steam and Discord
pinned without activity restrictions. Flatpaks may only resolve their icons
after online installation. Existing layouts are not reset by OS updates.
Tray hidden-item preferences are left to the user rather than writing into a
dynamically allocated tray containment.

EasyEffects is a native RPM. Its new-account settings include the exported
output chain (autogain bypassed, bass enhancer, nine-band stereo EQ and limiter
defaults), startup in the background, and the system default input/output
devices. The export did not contain a saved EasyEffects preset file; no
nonexistent preset is referenced. These settings do not select a specific
headset, microphone or sound card. Adjust EQ for each device as needed.
Waywallen remains an installed Flatpak and is not forced to autostart.
AeroThemePlasma is intentionally out of scope.

Existing accounts keep their own home settings, including their previous
EasyEffects and Zsh configuration. There is no login migration or background
rewrite. To test a fresh install without losing the existing VM account, create
a new test user with a home directory (for example, sudo useradd -m build5test
and sudo passwd build5test), then log into Plasma as that account. The initial
setup UI can override preferences if you choose different options. Wait for
the system Flatpak installation to finish before checking the pins. Verify
EasyEffects is in the tray and that the output effects match the configured
chain. Run zsh -n ~/.zshrc and open Konsole; check Starship and Fastfetch.
Check an existing user's layout, shell settings and audio config remain intact
after updating. The new-user test is separate from the NVIDIA/Secure Boot,
TPM and Snapper regression tests in the other documentation.

See [Build 5.2 branding and Discover limitations](BRANDING.md) for the desktop branding regression checklist.
