#!/usr/bin/env bash
set -euo pipefail

# Configure the installed Fedora look-and-feel's default layout, not a live
# user's existing Plasma config. The upstream layout still creates desktops,
# panels, locale-specific widgets and tray; our script only adjusts the panel.
theme_root=/usr/share/plasma/look-and-feel
dark="$theme_root/org.fedoraproject.fedoradark.desktop"
defaults=/usr/share/kinoite/defaults
marker='// Personal Kinoite: run only from Fedora'
test -f "$dark/metadata.json"
test -f "$dark/contents/defaults"
test -s "$defaults/panel.js"

# Theme layouts can be symlinks to one another. Patch the resolved file once,
# and leave the rest of the Fedora look-and-feel package alone.
for theme in org.fedoraproject.fedora.desktop org.fedoraproject.fedoradark.desktop; do
    layout="$theme_root/$theme/contents/layouts/org.kde.plasma.desktop-layout.js"
    test -s "$layout"
    target="$(realpath -e "$layout")"
    case "$target" in "$theme_root/"*) ;; *) echo "Unexpected layout path: $target" >&2; exit 1;; esac
    if ! grep -Fq "$marker" "$target"; then
        printf '\n;\n' >> "$target"
        cat "$defaults/panel.js" >> "$target"
    fi
    grep -Fq "$marker" "$target"
done

# Use the packaged theme's color-scheme name when supplied; the portable
# exported palette itself is stored in the new-user kdeglobals.
scheme="$(kreadconfig6 --file "$dark/contents/defaults" --group kdeglobals --group General --key ColorScheme)"
if [[ -n "$scheme" ]]; then
    kwriteconfig6 --file /etc/skel/.config/kdeglobals --group General --key ColorScheme "$scheme"
fi
# Validate the new default files and required programs before publication.
for command in zsh starship fastfetch fzf easyeffects kreadconfig6 kwriteconfig6; do
    command -v "$command"
done
zsh -n /etc/skel/.zshrc
test -s /etc/skel/.config/starship.toml
test -s /etc/skel/.config/autostart/com.github.wwmm.easyeffects.desktop
for config in easyeffectsrc autogainrc bassEnhancerrc equalizerrc; do
    test -s "/etc/skel/.config/easyeffects/db/$config"
done
