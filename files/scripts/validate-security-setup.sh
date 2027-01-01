#!/usr/bin/env bash
set -euo pipefail
for cmd in sudo konsole mokutil openssl findmnt lsblk btrfs cryptsetup systemd-cryptenroll; do
    command -v "$cmd"
done
for helper in kinoite-security-setup kinoite-tpm-enroll; do
    test -x "/usr/bin/$helper"
    bash -n "/usr/bin/$helper"
done
test -s /usr/share/applications/kinoite-security-setup.desktop
for helper in check-mok check-mok-pending security-setup-window; do
    test -x "/usr/libexec/kinoite/$helper"
    bash -n "/usr/libexec/kinoite/$helper"
done
test -s /usr/lib/systemd/system/system-flatpak-setup.service.d/10-kinoite-state.conf
test -s /usr/lib/tmpfiles.d/kinoite-fedora-third-party.conf
