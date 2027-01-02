#!/usr/bin/env bash
# Run on the Fedora build PC, not the target. No target disk access.
set -euo pipefail
export LC_ALL=C
variant="${1:-}"
case "$variant" in standard|nvidia) ;; *) echo "Usage: $0 {standard|nvidia} [output-directory]" >&2; exit 2;; esac
root="$(cd "$(dirname "$0")/.." && pwd)"
key="$root/cosign.pub"
out="$(realpath -m "${2:-$root/output}")"
[[ -s "$key" ]] || { echo "Repository's trusted cosign.pub is missing" >&2; exit 1; }
missing=()
for cmd in cosign skopeo podman openssl sha256sum sudo; do
    command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if (( ${#missing[@]} )); then
    printf 'Missing required tools: %s\n' "${missing[*]}" >&2
    echo "See docs/INSTALLATION.md; for Cosign use the official Sigstore release." >&2
    exit 1
fi
arch="$(uname -m)"
[[ "$arch" == x86_64 ]] || { echo "This ISO helper requires an x86_64 build host." >&2; exit 1; }
image=kinoite-testing
[[ "$variant" == standard ]] || image=kinoite-nvidia-testing
registry=ghcr.io/grassy042
repo="$registry/$image"
tag=br-development-45
ref="$repo:$tag"
echo "[1/5] Resolve and verify signed source image: $ref"
digest="$(skopeo inspect --format '{{.Digest}}' "docker://$ref")"
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
cosign verify --key "$key" "$repo@$digest"
milestone="$(skopeo inspect --format '{{index .Labels "io.github.grassy042.kinoite.build"}}' "docker://$repo@$digest")"
[[ "$milestone" == 6.3.1 ]] || { echo "Expected Build 6.3.1, found '$milestone'. Wait for the development image build to publish." >&2; exit 1; }
version="$(skopeo inspect --format '{{index .Labels "org.opencontainers.image.version"}}' "docker://$repo@$digest")"
[[ "$version" =~ ^45\.[0-9]{8}\.[0-9]{6}$ ]] || { echo "Unexpected image version: $version" >&2; exit 1; }
mkdir -p "$out"
name="kinoite-$variant-$version.iso"
final="$out/$name"
for suffix in '' .sha256 .image .nvidia-mok.der .mok-password; do
    [[ ! -e "$final$suffix" ]] || { echo "Output already exists: $final$suffix" >&2; exit 1; }
done
work="$(mktemp -d "$out/.build-$variant-XXXXXX")"
trap 'echo "If unsuccessful, partial files remain quarantined in: $work" >&2' EXIT
cp "$root/scripts/installer/rootflags.tmpl" "$work/rootflags.tmpl"
key_url=
password=
echo "[2/5] Prepare installer certificate and verify source digest"
if [[ "$variant" == nvidia ]]; then
    sudo podman pull "$repo@$digest"
    cid="$(sudo podman create --pull=never "$repo@$digest" /bin/true)"
    if ! sudo podman cp "$cid:/usr/share/kinoite/keys/nvidia-mok.der" "$work/nvidia-mok.der"; then
        sudo podman rm "$cid"; exit 1
    fi
    sudo podman rm "$cid"
    sudo chmod 0644 "$work/nvidia-mok.der"
    openssl x509 -inform DER -in "$work/nvidia-mok.der" -noout -subject -fingerprint -sha256
    # Optional independent local trust anchor; never read the private key.
    original="$HOME/.local/share/kinoite-mok/MOK.der"
    if [[ -f "$original" ]]; then
        cmp -s "$original" "$work/nvidia-mok.der" || { echo "Original NVIDIA MOK certificate mismatch!" >&2; exit 1; }
    else
        echo "Compare the displayed fingerprint with your independently trusted MOK.der before accepting enrollment."
    fi
    key_url=file:///build-container-installer/build/nvidia-mok.der
    # A temporary installer-only MOK confirmation code, NOT a secret or disk password.
    password="$(openssl rand -hex 6)"
    [[ "$password" =~ ^[a-f0-9]{12}$ ]]
    (umask 077; printf '%s\n' "$password" > "$work/mok-password.txt")
fi
# Same underlying installer as BlueBuild; explicit inputs avoid its default UBlue key.
builder=ghcr.io/jasonn3/build-container-installer
builder_tag=v1.5.0
builder_digest="$(skopeo inspect --format '{{.Digest}}' "docker://$builder:$builder_tag")"
[[ "$builder_digest" =~ ^sha256:[0-9a-f]{64}$ ]]
builder_ref="$builder@$builder_digest"
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$ref")" == "$digest" ]]
echo "[3/5] Build Kinoite ISO using $builder_ref (this can take a while)"
sudo podman run --rm --privileged --platform linux/amd64 \
    -v "$work:/build-container-installer/build:Z" \
    -v kinoite-iso-dnf-cache:/cache/dnf:Z \
    "$builder_ref" \
    "IMAGE_REPO=$registry" "IMAGE_NAME=$image" "IMAGE_TAG=$tag" \
    "IMAGE_SRC=docker://$repo@$digest" IMAGE_SIGNED=true VERSION=45 VARIANT=Kinoite \
    "ISO_NAME=build/$name" DNF_CACHE=/cache/dnf \
    ADDITIONAL_TEMPLATES=/build-container-installer/build/rootflags.tmpl \
    "SECURE_BOOT_KEY_URL=$key_url" "ENROLLMENT_PASSWORD=$password"
echo "[4/5] Verify output and source tag before publication"
[[ -s "$work/$name" ]] || { echo "Expected ISO not generated" >&2; exit 1; }
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$ref")" == "$digest" ]] || {
    echo "Tag moved during ISO creation; do not use this ISO. Retry when builds finish." >&2; exit 1;
}
if [[ "$variant" == nvidia ]]; then
    cp --no-clobber "$work/nvidia-mok.der" "$final.nvidia-mok.der"
    (umask 077; cp --no-clobber "$work/mok-password.txt" "$final.mok-password")
fi
mv -n "$work/$name" "$final"
[[ ! -e "$work/$name" ]] || { echo "Output collision; not overwritten" >&2; exit 1; }
(cd "$out"; sha256sum "$name" > "$name.sha256")
printf 'reference=%s\ndigest=%s\nversion=%s\nmilestone=%s\nbuilder=%s\n' "$ref" "$digest" "$version" "$milestone" "$builder_ref" > "$final.image"
rm -f "$work/mok-password.txt" "$work/nvidia-mok.der" "$work/rootflags.tmpl" "$work/$name-CHECKSUM"
rmdir "$work" || true
trap - EXIT
echo "[5/5] Created $final"
echo "Verify its checksum; VM-test the installed digest and signed update policy."
if [[ "$variant" == nvidia ]]; then
    echo "On first installed boot, enroll ONLY the verified project MOK using the temporary code in $final.mok-password."
    echo "If no prompt appears, use Kinoite Security Setup. Complete MOK enrollment before enabling TPM unlock."
fi
