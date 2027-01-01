#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${GITHUB_SHA:?GITHUB_SHA is required}"

STANDARD_ZIPS=(
    ProfilerX-Android15-KernelSU.zip
    ProfilerX-Android16-KernelSU.zip
    ProfilerX-Android17-KernelSU.zip
)
OPTIMIZED_ZIPS=(
    ProfilerX-Android15-Optimized-Schedutil.zip
    ProfilerX-Android16-Optimized-Schedutil.zip
    ProfilerX-Android17-Optimized-Schedutil.zip
)
EXPECTED_ZIPS=("${STANDARD_ZIPS[@]}" "${OPTIMIZED_ZIPS[@]}")
for name in "${EXPECTED_ZIPS[@]}"; do
    [[ -s "$DIST_DIR/$name" ]] || { echo "Missing release ZIP: $name" >&2; exit 1; }
done

shopt -s nullglob
ZIP_FILES=("$DIST_DIR"/*.zip)
[[ "${#ZIP_FILES[@]}" -eq "${#EXPECTED_ZIPS[@]}" ]] || {
    echo "Expected exactly ${#EXPECTED_ZIPS[@]} ZIPs; found ${#ZIP_FILES[@]}" >&2
    exit 1
}

mapfile -t RELEASE_TAGS < <(
    gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq '.[].tag_name'
)
mapfile -t PROJECT_TAGS < <(
    gh api --paginate "repos/$GITHUB_REPOSITORY/git/matching-refs/tags/profilerx-" --jq '.[].ref | sub("^refs/tags/"; "")'
)
ALL_TAGS=("${RELEASE_TAGS[@]}" "${PROJECT_TAGS[@]}")

LATEST_STANDARD=0
LATEST_OPTIMIZED=0
for tag in "${ALL_TAGS[@]}"; do
    if [[ "$tag" =~ ^profilerx-v([0-9]+)$ ]]; then
        number="${BASH_REMATCH[1]}"
        (( number > LATEST_STANDARD )) && LATEST_STANDARD="$number"
    elif [[ "$tag" =~ ^profilerx-optimized-v0\.([0-9]+)$ ]]; then
        number="${BASH_REMATCH[1]}"
        (( number > LATEST_OPTIMIZED )) && LATEST_OPTIMIZED="$number"
    fi
done

STANDARD_VERSION=$((LATEST_STANDARD + 1))
STANDARD_TAG="profilerx-v${STANDARD_VERSION}"
STANDARD_TITLE="Profiler X V${STANDARD_VERSION} | Android 15, 16 & 17"
STANDARD_PREVIOUS=""
(( LATEST_STANDARD > 0 )) && STANDARD_PREVIOUS="profilerx-v${LATEST_STANDARD}"

OPTIMIZED_VERSION=$((LATEST_OPTIMIZED + 1))
OPTIMIZED_TAG="profilerx-optimized-v0.${OPTIMIZED_VERSION}"
OPTIMIZED_TITLE="Profiler X 0.${OPTIMIZED_VERSION} Optimized | Android 15, 16 & 17"
OPTIMIZED_PREVIOUS=""
(( LATEST_OPTIMIZED > 0 )) && OPTIMIZED_PREVIOUS="profilerx-optimized-v0.${LATEST_OPTIMIZED}"

get_changelog() {
    local previous_tag="$1"
    local heading="$2"
    local changes=""
    if [[ -n "$previous_tag" ]] && git rev-parse --verify -q "refs/tags/$previous_tag" >/dev/null; then
        changes="$(git log --no-merges --format='- %s (%h)' "${previous_tag}..${GITHUB_SHA}")"
    fi
    if [[ -z "${changes//[[:space:]]/}" ]]; then
        changes="$(awk -v heading="$heading" '
            $0 == heading { active = 1; next }
            active && /^## / { exit }
            active { print }
        ' "$ROOT_DIR/CHANGELOG.md")"
    fi
    if [[ -z "${changes//[[:space:]]/}" ]]; then
        changes="- Build and packaging updates for this Profiler X release."
    fi
    printf '%s' "$changes"
}

make_checksums() {
    local checksums=""
    local name digest line
    for name in "$@"; do
        digest="$(sha256sum "$DIST_DIR/$name" | awk '{print $1}')"
        printf -v line -- '- %s: `%s`\n' "$name" "$digest"
        checksums+="$line"
    done
    printf '%s' "$checksums"
}

STANDARD_CHANGELOG="$(get_changelog "$STANDARD_PREVIOUS" "## V${STANDARD_VERSION}")"
STANDARD_CHECKSUMS="$(make_checksums "${STANDARD_ZIPS[@]}")"
STANDARD_NOTES="$(cat <<EOF
Profiler X standard KernelSU-Next kernel packages for Motorola moto g54 5G (\`cancunf\`).

This release contains three installer ZIPs: Android 15, 16, and 17. It is the standard profile; the optimized Schedutil builds are published separately. Only ZIP installers are attached.

## Profile

KernelSU-Next v3.5.0 is integrated into the kernel. The DragonHeart defconfig's \`performance\` governor default is preserved. The separate KernelSU-Next Manager APK is not included: https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.5.0/KernelSU_Next_v3.5.0_33808-release.apk

This profile does not include CPU overclocking or voltage-table changes.

## Changelog

$STANDARD_CHANGELOG

## ZIP SHA-256

$STANDARD_CHECKSUMS

## Validation status

ZIP integrity, installer syntax, and synthetic slot-metadata checks passed during packaging. Physical-device boot and stability testing have not been performed. Confirm the exact ROM fingerprint, vendor modules, partition layout, DTB/DTBO, and kernel ABI before installation.
EOF
)"

gh release create "$STANDARD_TAG" \
    "$DIST_DIR/${STANDARD_ZIPS[0]}" \
    "$DIST_DIR/${STANDARD_ZIPS[1]}" \
    "$DIST_DIR/${STANDARD_ZIPS[2]}" \
    --repo "$GITHUB_REPOSITORY" \
    --target "$GITHUB_SHA" \
    --title "$STANDARD_TITLE" \
    --notes "$STANDARD_NOTES" \
    --prerelease

OPTIMIZED_CHANGELOG="$(get_changelog "$OPTIMIZED_PREVIOUS" "## Optimized 0.${OPTIMIZED_VERSION}")"
OPTIMIZED_CHECKSUMS="$(make_checksums "${OPTIMIZED_ZIPS[@]}")"
OPTIMIZED_NOTES="$(cat <<EOF
Profiler X optimized Schedutil kernel packages for Motorola moto g54 5G (\`cancunf\`).

This separate optimized release contains three installer ZIPs: Android 15, 16, and 17. The standard KernelSU-Next profile is published as a different Profiler X release. Only ZIP installers are attached.

## Optimized profile

KernelSU-Next v3.5.0 is integrated into the kernel. The \`schedutil\` CPU-frequency governor is selected by default; the \`performance\` governor remains available. The separate KernelSU-Next Manager APK is not included: https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.5.0/KernelSU_Next_v3.5.0_33808-release.apk

This profile changes the default governor only. It does not add CPU overclocking, voltage changes, extra frequency tables, or KernelSU modules.

## Changelog

$OPTIMIZED_CHANGELOG

## ZIP SHA-256

$OPTIMIZED_CHECKSUMS

## Validation status

ZIP integrity, installer syntax, and synthetic slot-metadata checks passed during packaging. Physical-device boot and stability testing have not been performed. Confirm the exact ROM fingerprint, vendor modules, partition layout, DTB/DTBO, and kernel ABI before installation.
EOF
)"

gh release create "$OPTIMIZED_TAG" \
    "$DIST_DIR/${OPTIMIZED_ZIPS[0]}" \
    "$DIST_DIR/${OPTIMIZED_ZIPS[1]}" \
    "$DIST_DIR/${OPTIMIZED_ZIPS[2]}" \
    --repo "$GITHUB_REPOSITORY" \
    --target "$GITHUB_SHA" \
    --title "$OPTIMIZED_TITLE" \
    --notes "$OPTIMIZED_NOTES" \
    --prerelease

echo "Published $STANDARD_TITLE ($STANDARD_TAG) and $OPTIMIZED_TITLE ($OPTIMIZED_TAG)."
