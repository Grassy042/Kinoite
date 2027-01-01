#!/usr/bin/env bash
# Experimental build-time NVIDIA integration. Never echo/export the private key.
set -euo pipefail
set +x
secret=/run/secrets/nvidia-mok-private-key
[[ -s "$secret" && -n "${NVIDIA_MOK_CERT_B64:-}" ]] || { echo "NVIDIA signing secrets required" >&2; exit 1; }
mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#kernels[@]} -eq 1 ]] || { echo "Expected exactly one base kernel" >&2; exit 1; }
kver="${kernels[0]}"
# Fedora 45's RPM Fusion NVIDIA subset carries the separately packaged open
# akmod. Use Fedora's packaged, GPG-checked repository configuration rather than
# enabling all RPM Fusion testing packages or downloading an individual RPM.
dnf5 -y install fedora-workstation-repositories
nvidia_repo=rpmfusion-nonfree-nvidia-driver
repo_checks=(--setopt="$nvidia_repo.gpgcheck=1" --setopt="$nvidia_repo.skip_if_unavailable=0")
# Refresh and query the NVIDIA subset explicitly; repoquery can return success
# with no packages, so fail before the transaction if the open akmod is absent.
open_candidates="$(dnf5 -q --refresh --repo="$nvidia_repo" "${repo_checks[@]}" \
    repoquery --available --arch=x86_64 --queryformat='%{name}-%{evr}.%{arch}\n' akmod-nvidia-open)"
if ! grep -q '^akmod-nvidia-open-' <<<"$open_candidates"; then
    echo "No akmod-nvidia-open candidate in $nvidia_repo; refusing a proprietary fallback" >&2
    exit 1
fi
printf 'Open NVIDIA akmod candidate(s) from %s:\n%s\n' "$nvidia_repo" "$open_candidates"
# Match the exact kernel embedded in the image, not the CI host's kernel.
# Enable the NVIDIA subset only for this command; keep normal repos for dependencies.
dnf5 --enable-repo="$nvidia_repo" "${repo_checks[@]}" -y install "kernel-devel-${kver}" akmods akmod-nvidia-open \
    xorg-x11-drv-nvidia xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-cuda-libs.x86_64 \
    xorg-x11-drv-nvidia-libs.x86_64 xorg-x11-drv-nvidia-libs.i686 libva-nvidia-driver \
    kmod openssl python3 gzip xz zstd
# Never silently move to a kernel other than the kernel chosen by the base.
mapfile -t installed_kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#installed_kernels[@]} -eq 1 && "${installed_kernels[0]}" == "$kver" ]] || { echo "Kernel changed while installing NVIDIA build dependencies" >&2; exit 1; }
private=/etc/pki/akmods/private/private_key.priv
cert=/etc/pki/akmods/certs/public_key.der
install -d -o root -g akmods -m0750 /etc/pki/akmods/private
install -d -m0755 /etc/pki/akmods/certs
trap 'rm -f "$private"; rm -rf /var/cache/akmods/*' EXIT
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
akmods --force --rebuild --kernels "$kver"
depmod -a "$kver"
drivers=(nvidia nvidia_modeset nvidia_drm nvidia_uvm)
if modinfo -k "$kver" nvidia_peermem >/dev/null 2>&1; then drivers+=(nvidia_peermem); fi
for driver in "${drivers[@]}"; do
    [[ "$(modinfo -k "$kver" -F signer "$driver")" == 'Kinoite local NVIDIA MOK' ]] || { echo "Unexpected module signer: $driver" >&2; exit 1; }
    [[ "$(modinfo -k "$kver" -F vermagic "$driver" | cut -d' ' -f1)" == "$kver" ]] || { echo "Kernel mismatch: $driver" >&2; exit 1; }
done
# Remove the secret before any subsequent image layer is created.
rm -f "$private"
test ! -e "$private"
# Public certificate is safe to retain and must be enrolled separately on each machine.
install -D -m0644 "$cert" /usr/share/kinoite/keys/nvidia-mok.der
# No driver build on the deployed host. All future modules must be in the image.
if [[ -f /usr/lib/systemd/system/akmods.service ]]; then systemctl mask akmods.service; fi
dnf5 clean all
