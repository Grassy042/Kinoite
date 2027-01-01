#!/usr/bin/env bash
# Verify the finished image independently, outside the private-key mount.
set -euo pipefail
cert=/usr/share/kinoite/keys/nvidia-mok.der
test -s "$cert"
test ! -e /etc/pki/akmods/private/private_key.priv
rpm -q akmod-nvidia xorg-x11-drv-nvidia xorg-x11-drv-nvidia-libs.x86_64 \
    xorg-x11-drv-nvidia-libs.i686 xorg-x11-drv-nvidia-cuda \
    xorg-x11-drv-nvidia-cuda-libs.x86_64 libva-nvidia-driver
# The standard source package is forced to build open code, not the separate
# akmod-nvidia-open package; verify the actual module license below.
if rpm -q --quiet akmod-nvidia-open; then
    echo "Duplicate NVIDIA akmod source package present" >&2
    exit 1
fi
[[ "$(rpm --eval '%{?_with_kmod_nvidia_open}')" == 1 ]]
for helper in akmods-ostree-post akmods; do
    hook="$(readlink -f "$(command -v "$helper")")"
    test ! -e "$hook.kinoite-build-original"
done
mapfile -t kernels < <(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n')
[[ ${#kernels[@]} -eq 1 ]]
kver="${kernels[0]}"
rpm -q "kmod-nvidia-$kver"
[[ "$(rpm -q --qf '%{VERSION}' "kmod-nvidia-$kver")" == "$(rpm -q --qf '%{VERSION}' xorg-x11-drv-nvidia)" ]]
[[ "$(modinfo -k "$kver" -F license nvidia)" == 'Dual MIT/GPL' ]]
drivers=(nvidia nvidia_modeset nvidia_drm nvidia_uvm)
if modinfo -k "$kver" nvidia_peermem >/dev/null 2>&1; then drivers+=(nvidia_peermem); fi
for driver in "${drivers[@]}"; do
    [[ "$(modinfo -k "$kver" -F vermagic "$driver" | cut -d' ' -f1)" == "$kver" ]]
    [[ "$(modinfo -k "$kver" -F signer "$driver")" == 'Kinoite local NVIDIA MOK' ]]
    [[ -n "$(modinfo -k "$kver" -F sig_key "$driver")" ]]
    # Verify the actual detached PKCS#7 signature against this precise public
    # certificate, not merely a matching signer common name.
    python3 - "$cert" "$(modinfo -k "$kver" -n "$driver")" <<'PY'
import pathlib
import struct
import subprocess
import sys
import tempfile

cert, module = sys.argv[1:]
path = pathlib.Path(module)
decoders = {".zst": "zstd", ".xz": "xz", ".gz": "gzip"}
data = subprocess.check_output([decoders[path.suffix], "-dc", module]) if path.suffix in decoders else path.read_bytes()
magic = b"~Module signature appended~\n"
if not data.endswith(magic) or len(data) < len(magic) + 12:
    raise SystemExit(f"No module signature: {module}")
tail = len(data) - len(magic)
algo, hash_id, id_type, signer_len, key_id_len, sig_len = struct.unpack(">5B3xI", data[tail - 12:tail])
if id_type != 2 or signer_len or key_id_len or not 0 < sig_len < tail - 12:
    raise SystemExit(f"Unexpected module signature trailer: {module}")
sig_start = tail - 12 - sig_len
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    (tmp / "content").write_bytes(data[:sig_start])
    (tmp / "signature.der").write_bytes(data[sig_start:tail-12])
    subprocess.run(["openssl", "x509", "-inform", "DER", "-in", cert, "-out", str(tmp / "cert.pem")], check=True)
    subprocess.run(["openssl", "cms", "-verify", "-binary", "-inform", "DER",
                    "-in", str(tmp / "signature.der"), "-content", str(tmp / "content"),
                    "-certfile", str(tmp / "cert.pem"), "-nointern", "-noverify",
                    "-out", "/dev/null"], check=True)
print(f"Verified {module} against the image MOK certificate")
PY
done
