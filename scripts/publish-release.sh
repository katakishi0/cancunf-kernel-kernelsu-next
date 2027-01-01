#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${GITHUB_SHA:?GITHUB_SHA is required}"

EXPECTED_ZIPS=(
    ProfilerX-Android15-KernelSU.zip
    ProfilerX-Android16-KernelSU.zip
    ProfilerX-Android17-KernelSU.zip
    ProfilerX-Android15-Optimized-Schedutil.zip
    ProfilerX-Android16-Optimized-Schedutil.zip
    ProfilerX-Android17-Optimized-Schedutil.zip
)
for name in "${EXPECTED_ZIPS[@]}"; do
    [[ -s "$DIST_DIR/$name" ]] || { echo "Missing release ZIP: $name" >&2; exit 1; }
done

shopt -s nullglob
ZIP_FILES=("$DIST_DIR"/*.zip)
[[ "${#ZIP_FILES[@]}" -eq "${#EXPECTED_ZIPS[@]}" ]] || {
    echo "Expected exactly ${#EXPECTED_ZIPS[@]} ZIPs; found ${#ZIP_FILES[@]}" >&2
    exit 1
}

# Number the consolidated releases independently of older nightly release tags.
mapfile -t RELEASE_TAGS < <(
    gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq '.[].tag_name'
)
mapfile -t PROJECT_TAGS < <(
    gh api --paginate "repos/$GITHUB_REPOSITORY/git/matching-refs/tags/profilerx-v" --jq '.[].ref | sub("^refs/tags/"; "")'
)
LATEST_VERSION=0
for tag in "${RELEASE_TAGS[@]}" "${PROJECT_TAGS[@]}"; do
    if [[ "$tag" =~ ^profilerx-v([0-9]+)$ ]]; then
        number="${BASH_REMATCH[1]}"
        if (( number > LATEST_VERSION )); then LATEST_VERSION="$number"; fi
    fi
done
RELEASE_VERSION=$((LATEST_VERSION + 1))
RELEASE_TAG="profilerx-v${RELEASE_VERSION}"
RELEASE_TITLE="Profiler X V${RELEASE_VERSION} | Android 15, 16 & 17"
PREVIOUS_TAG=""
if (( LATEST_VERSION > 0 )); then PREVIOUS_TAG="profilerx-v${LATEST_VERSION}"; fi

if [[ -n "$PREVIOUS_TAG" ]]; then
    CHANGELOG="$(git log --no-merges --format='- %s (%h)' "${PREVIOUS_TAG}..${GITHUB_SHA}")"
else
    CHANGELOG="$(awk -v heading="## V${RELEASE_VERSION}" '
        $0 == heading { active = 1; next }
        active && /^## / { exit }
        active { print }
    ' "$ROOT_DIR/CHANGELOG.md")"
fi
if [[ -z "${CHANGELOG//[[:space:]]/}" ]]; then
    CHANGELOG="- Build and packaging updates for this Profiler X release."
fi

CHECKSUMS=""
for zip in "${ZIP_FILES[@]}"; do
    digest="$(sha256sum "$zip" | awk '{print $1}')"
    printf -v checksum_line -- '- %s: `%s`\n' "$(basename "$zip")" "$digest"
    CHECKSUMS+="$checksum_line"
done

NOTES="$(cat <<EOF
Profiler X community kernel packages for Motorola moto g54 5G (\`cancunf\`).

This single release contains six ZIPs: Android 15, 16, and 17, each in the standard KernelSU-Next profile and the optimized Schedutil profile. Only installer ZIPs are attached.

## Profiles

- **KernelSU:** KernelSU-Next v3.5.0 built into the kernel; preserves the DragonHeart defconfig's performance governor default.
- **Optimized-Schedutil:** same KernelSU-Next integration, with Schedutil selected as the default CPU-frequency governor; the performance governor remains available. This profile does not overclock or change voltage tables.

The recommended separate Manager app is the standard KernelSU-Next v3.5.0 APK: https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.5.0/KernelSU_Next_v3.5.0_33808-release.apk . The Manager is not included in these ZIPs.

## Changelog

$CHANGELOG

## ZIP SHA-256

$CHECKSUMS

## Compatibility note

The installer checks the device codename and Android major version. Those checks do not prove ROM-specific compatibility. Builds have not been boot-tested on hardware; match the ROM's vendor modules, partition layout, DTB/DTBO, and kernel ABI before installation.
EOF
)
"

gh release create "$RELEASE_TAG" "${ZIP_FILES[@]}" \
    --repo "$GITHUB_REPOSITORY" \
    --target "$GITHUB_SHA" \
    --title "$RELEASE_TITLE" \
    --notes "$NOTES" \
    --prerelease

echo "Published $RELEASE_TITLE ($RELEASE_TAG) with ${#ZIP_FILES[@]} ZIP assets."
