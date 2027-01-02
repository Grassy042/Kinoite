# Fedora 45 composefs root mount migration (VM first)

This is the known upstream Fedora Atomic Desktops issue [2348934](https://bugzilla.redhat.com/show_bug.cgi?id=2348934), resolved for new Fedora 46 Anaconda installations in [2332319](https://bugzilla.redhat.com/show_bug.cgi?id=2332319). Existing installations need a migration. On an OSTree/composefs system, the deployment root is overlayfs and the physical Btrfs root is mounted at /sysroot. Applying Btrfs mount options from the old installer-created / entry to overlayfs fails. The bootc fstab generator may also adjust the old root entry, causing a stale-systemd-configuration warning.

**Do not mask systemd-remount-fs, disable fstab processing, change UUIDs, edit crypttab, remove any data mounts, or globally disable the read-only root.** The correction is to preserve physical-root mount options as kernel rootflags and only then remove the obsolete root fstab entry.

For the default encrypted Btrfs VM layout only, after Build 4 is installed:

```bash
sudo kinoite-migrate-rootflags
```

The helper verifies the OSTree boot, overlay root, real Btrfs root, filesystem UUID, root subvolume, default fstab options, booted kernel root and rootflags arguments, and absence of a pending deployment. It refuses custom or unexpected layouts rather than guessing.

1. If compression is absent from booted rootflags, the helper requests explicit confirmation, stages the new rootflags via rpm-ostree kargs, and leaves fstab unchanged. Reboot and make sure the system starts. Keep the recovery passphrase and a VM snapshot/independent backup available.
2. Run the helper again. It checks that the booted rootflags include compression and that /sysroot has the intended compression option. Only after confirmation does it back up fstab and comment out the obsolete / entry, preserving all other lines. It reloads systemd units. Reboot again.
3. Verify:

```bash
sudo bootc status
findmnt --mountpoint /sysroot -o TARGET,SOURCE,FSTYPE,OPTIONS
findmnt --mountpoint /var/home -o TARGET,SOURCE,FSTYPE,OPTIONS
systemctl --failed
sudo journalctl -b -u systemd-remount-fs.service --no-pager
sudo snapper -c home list
```

Check TPM unlock, Discover update detection, compression, and home/data mounts. If the helper refuses to proceed, send its diagnostic and use the upstream issue as the basis for a manual migration. Do not force the change. If fstab needs restoring, use the exact dated backup printed by the helper (from the affected deployment) and run systemctl daemon-reload before rebooting. Retain a bootable rollback deployment. The runtime helper is never run automatically, and installation-specific files are not baked into the image.


## Build 6.2–6.3.1 new ISO installations

The Kinoite ISO generator adds a late Anaconda non-chrooted post-install hook. It verifies both the physical /mnt/sysimage mount and the deployed /mnt/sysroot mount, and explicitly targets the physical OSTree sysroot. Only a
fresh offline default Btrfs installation with one verified BLS entry, a
matching filesystem UUID and the expected root subvolume/options is eligible.
The helper uses OSTree's installer kernel-argument command first and verifies
the resulting rootflags and all other arguments before backing up fstab and
commenting out the obsolete root line. Build 6.3.1 allows the expected OSTree
boot.0/boot.1 swap only when both references resolve to the same verified
physical deployment directory. Every other boot argument must be unchanged.
It does not touch crypttab, any other
mount, or deployed user preferences. An unrecognized installer mount,
custom layout, or verification failure retains the original fstab; review
`sudo cat /var/log/kinoite-install-rootflags.log` after boot. Use the runtime
two-step helper above if the installer skipped the migration. The new hook
must be tested in a disposable VM before relying on it on real hardware.

## Existing 6.3 installs

On the tested 6.3 VM, the offline helper successfully set compression in
rootflags but declined to modify fstab because the new BLS boot reference
differed. The image update deliberately does not rewrite a site's fstab.
For an affected existing VM, take a snapshot, keep the LUKS recovery
passphrase and run the guarded runtime helper described above after boot.
It can skip directly to step 2 if the current rootflags and actual Btrfs
compression are verified. Reboot and check all mounts before declaring
success. Never force the migration on an unexpected layout.
