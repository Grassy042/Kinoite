#!/usr/bin/env bash
set -euo pipefail
# Keep the RPM database for Discover's rpm-ostree backend while avoiding PackageKit RPM browsing.
# Discover backend is packaged separately; don't remove PackageKit itself (other tools may use it).
if rpm -q plasma-discover-packagekit >/dev/null 2>&1; then
    dnf5 -y remove --no-autoremove plasma-discover-packagekit
fi
# Use distro libvirt socket activation. Users authenticate as needed; don't weaken access policy.
if [[ -e /usr/lib/systemd/system/virtqemud.socket ]]; then
    systemctl enable virtqemud.socket virtlogd.socket virtnetworkd.socket
fi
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
