#!/usr/bin/env bash
set -euo pipefail
# Apply only after installing RPM Fusion's NVIDIA package. System-wide
# autostart still respects user-local desktop overrides and Hidden settings.
file=/etc/xdg/autostart/nvidia-settings-user.desktop
test -f "$file"
test "$(grep -Fxc 'Exec=nvidia-settings -l' "$file")" = 1
sed -i 's|^Exec=nvidia-settings -l$|Exec=/usr/libexec/kinoite/nvidia-settings-autostart|' "$file"
grep -Fx 'Exec=/usr/libexec/kinoite/nvidia-settings-autostart' "$file"
test -x /usr/libexec/kinoite/nvidia-settings-autostart
