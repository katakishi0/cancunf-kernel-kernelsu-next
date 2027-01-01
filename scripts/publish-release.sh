#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
[[ -s "$DIST_DIR/SHA256SUMS" ]]
ZIP_FILE=("$DIST_DIR"/DragonHeart-cancunf-*-KSU-Next-3.5.0.zip)
[[ -s "${ZIP_FILE[0]}" ]]

if [[ "$GITHUB_REF" == refs/tags/v* ]]; then
    TAG="${GITHUB_REF#refs/tags/}"
    TITLE="Cancunf KernelSU-Next ${TAG}"
    PRERELEASE=false
elif [[ "$GITHUB_REF" == refs/heads/main ]]; then
    TAG="nightly-$(date -u +%Y%m%d)-${GITHUB_SHA:0:8}"
    TITLE="Cancunf KernelSU-Next nightly ${TAG}"
    PRERELEASE=true
else
    TAG="manual-$(date -u +%Y%m%d)-${GITHUB_SHA:0:8}"
    TITLE="Cancunf KernelSU-Next build ${TAG}"
    PRERELEASE=true
fi

NOTES=$(cat <<'EOF'
Automated experimental build for the Motorola moto g54 5G (`cancunf`).

Assets include an AnyKernel3 installer ZIP, the kernel `Image.gz`, `mt6855.dtb`, `dtbo.img`, build configuration, module lists, and SHA-256 checksums.

**No boot test has been performed. This release is not verified for any specific installed Lunaris build.** The `boot.img` file is not generated because this workflow does not have a matching base boot image and verified ramdisk/header data. Do not flash unless you understand the device-specific recovery path and have verified ROM compatibility.
EOF
)

ASSETS=(
    "$DIST_DIR"/Image.gz
    "$DIST_DIR"/mt6855.dtb
    "$DIST_DIR"/dtbo.img
    "${ZIP_FILE[0]}"
    "$DIST_DIR"/kernel.config
    "$DIST_DIR"/System.map
    "$DIST_DIR"/build-info.txt
    "$DIST_DIR"/SHA256SUMS
    "$DIST_DIR"/modules.load.vendor_boot
    "$DIST_DIR"/modules.load.vendor_dlkm
    "$DIST_DIR"/modules.load.recovery
)
for asset in "${ASSETS[@]}"; do
    [[ -s "$asset" ]] || { echo "Missing release asset: $asset" >&2; exit 1; }
done

if gh release view "$TAG" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    gh release upload "$TAG" "${ASSETS[@]}" --repo "$GITHUB_REPOSITORY" --clobber
else
    CREATE_ARGS=(release create "$TAG" "${ASSETS[@]}" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --title "$TITLE" --notes "$NOTES")
    if [[ "$PRERELEASE" == true ]]; then
        CREATE_ARGS+=(--prerelease)
    fi
    gh "${CREATE_ARGS[@]}"
fi

echo "Published release: $TAG"
