#!/usr/bin/env bash
# Run on the Fedora build PC, not the target installer. Does not touch disks.
set -euo pipefail
export LC_ALL=C
variant="${1:-}"
case "$variant" in standard|nvidia) ;; *) echo "Usage: $0 {standard|nvidia} [output-directory]" >&2; exit 2;; esac
root="$(cd "$(dirname "$0")/.." && pwd)"
key="$root/cosign.pub"
out="$(realpath -m "${2:-$root/output}")"
[[ -s "$key" ]] || { echo "Repository's trusted cosign.pub is missing" >&2; exit 1; }
for c in bluebuild cosign skopeo sha256sum; do command -v "$c" >/dev/null; done
cli="$(command -v bluebuild)"
help="$("$cli" generate-iso --help)"
grep -Fq -- '--variant' <<<"$help" || { echo "This BlueBuild CLI lacks --variant; upgrade before proceeding." >&2; exit 1; }
if [[ "$variant" == standard ]]; then
    repo=ghcr.io/grassy042/kinoite-testing
else
    command -v podman >/dev/null
    command -v openssl >/dev/null
    repo=ghcr.io/grassy042/kinoite-nvidia-testing
fi
ref="$repo:br-development-45"
digest="$(skopeo inspect --format '{{.Digest}}' "docker://$ref")"
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
# Verify the resolved immutable digest, not just a mutable tag.
cosign verify --key "$key" "$repo@$digest"
version="$(skopeo inspect --format '{{index .Labels "org.opencontainers.image.version"}}' "docker://$repo@$digest")"
[[ "$version" =~ ^45\.[0-9]{8}\.[0-9]{6}$ ]] || { echo "Unexpected image version: $version" >&2; exit 1; }
mkdir -p "$out"
name="kinoite-$variant-$version.iso"
final="$out/$name"
[[ ! -e "$final" && ! -e "$final.sha256" && ! -e "$final.image" ]] || { echo "Output already exists: $final" >&2; exit 1; }
work="$(mktemp -d "$out/.build-$variant-XXXXXX")"
trap 'echo "If unsuccessful, partial files remain quarantined in: $work"' EXIT
# BlueBuild's installer uses the image tag as its installed update target.
# Keep this development tag unchanged. Recheck the digest after generation.
# The resulting deployment digest and signature policy MUST be checked in VM.
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$ref")" == "$digest" ]]
(cd "$work"; sudo -- "$cli" generate-iso --variant kinoite --iso-name "$name" image "$ref")
[[ -s "$work/$name" ]] || { echo "Expected ISO not generated" >&2; exit 1; }
[[ "$(skopeo inspect --format '{{.Digest}}' "docker://$ref")" == "$digest" ]] || {
    echo "Tag moved during ISO creation; do not use this ISO. Retry after builds finish." >&2; exit 1;
}
# Export only the already-published public certificate from the verified
# NVIDIA image. The signing private key is neither available nor needed.
if [[ "$variant" == nvidia ]]; then
    sudo podman pull "$repo@$digest"
    cid="$(sudo podman create --pull=never "$repo@$digest" /bin/true)"
    if ! sudo podman cp "$cid:/usr/share/kinoite/keys/nvidia-mok.der" "$work/nvidia-mok.der"; then
        sudo podman rm "$cid"; exit 1
    fi
    sudo podman rm "$cid"
    sudo chmod 0644 "$work/nvidia-mok.der"
    openssl x509 -inform DER -in "$work/nvidia-mok.der" -noout -subject -fingerprint -sha256
    [[ ! -e "$out/$name.nvidia-mok.der" ]]
    cp "$work/nvidia-mok.der" "$out/$name.nvidia-mok.der"
fi
mv -n "$work/$name" "$final"
[[ ! -e "$work/$name" ]] || { echo "Output collision; not overwritten" >&2; exit 1; }
(cd "$out"; sha256sum "$name" > "$name.sha256")
printf 'reference=%s\ndigest=%s\nversion=%s\n' "$ref" "$digest" "$version" > "$final.image"
trap - EXIT
echo "Created $final; verify its checksum, then VM-test the installed version, digest and signed update policy."
