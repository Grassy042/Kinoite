#!/usr/bin/env bash
# Experimental build-time NVIDIA integration. Never echo/export the private key.
set -euo pipefail
set +x
secret=/run/secrets/nvidia-mok-private-key
[[ -s "$secret" && -n "${NVIDIA_MOK_CERT_B64:-}" ]] || { echo "NVIDIA signing secrets required" >&2; exit 1; }
mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#kernels[@]} -eq 1 ]] || { echo "Expected exactly one base kernel" >&2; exit 1; }
kver="${kernels[0]}"
# The normal RPM Fusion akmod provides nvidia-kmod (required by the driver
# userspace). Its spec also contains both source trees and a supported macro
# to force the open one. The separate open akmod lacks that required capability.
dnf5 -y install fedora-workstation-repositories
nvidia_repo=rpmfusion-nonfree-nvidia-driver
repo_checks=(--setopt="$nvidia_repo.gpgcheck=1" --setopt="$nvidia_repo.skip_if_unavailable=0")
driver_repo=(--enable-repo="$nvidia_repo" "${repo_checks[@]}" --exclude=akmod-nvidia-open --exclude='kmod-nvidia-open*')
candidates="$(dnf5 -q --refresh --repo="$nvidia_repo" "${repo_checks[@]}" \
    --exclude=akmod-nvidia-open repoquery --available --arch=x86_64 \
    --queryformat='%{name}-%{evr}.%{arch}\n' akmod-nvidia)"
if ! grep -q '^akmod-nvidia-[0-9]' <<<"$candidates"; then
    echo "No regular NVIDIA akmod candidate in $nvidia_repo" >&2
    exit 1
fi
printf 'NVIDIA akmod candidate(s) from %s:\n%s\n' "$nvidia_repo" "$candidates"
# Force the RPM Fusion spec to select kernel-open even on GPU-less CI runners.
install -d -m0755 /etc/rpm
printf '%s\n' '%_with_kmod_nvidia_open 1' > /etc/rpm/macros.kinoite-nvidia-open
[[ "$(rpm --eval '%{?_with_kmod_nvidia_open}')" == 1 ]]
# First install the tools without any NVIDIA akmod. Fedora bug 2459819:
# akmods-ostree-post misdetects bootc builds as rpm-ostree and invokes
# akmodsbuild as root, which recent akmods rejects.
dnf5 -y install "kernel-devel-${kver}" akmods kmod openssl python3 gzip xz zstd
if rpm -q --quiet akmod-nvidia || rpm -q --quiet akmod-nvidia-open; then
    echo "Unexpected NVIDIA akmod already installed in the base" >&2
    exit 1
fi
private=/etc/pki/akmods/private/private_key.priv
cert=/etc/pki/akmods/certs/public_key.der
hooks=()
build_dir=
restore_hooks() {
    local hook rc=0
    for hook in "${hooks[@]}"; do
        if [[ -e "$hook.kinoite-build-original" ]]; then
            mv -f -- "$hook.kinoite-build-original" "$hook" || rc=1
        fi
    done
    if (( rc == 0 )); then hooks=(); fi
    return "$rc"
}
cleanup() {
    local rc=$?
    rm -f "$private"
    if (( rc != 0 )); then
        echo "NVIDIA build failure diagnostics for $kver:"
        rpm -qa 'kmod-nvidia*' 'akmod-nvidia*' 'kernel-core*' || true
        ls -ld /lib/modules "/usr/lib/modules/$kver" "/usr/lib/modules/$kver/modules.dep.bin" || true
        find "/usr/lib/modules/$kver" -type f -name 'nvidia*.ko*' -print || true
        if [[ -n "$build_dir" && -d "$build_dir" ]]; then
            find "$build_dir" -maxdepth 1 -type f -printf '%f (%s bytes)\n' || true
            # Emit a bounded set of compiler/RPM diagnostics, not raw logs,
            # environment values, certificates, or signing key material.
            if [[ -f "$build_dir/akmodsbuild.log" ]]; then
                grep -E '(^Wrote:|^error:|^ERROR:|fatal error:|[[:space:]]error:|^make(\[[0-9]+\])?:.*Error|^RPM build errors:|Bad exit status)' \
                    "$build_dir/akmodsbuild.log" | tail -n 80 || true
            fi
        fi
    fi
    if [[ -n "$build_dir" ]]; then rm -rf -- "$build_dir"; fi
    rm -rf /var/cache/akmods/*
    restore_hooks || rc=1
    return "$rc"
}
trap cleanup EXIT
# Scope the workaround to these two NVIDIA automatic compilation entrypoints.
# Keep every RPM scriptlet enabled; delegate non-NVIDIA calls unchanged. The
# package-owned originals are restored before leaving this image layer.
for helper in akmods-ostree-post akmods; do
    hook="$(readlink -f "$(command -v "$helper")")"
    [[ -x "$hook" && ! -e "$hook.kinoite-build-original" ]]
    mv -- "$hook" "$hook.kinoite-build-original"
    hooks+=("$hook")
    if [[ "$helper" == akmods-ostree-post ]]; then
        cat >"$hook" <<'HOOK'
#!/usr/bin/env bash
if [[ ${1:-} == nvidia || ${1:-} == nvidia-kmod ]]; then
    echo "Deferring NVIDIA OSTree akmod hook to signed image build"
    exit 0
fi
exec "$(readlink -f "$0").kinoite-build-original" "$@"
HOOK
    else
        cat >"$hook" <<'HOOK'
#!/usr/bin/env bash
if [[ " $* " == *" --from-akmod-posttrans "* && " $* " == *" --akmod nvidia "* ]]; then
    exit 0
fi
exec "$(readlink -f "$0").kinoite-build-original" "$@"
HOOK
    fi
    chmod 0755 "$hook"
done
# Do not replace the akmods tooling while its two hooks are temporarily wrapped.
# Userspace and both architectures still come from RPM Fusion, with signatures checked.
dnf5 "${driver_repo[@]}" --exclude=akmods -y install akmod-nvidia \
    xorg-x11-drv-nvidia xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-cuda-libs.x86_64 \
    xorg-x11-drv-nvidia-libs.x86_64 xorg-x11-drv-nvidia-libs.i686 libva-nvidia-driver
rpm -q akmod-nvidia
if rpm -q --quiet akmod-nvidia-open; then
    echo "Unexpected separate open akmod installed alongside the regular akmod" >&2
    exit 1
fi
# Never silently move to a kernel other than the kernel chosen by the base.
mapfile -t installed_kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#installed_kernels[@]} -eq 1 && "${installed_kernels[0]}" == "$kver" ]] || { echo "Kernel changed while installing NVIDIA build dependencies" >&2; exit 1; }
install -d -o root -g akmods -m0750 /etc/pki/akmods/private
install -d -m0755 /etc/pki/akmods/certs
install -o root -g akmods -m0640 "$secret" "$private"
umask 077
printf '%s' "$NVIDIA_MOK_CERT_B64" | base64 --decode >"$cert"
chmod 0644 "$cert"
umask 022
unset NVIDIA_MOK_CERT_B64
# Confirm private key and DER public certificate correspond before building.
key_hash="$(openssl pkey -in "$private" -pubout -outform DER | sha256sum)"
cert_hash="$(openssl x509 -in "$cert" -inform DER -pubkey -noout | openssl pkey -pubin -outform DER | sha256sum)"
[[ "$key_hash" == "$cert_hash" ]] || { echo "MOK key/certificate mismatch" >&2; exit 1; }
subject="$(openssl x509 -in "$cert" -inform DER -noout -subject -nameopt RFC2253)"
[[ "$subject" == 'subject=CN=Kinoite local NVIDIA MOK' ]] || { echo "Unexpected MOK certificate subject" >&2; exit 1; }
openssl x509 -in "$cert" -inform DER -checkend 0 -noout
# Separate compilation from installation so a successful build cannot hide
# an empty/misplaced RPM payload or a skipped RPM transaction in bootc.
[[ "$(runuser -u akmods -- rpm --eval '%{?_with_kmod_nvidia_open}')" == 1 ]]
runuser -u akmods -- test -r "$private"
srpm="$(readlink -f /usr/src/akmods/nvidia-kmod.latest)"
[[ -f "$srpm" && "$srpm" == /usr/src/akmods/*.src.rpm ]]
[[ "$(rpm -qf --qf '%{NAME}' "$srpm")" == akmod-nvidia ]]
arch="$(rpm --eval '%{_arch}')"
expected_pkg="kmod-nvidia-$kver"
driver_version="$(rpm -q --qf '%{VERSION}' akmod-nvidia)"
[[ "$driver_version" == "$(rpm -q --qf '%{VERSION}' xorg-x11-drv-nvidia)" ]]
if rpm -q --quiet "$expected_pkg"; then
    echo "Unexpected preinstalled $expected_pkg before the explicit build" >&2
    exit 1
fi
build_dir="$(mktemp -d /tmp/kinoite-nvidia.XXXXXX)"
chown akmods:akmods "$build_dir"
echo "Building NVIDIA $driver_version for exact kernel $kver using akmodsbuild"
runuser -u akmods -- akmodsbuild --kernels "$kver" --target "$arch" \
    --outputdir "$build_dir" --logfile "$build_dir/akmodsbuild.log" "$srpm"
# Only accept the single kernel-specific, architecture-matched, locally built RPM.
# Never choose a repository kmod or a debug/source RPM instead.
shopt -s nullglob
kmod_rpms=()
for candidate in "$build_dir"/*.rpm; do
    name="$(rpm -qp --qf '%{NAME}' "$candidate")"
    printf 'Built RPM: %s\n' "$(rpm -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$candidate")"
    if [[ "$name" == "$expected_pkg" ]]; then
        [[ "$(rpm -qp --qf '%{ARCH}' "$candidate")" == "$arch" ]]
        [[ "$(rpm -qp --qf '%{VERSION}' "$candidate")" == "$driver_version" ]]
        kmod_rpms+=("$candidate")
    fi
done
[[ ${#kmod_rpms[@]} -eq 1 ]] || { echo "Expected exactly one compiled $expected_pkg RPM" >&2; exit 1; }
kmod_rpm="${kmod_rpms[0]}"
# Check the RPM's actual module paths before installation. Kernel names are
# compared literally rather than using a regex with unescaped version dots.
payload="$(rpm -qpl "$kmod_rpm")"
declare -A module_paths=()
while IFS= read -r path; do
    [[ "$path" == /usr/lib/modules/"$kver"/* || "$path" == /lib/modules/"$kver"/* ]] || continue
    base="${path##*/}"
    [[ "$base" == *.ko || "$base" == *.ko.xz || "$base" == *.ko.zst || "$base" == *.ko.gz ]] || continue
    driver="${base%%.ko*}"
    driver="${driver//-/_}"
    case "$driver" in
        nvidia|nvidia_modeset|nvidia_drm|nvidia_uvm|nvidia_peermem)
            [[ ! -v "module_paths[$driver]" ]] || { echo "Duplicate module payload: $driver" >&2; exit 1; }
            module_paths["$driver"]="$path"
            printf 'RPM module payload: %s\n' "$path"
            ;;
    esac
done <<<"$payload"
drivers=(nvidia nvidia_modeset nvidia_drm nvidia_uvm)
if [[ -v 'module_paths[nvidia_peermem]' ]]; then drivers+=(nvidia_peermem); fi
for driver in "${drivers[@]}"; do
    [[ -v "module_paths[$driver]" ]] || { echo "Compiled RPM missing $driver for $kver" >&2; exit 1; }
done
# The generated RPM is local (not a repository download); repository RPM GPG
# checks remain enabled. The modules' actual detached signatures are verified
# in the separate, secret-free validation module after initramfs generation.
expected_nevra="$(rpm -qp --qf '%{NAME}-%{EPOCHNUM}:%{VERSION}-%{RELEASE}.%{ARCH}' "$kmod_rpm")"
dnf5 "${driver_repo[@]}" --exclude=akmods -y install "$kmod_rpm"
[[ "$(rpm -q --qf '%{NAME}-%{EPOCHNUM}:%{VERSION}-%{RELEASE}.%{ARCH}' "$expected_pkg")" == "$expected_nevra" ]] || { echo "Built RPM not installed: $expected_nevra" >&2; exit 1; }
echo "Installed exact local kmod RPM: $expected_nevra"
restore_hooks
mapfile -t installed_kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#installed_kernels[@]} -eq 1 && "${installed_kernels[0]}" == "$kver" ]]
# First check the actual installed files, independently of libkmod's index.
for driver in "${drivers[@]}"; do
    path="${module_paths[$driver]}"
    [[ -f "$path" ]] || { echo "Installed RPM missing file $path" >&2; exit 1; }
    [[ "$(realpath "$path")" == /usr/lib/modules/"$kver"/* ]] || { echo "Unexpected module location: $path" >&2; exit 1; }
    [[ "$(modinfo -F signer "$path")" == 'Kinoite local NVIDIA MOK' ]] || { echo "Unexpected module signer: $driver" >&2; exit 1; }
    [[ "$(modinfo -F vermagic "$path" | cut -d' ' -f1)" == "$kver" ]] || { echo "Kernel mismatch: $driver" >&2; exit 1; }
done
[[ "$(modinfo -F license "${module_paths[nvidia]}")" == 'Dual MIT/GPL' ]] || { echo "NVIDIA module is not the open kernel variant" >&2; exit 1; }
# Verify the normal module lookup after rebuilding the dependency index, too.
depmod -a "$kver"
for driver in "${drivers[@]}"; do
    indexed="$(modinfo -k "$kver" -n "$driver")" || { echo "Module exists but libkmod index lookup failed: $driver" >&2; exit 1; }
    [[ "$(realpath "$indexed")" == "$(realpath "${module_paths[$driver]}")" ]] || { echo "Module index resolves an unexpected file: $driver" >&2; exit 1; }
    printf 'Verified installed and indexed: %s\n' "$indexed"
done
# Remove the secret before any subsequent image layer is created.
rm -f "$private"
test ! -e "$private"
# Public certificate is safe to retain and must be enrolled separately on each machine.
install -D -m0644 "$cert" /usr/share/kinoite/keys/nvidia-mok.der
# No driver build on the deployed host. All future modules must be in the image.
if [[ -f /usr/lib/systemd/system/akmods.service ]]; then systemctl mask akmods.service; fi
dnf5 clean all
