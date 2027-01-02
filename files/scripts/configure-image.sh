#!/usr/bin/env bash
set -euo pipefail
# Keep the RPM database for Discover's rpm-ostree backend while avoiding PackageKit RPM browsing.
# Discover backend is packaged separately; don't remove PackageKit itself (other tools may use it).
if rpm -q plasma-discover-packagekit >/dev/null 2>&1; then
    dnf5 -y remove --no-autoremove plasma-discover-packagekit
fi
# Use distro libvirt socket activation. Users authenticate as needed; don't weaken access policy.
# Required on both images, even if the build host doesn't expose /dev/kvm.
# Enable rather than start daemons in the image builder; the installed host
# starts the sockets on boot. Fail CI rather than ship a frontend-only VMM.
rpm -q virt-manager qemu-kvm libvirt-client libvirt-daemon-kvm \
    libvirt-daemon-driver-qemu libvirt-daemon-driver-network \
    libvirt-daemon-driver-storage-core libvirt-daemon-config-network \
    edk2-ovmf swtpm swtpm-tools
command -v virsh
command -v virt-manager
sockets=(virtqemud.socket virtnetworkd.socket virtstoraged.socket virtlogd.socket virtlockd.socket)
systemctl enable "${sockets[@]}"
for socket in "${sockets[@]}"; do
    if [[ "$(systemctl is-enabled "$socket")" != enabled ]]; then
        echo "Required virtualization socket not enabled: $socket" >&2
        exit 1
    fi
done
# All default Flatpaks are system-scoped. Suppress stale per-user provisioning
# on upgraded deployments without deleting user-installed apps or remotes.
systemctl --global mask user-flatpak-setup.timer
# Seed only a new, suitable home subvolume on the installed host, never at build time.
systemctl enable kinoite-snapper-home.service
# Catch a missing base-image command before publishing.
command -v bootc
command -v plasma-discover
command -v systemd-cryptenroll
dnf5 clean all
