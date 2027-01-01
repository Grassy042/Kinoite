#!/usr/bin/env bash
set -euo pipefail
# Upstream release, not a third-party installer. Update version and checksum together.
version=1.0.0
sha256=94183e592914797a449c9ebdbc701fa1e4aceb381e9c05abaf20731b0dd3891c
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl --fail --location --silent --show-error --retry 3 \
    "https://github.com/Ahmedxsaad/g502-hub/releases/download/v${version}/g502-hub-${version}.tar.gz" \
    -o "$tmp/release.tar.gz"
printf '%s  %s\n' "$sha256" "$tmp/release.tar.gz" | sha256sum --check
tar -xzf "$tmp/release.tar.gz" -C "$tmp"
app="$(find "$tmp" -type d -name g502hub -print -quit)"
[[ -n "$app" && -f "$app/__init__.py" ]]
src="$(dirname "$app")"
install -d /usr/share/g502-hub /usr/share/icons/hicolor/scalable/apps /usr/share/applications /usr/lib/udev/rules.d
cp -a "$app" /usr/share/g502-hub/
# Install an importable system Python package without duplicating app files.
# Existing and future G502-generated autostart entries call python3 -m g502hub.gui
# directly, so PYTHONPATH in the application wrapper alone is insufficient.
site_dir="$(python3 -I -c 'import sys, site; print(next(p for p in site.getsitepackages() if p.startswith(("/usr/lib/python", "/usr/lib64/python")) and p in sys.path))')"
test -d "$site_dir"
ln -s /usr/share/g502-hub/g502hub "$site_dir/g502hub"
# Preserve upstream license if shipped in source archive.
if [[ -f "$src/LICENSE" ]]; then install -m644 "$src/LICENSE" /usr/share/g502-hub/LICENSE; fi
install -m644 "$src/udev/70-g502-hub.rules" /usr/lib/udev/rules.d/70-g502-hub.rules
install -m644 "$app/gui/assets/logo.svg" /usr/share/icons/hicolor/scalable/apps/g502-hub.svg
cat >/usr/bin/g502hub <<'EOF'
#!/usr/bin/bash
export PYTHONPATH=/usr/share/g502-hub${PYTHONPATH:+:$PYTHONPATH}
exec /usr/bin/python3 -m g502hub "$@"
EOF
cat >/usr/bin/g502hub-gui <<'EOF'
#!/usr/bin/bash
export PYTHONPATH=/usr/share/g502-hub${PYTHONPATH:+:$PYTHONPATH}
exec /usr/bin/python3 -m g502hub.gui "$@"
EOF
chmod 755 /usr/bin/g502hub /usr/bin/g502hub-gui
cat >/usr/share/applications/g502-hub.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=G502 Hub
GenericName=Mouse Settings
Comment=Configure Logitech G502 mice
Exec=g502hub-gui
Icon=/usr/share/icons/hicolor/scalable/apps/g502-hub.svg
Terminal=false
Categories=Settings;HardwareSettings;
StartupWMClass=g502-hub
EOF
# Refresh desktop/icon caches if the corresponding package provides the tools.
if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate /usr/share/applications/g502-hub.desktop
fi
if command -v gtk-update-icon-cache >/dev/null; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor
fi
# Basic import validation without requiring a graphical session or a mouse.
python3 -I -c 'import g502hub; import PySide6.QtCore, PySide6.QtGui, PySide6.QtWidgets, PySide6.QtNetwork, PySide6.QtDBus, PySide6.QtSvg; from g502hub.gui.system import launch_command; assert launch_command("--tray")[-3:] == ["-m", "g502hub.gui", "--tray"]'
