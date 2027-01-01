#!/usr/bin/env bash
set -euo pipefail
# Build-time cosmetic metadata only; no deployment, image reference, repo,
# signing, kernel, or user configuration changes.
python3 /usr/libexec/kinoite/brand-image.py

# KInfoCenter prefers its own config over os-release, so set the image defaults
# explicitly. User-local settings retain precedence. Keep version from OS.
config=/etc/xdg/kcm-about-distrorc
mkdir -p /etc/xdg
kwriteconfig6 --file "$config" --group General --key Name "Fedora Kinoite"
kwriteconfig6 --file "$config" --group General --key LogoPath "/usr/share/kinoite/branding/kinoite-symbol.svg"
kwriteconfig6 --file "$config" --group General --key Variant "Custom Remix"
kwriteconfig6 --file "$config" --group General --key UseOSReleaseVersion false
# Remove a downstream fixed version if supplied; KInfoCenter will use VERSION_ID.
kwriteconfig6 --file "$config" --group General --key Version --delete
kwriteconfig6 --file "$config" --group General --key Website "https://github.com/Grassy042/Kinoite"
test "$(kreadconfig6 --file "$config" --group General --key Name)" = "Fedora Kinoite"
test "$(kreadconfig6 --file "$config" --group General --key Variant)" = "Custom Remix"
test "$(kreadconfig6 --file "$config" --group General --key LogoPath)" = "/usr/share/kinoite/branding/kinoite-symbol.svg"
test -s /usr/share/icons/hicolor/scalable/apps/personal-kinoite.svg
test -s /usr/share/icons/hicolor/scalable/apps/kinoite-remix.svg
# Check the packaged Fastfetch logo exists before publishing. Defaults are
# seeded only for new users, never written to an existing home.
logos="$(fastfetch --list-logos)"
grep -Fi 'Fedora-Kinoite' <<<"$logos"
python3 -m json.tool /etc/skel/.config/fastfetch/config.jsonc >/dev/null
# Execute the installed config, not just parse it: detect a logo-only regression.
fastfetch --config /etc/skel/.config/fastfetch/config.jsonc --format json | python3 -c 'import json,sys; types={m["type"].lower() for m in json.load(sys.stdin)}; assert {"os", "cpu", "memory"} <= types, types'
# Refresh the hicolor cache after altering only desktop aliases.
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor
fi
