#!/usr/bin/env bash
set -euo pipefail
# Rebuild generic, image-owned initramfs; never use a CI runner's hardware or disk paths.
# This is based on Fedora bootc's generic dracut configuration.
install -d /usr/lib/dracut/dracut.conf.d
cat >/usr/lib/dracut/dracut.conf.d/49-kinoite-tpm2.conf <<'EOF'
hostonly=no
add_dracutmodules+=" tpm2-tss crypt plymouth "
# Fedora bootc tier-0 workaround (RHEL-49590): image-mode account maps
# reside in /usr/lib, not just /etc. Include the NSS resolver as well.
install_items+=" /usr/lib/passwd /usr/lib/group /usr/lib64/libnss_altfiles.so.2 /etc/nsswitch.conf "
EOF
test -s /usr/lib/passwd
test -s /usr/lib/group
test -e /usr/lib64/libnss_altfiles.so.2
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
    # Verify the account maps in the actual archive and that NSS can use them.
    # Compare numeric IDs with the image's own account database, never invent IDs.
    embedded_group="$(lsinitrd -f /usr/lib/group "/usr/lib/modules/$kver/initramfs.img")"
    embedded_etc_group="$(lsinitrd -f /etc/group "/usr/lib/modules/$kver/initramfs.img")"
    embedded_passwd="$(lsinitrd -f /usr/lib/passwd "/usr/lib/modules/$kver/initramfs.img")"
    embedded_nss="$(lsinitrd -f /etc/nsswitch.conf "/usr/lib/modules/$kver/initramfs.img")"
    test -n "$embedded_passwd"
    grep -E '^group:[[:space:]].*\baltfiles\b' <<<"$embedded_nss"
    grep -E '^passwd:[[:space:]].*\baltfiles\b' <<<"$embedded_nss"
    grep -F 'usr/lib64/libnss_altfiles.so.2' <<<"$inventory"
    for group in audio disk kvm utmp clock tty kmem input video render sgx lp; do
        gid="$(getent group "$group" | cut -d: -f3)" ||
            { echo "Image NSS cannot resolve required group: $group" >&2; exit 1; }
        [[ "$gid" =~ ^[0-9]+$ ]]
        # Check both sources and reject conflicting IDs rather than just names.
        printf '%s\n%s\n' "$embedded_group" "$embedded_etc_group" |
            awk -F: -v name="$group" -v gid="$gid" '
                $1 == name { if ($3 != gid) bad=1; else found=1 }
                END { exit !(found && !bad) }' ||
            { echo "Missing or mismatched initramfs group: $group ($gid)" >&2; exit 1; }
    done
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/kinoite-bgrt.plymouth' <<<"$inventory"
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/watermark.png' <<<"$inventory"
    # Check the stock spinner artwork and rendering plugin after every rebuild,
    # including the NVIDIA recipe's post-kmod initramfs.
    grep -E 'usr/share/plymouth/themes/kinoite-bgrt/[^[:space:]]+\.png([[:space:]]|$)' <<<"$inventory" >/dev/null
    grep -E 'plymouth/two-step\.so([[:space:]]|$)' <<<"$inventory"
    test "$(plymouth-set-default-theme)" = kinoite-bgrt
done
