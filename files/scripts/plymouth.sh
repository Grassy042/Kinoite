#!/usr/bin/env bash
set -euo pipefail
# Use Fedora's stock BGRT theme: firmware logo when supplied, spinner fallback.
# Do not change Secure Boot, TPM policy, or kernel command line.
test -f /usr/share/plymouth/themes/bgrt/bgrt.plymouth
plymouth-set-default-theme bgrt
test "$(plymouth-set-default-theme)" = bgrt
