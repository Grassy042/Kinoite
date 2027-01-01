#!/usr/bin/env bash
set -euo pipefail
# Use Fedora's packaged spinner instead of a firmware-logo-centric BGRT theme.
# Do not change Secure Boot, TPM policy, or kernel command line.
test -f /usr/share/plymouth/themes/spinner/spinner.plymouth
plymouth-set-default-theme spinner
test "$(plymouth-set-default-theme)" = spinner
