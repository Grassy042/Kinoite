#!/usr/bin/env bash
set -Eeuo pipefail
trap 'rc=$?; echo "initramfs.sh: line $LINENO failed (exit $rc)" >&2; exit "$rc"' ERR
# Rebuild generic, image-owned initramfs; never use a CI runner's hardware or disk paths.
# This is based on Fedora bootc's generic dracut configuration.
install -d /usr/lib/dracut/dracut.conf.d
cat >/usr/lib/dracut/dracut.conf.d/49-kinoite-tpm2.conf <<'EOF'
hostonly=no
add_dracutmodules+=" tpm2-tss crypt plymouth zz-kinoite-nss "
# Fedora bootc tier-0 workaround (RHEL-49590): image-mode account maps
# reside in /usr/lib, not just /etc. Keep the vendor maps and NSS resolver;
# zz-kinoite-nss fills the early /etc/group without altering the installed OS.
install_items+=" /usr/lib/passwd /usr/lib/group /usr/lib64/libnss_altfiles.so.2 "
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
    grep -Ex '[[:space:]]*zz-kinoite-nss[[:space:]]*' <<<"$modules"
    # Use the final archive, not the host's NSS configuration. A files-only
    # initramfs NSS stack is valid, provided it resolves the correct GIDs.
    image="/usr/lib/modules/$kver/initramfs.img"
    checkroot="$(mktemp -d)"
    trap 'rm -rf -- "$checkroot"' EXIT
    echo "Unpacking $kver initramfs for early-boot NSS validation"
    (cd "$checkroot"; lsinitrd --unpack "$image")
    for file in usr/lib/passwd usr/lib/group etc/group; do
        [[ -s "$checkroot/$file" ]] || {
            echo "Initramfs is missing account map: $file" >&2; exit 1;
        }
    done
    for group in audio disk kvm utmp clock tty kmem input video render sgx lp; do
        entry="$(getent group "$group")"
        IFS=: read -r _ _ gid _ <<<"$entry"
        [[ "$gid" =~ ^[0-9]+$ ]]
        for source in files default; do
            if [[ "$source" == files ]]; then
                args=(-s files)
            else
                args=()
            fi
            if ! entry="$(chroot "$checkroot" /usr/bin/getent "${args[@]}" group "$group")"; then
                echo "Initramfs NSS ($source) cannot resolve $group" >&2
                exit 1
            fi
            IFS=: read -r name _ actual _ <<<"$entry"
            if [[ "$name" != "$group" || "$actual" != "$gid" ]]; then
                echo "Initramfs NSS ($source) GID mismatch for $group: expected $gid, got $actual" >&2
                exit 1
            fi
        done
        echo "Verified early-boot group $group ($gid)"
    done
    rm -rf -- "$checkroot"
    trap - EXIT
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/kinoite-bgrt.plymouth' <<<"$inventory"
    grep -F 'usr/share/plymouth/themes/kinoite-bgrt/watermark.png' <<<"$inventory"
    # Check the stock spinner artwork and rendering plugin after every rebuild,
    # including the NVIDIA recipe's post-kmod initramfs.
    grep -E 'usr/share/plymouth/themes/kinoite-bgrt/[^[:space:]]+\.png([[:space:]]|$)' <<<"$inventory" >/dev/null
    grep -E 'plymouth/two-step\.so([[:space:]]|$)' <<<"$inventory"
    test "$(plymouth-set-default-theme)" = kinoite-bgrt
done
