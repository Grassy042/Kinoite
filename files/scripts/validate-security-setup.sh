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
