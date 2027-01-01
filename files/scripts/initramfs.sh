#!/usr/bin/env bash
set -euo pipefail
# Rebuild generic, image-owned initramfs; never use a CI runner's hardware or disk paths.
# This is based on Fedora bootc's generic dracut configuration.
install -d /usr/lib/dracut/dracut.conf.d
cat >/usr/lib/dracut/dracut.conf.d/49-kinoite-tpm2.conf <<'EOF'
hostonly=no
add_dracutmodules+=" tpm2-tss crypt plymouth "
EOF
export DRACUT_NO_XATTR=1
mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#kernels[@]} -gt 0 ]]
for kver in "${kernels[@]}"; do
    [[ -d "/usr/lib/modules/$kver" ]]
    dracut --force --no-hostonly --kver "$kver" "/usr/lib/modules/$kver/initramfs.img"
    modules="$(lsinitrd -m "/usr/lib/modules/$kver/initramfs.img")"
    grep -Ex '[[:space:]]*tpm2-tss[[:space:]]*' <<<"$modules"
    grep -Ex '[[:space:]]*plymouth[[:space:]]*' <<<"$modules"
    inventory="$(lsinitrd "/usr/lib/modules/$kver/initramfs.img")"
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/kinoite-bgrt.plymouth' <<<"$inventory"
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/watermark.png' <<<"$inventory"
    # Check the stock spinner artwork and rendering plugin after every rebuild,
    # including the NVIDIA recipe's post-kmod initramfs.
    grep -E 'usr/share/plymouth/themes/kinoite-bgrt/[^[:space:]]+\.png([[:space:]]|$)' <<<"$inventory" >/dev/null
    grep -E 'plymouth/two-step\.so([[:space:]]|$)' <<<"$inventory"
    test "$(plymouth-set-default-theme)" = kinoite-bgrt
done
