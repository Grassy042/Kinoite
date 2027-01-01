#!/usr/bin/env bash
set -euo pipefail
# Use the Fedora-packaged BGRT theme unchanged. Verify RPM-owned artwork
# and geometry instead of patching position, colors or firmware logo.
theme=/usr/share/plymouth/themes/bgrt/bgrt.plymouth
test -f "$theme"
rpm -q plymouth-theme-spinner
# rpm -V may report unrelated files or disabled verification for other paths.
# Fail for any changed/missing BGRT/spinner theme files; never silently ignore
# an RPM verification error without diagnostics.
if ! result="$(rpm -V --noscripts --nodeps plymouth-theme-spinner 2>&1)"; then
    printf '%s\n' "$result"
    if [[ -z "$result" ]] || grep -Eq '(/usr/share/plymouth/themes/(bgrt|spinner)(/|$)|^error:)' <<<"$result"; then
        echo "Stock Plymouth theme verification failed" >&2
        exit 1
    fi
fi
grep -Fx 'ModuleName=two-step' "$theme"
grep -Fx 'UseFirmwareBackground=true' "$theme"
plymouth-set-default-theme bgrt
test "$(plymouth-set-default-theme)" = bgrt
# The same theme configuration will be embedded by initramfs.sh.
