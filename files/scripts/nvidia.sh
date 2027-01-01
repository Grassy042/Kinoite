#!/usr/bin/env bash
# Experimental build-time NVIDIA integration. Never echo/export the private key.
set -euo pipefail
set +x
umask 077
secret=/run/secrets/nvidia-mok-private-key
[[ -s "$secret" && -n "${NVIDIA_MOK_CERT_B64:-}" ]] || { echo "NVIDIA signing secrets required" >&2; exit 1; }
mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#kernels[@]} -eq 1 ]] || { echo "Expected exactly one base kernel" >&2; exit 1; }
kver="${kernels[0]}"
# Match the exact kernel embedded in the image, not the CI host's kernel.
dnf5 -y install "kernel-devel-${kver}" akmods akmod-nvidia-open xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-libs.i686
private=/etc/pki/akmods/private/private_key.priv
cert=/etc/pki/akmods/certs/public_key.der
install -d -o root -g akmods -m0750 /etc/pki/akmods/private
install -d -m0755 /etc/pki/akmods/certs
trap 'rm -f "$private"; rm -rf /var/cache/akmods/*' EXIT
install -o root -g akmods -m0640 "$secret" "$private"
printf '%s' "$NVIDIA_MOK_CERT_B64" | base64 --decode >"$cert"
chmod 0644 "$cert"
# Confirm private key and DER public certificate correspond before building.
key_hash="$(openssl pkey -in "$private" -pubout -outform DER | sha256sum)"
cert_hash="$(openssl x509 -in "$cert" -inform DER -pubkey -noout | openssl pkey -pubin -outform DER | sha256sum)"
[[ "$key_hash" == "$cert_hash" ]] || { echo "MOK key/certificate mismatch" >&2; exit 1; }
akmods --force --rebuild --kernels "$kver"
depmod -a "$kver"
for driver in nvidia nvidia_modeset nvidia_drm nvidia_uvm; do
    [[ -n "$(modinfo -k "$kver" -F signer "$driver")" ]] || { echo "Unsigned module: $driver" >&2; exit 1; }
done
# Public certificate is safe to retain and must be enrolled separately on each machine.
install -D -m0644 "$cert" /usr/share/kinoite/keys/nvidia-mok.der
# No driver build on the deployed host. All future modules must be in the image.
if [[ -f /usr/lib/systemd/system/akmods.service ]]; then systemctl mask akmods.service; fi
dnf5 clean all
