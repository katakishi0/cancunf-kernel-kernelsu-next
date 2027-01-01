#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
ANDROID_TARGET_VERSION="${ANDROID_TARGET_VERSION:?ANDROID_TARGET_VERSION must be 15, 16, or 17}"
[[ "$ANDROID_TARGET_VERSION" == 15 || "$ANDROID_TARGET_VERSION" == 16 || "$ANDROID_TARGET_VERSION" == 17 ]]
[[ -s "$DIST_DIR/SHA256SUMS" ]]
ZIP_FILE=("$DIST_DIR"/ProfilerX-cancunf-Android"${ANDROID_TARGET_VERSION}"-*-KSU-Next-3.5.0.zip)
[[ -s "${ZIP_FILE[0]}" ]]

if [[ "$GITHUB_REF" == refs/tags/v* ]]; then
    TAG="${GITHUB_REF#refs/tags/}-android${ANDROID_TARGET_VERSION}"
    TITLE="Profiler X Cancunf Android ${ANDROID_TARGET_VERSION} ${GITHUB_REF#refs/tags/}"
    PRERELEASE=false
elif [[ "$GITHUB_REF" == refs/heads/main ]]; then
    TAG="nightly-android${ANDROID_TARGET_VERSION}-$(date -u +%Y%m%d)-${GITHUB_SHA:0:8}"
    TITLE="Profiler X Cancunf Android ${ANDROID_TARGET_VERSION} nightly ${GITHUB_SHA:0:8}"
    PRERELEASE=true
else
    TAG="manual-android${ANDROID_TARGET_VERSION}-$(date -u +%Y%m%d)-${GITHUB_SHA:0:8}"
    TITLE="Profiler X Cancunf Android ${ANDROID_TARGET_VERSION} build ${GITHUB_SHA:0:8}"
    PRERELEASE=true
fi

NOTES=$(cat <<EOF
Automated experimental **Profiler X** build for the Motorola moto g54 5G (\`cancunf\`), targeting Android ${ANDROID_TARGET_VERSION}.

Assets include a target-version-gated AnyKernel3 installer ZIP, \`Image.gz\`, \`mt6855.dtb\`, \`dtbo.img\`, build configuration, module lists, metadata, and SHA-256 checksums. The installer checks the device codename and Android release before proceeding.

**Compilation success is not a boot or compatibility test.** No physical-device validation was performed, and this release is not verified against a specific Lunaris build, ROM fingerprint, vendor image, or module ABI. A matching base \`boot.img\` and verified boot-header/ramdisk data are unavailable, so no \`boot.img\` is generated. Do not treat the Android version gate as proof of ROM compatibility.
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
