#!/usr/bin/env bash
set -euo pipefail
# Use the Fedora-packaged BGRT theme unchanged. Verify RPM-owned artwork
# and geometry instead of patching position, colors or firmware logo.
theme=/usr/share/plymouth/themes/bgrt/bgrt.plymouth
test -f "$theme"
rpm -q plymouth-theme-spinner
# OCI layers may normalize file mtimes (RPM reports ".......T.").
# Ignore only modification time, not file digests, sizes, modes, ownership,
# symlink targets or missing files. No RPM installation policy is changed.
if ! result="$(rpm -V --noscripts --nodeps --nomtime plymouth-theme-spinner 2>&1)"; then
    printf '%s\n' "$result" >&2
    echo "Stock Plymouth theme verification failed" >&2
    exit 1
fi
echo "Stock Plymouth RPM file attributes verified (excluding mtimes)"
grep -Fx 'ModuleName=two-step' "$theme"
grep -Fx 'UseFirmwareBackground=true' "$theme"
plymouth-set-default-theme bgrt
test "$(plymouth-set-default-theme)" = bgrt
# The same theme configuration will be embedded by initramfs.sh.
