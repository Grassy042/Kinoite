#!/usr/bin/env bash
set -euo pipefail
# Preserve the RPM-owned BGRT and Breeze themes. Only the cloned assets differ.
base=/usr/share/plymouth/themes
target="$base/kinoite-bgrt"
test ! -e "$target"
install -d "$target"
# The packaged watermark can be an optional distro-artwork symlink.
# Skip it entirely rather than dereferencing or overwriting a shared asset.
shopt -s dotglob nullglob
for asset in "$base/spinner/"*; do
    [[ "${asset##*/}" == watermark.png ]] && continue
    cp -aL "$asset" "$target/"
done
shopt -u dotglob nullglob
python3 - "$base/bgrt/bgrt.plymouth" "$target/kinoite-bgrt.plymouth" <<'PY'
import pathlib, re, sys
source, dest = map(pathlib.Path, sys.argv[1:])
text = source.read_text()
assert "ModuleName=two-step" in text and "UseFirmwareBackground=true" in text
text, count = re.subn(r"(?m)^ImageDir=.*$", "ImageDir=/usr/share/plymouth/themes/kinoite-bgrt", text)
assert count == 1
# Leave every firmware, spinner, dialog and watermark geometry setting intact.
dest.write_text(text)
PY
rsvg-convert --width=200 --output="$target/watermark.png" /usr/share/kinoite/branding/kinoite-wordmark-white.svg
test -s "$target/watermark.png"
plymouth-set-default-theme kinoite-bgrt
test "$(plymouth-set-default-theme)" = kinoite-bgrt

# KDE's documented splash-only LookAndFeel package; no PLM or global theme changes.
python3 /usr/libexec/kinoite/install-plasma-splash.py
preview=/usr/share/plasma/look-and-feel/org.grassy042.kinoite.splash/contents/previews
rsvg-convert --output="$preview/splash.png" "$preview/splash.svg"
test -s "$preview/splash.png"
install -d /etc/xdg
kwriteconfig6 --file /etc/xdg/ksplashrc --group KSplash --key Engine KSplashQML
kwriteconfig6 --file /etc/xdg/ksplashrc --group KSplash --key Theme org.grassy042.kinoite.splash
test "$(kreadconfig6 --file /etc/xdg/ksplashrc --group KSplash --key Theme)" = org.grassy042.kinoite.splash
