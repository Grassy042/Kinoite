#!/usr/bin/env bash
# Narrow patch of BlueBuild default-flatpaks v2, not a fork of its remote handling.
set -euo pipefail
python3 - <<'PY'
from pathlib import Path

path = Path("/usr/libexec/bluebuild/default-flatpaks/system-flatpak-setup")
text = path.read_text()
old = "        if ($config.notify) {\n            (notify-send-as-user\n                \"--app-name\" \"Automatic Flatpak Installation Service\"\n                $\"Starting automated installation of ($config.install | length) system Flatpak\\(s) from ($config.repo.title)...\"\n            )\n        }\n\n        if ($config.install | is-not-empty) {\n            flatpak install --system --noninteractive $config.repo.name ...$config.install\n        }\n\n        if ($config.notify) {\n            (notify-send-as-user\n                \"--app-name\" \"Automatic Flatpak Installation Service\"\n                $\"Finished automated installation of ($config.install | length) system Flatpak\\(s) from ($config.repo.title)!\"\n                ($config.install | str join ', ')\n            )\n        }"
new = "        # Only notify/install when plain application IDs are genuinely missing.\n        let listed = (flatpak list --system --app --columns=application | complete)\n        if ($listed.exit_code != 0) {\n            print -e $listed.stderr\n            exit $listed.exit_code\n        }\n        let installed = ($listed.stdout | lines | each {|app| $app | str trim})\n        let missing = ($config.install | where {|app| $app not-in $installed})\n        if ($missing | is-empty) {\n            print $\"No missing system Flatpaks from ($config.repo.title).\"\n            continue\n        }\n\n        if ($config.notify) {\n            (notify-send-as-user\n                \"--app-name\" \"Automatic Flatpak Installation Service\"\n                $\"Installing ($missing | length) system Flatpak\\(s) from ($config.repo.title)...\"\n            )\n        }\n\n        let result = (flatpak install --system --noninteractive $config.repo.name ...$missing | complete)\n        print $result.stdout\n        if ($result.exit_code != 0) {\n            print -e $result.stderr\n            exit $result.exit_code\n        }\n\n        if ($config.notify) {\n            (notify-send-as-user\n                \"--app-name\" \"Automatic Flatpak Installation Service\"\n                $\"Installed ($missing | length) system Flatpak\\(s) from ($config.repo.title)!\"\n                ($missing | str join ', ')\n            )\n        }"
if text.count(old) != 1:
    raise SystemExit("BlueBuild Flatpak provisioning changed; review notification patch before publishing")
path.write_text(text.replace(old, new, 1))
print("Patched system Flatpak provisioning to install and notify only for missing applications")
PY
# Source definitions to parse the script without invoking main.
/usr/libexec/bluebuild/nu/nu -c 'source /usr/libexec/bluebuild/default-flatpaks/system-flatpak-setup'
