#!/usr/bin/env bash
# Prepares patched copies of pub.dev packages under build/, selected by
# pubspec_overrides.yaml. Optional trailing arguments name a release URL and
# pairs of target triple and sha256: build-<triple>.zip from that URL is
# unpacked into prebuilt/<triple>/ of the package.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)

prepare() {
    local name=$1 version=$2 archive_sha256=$3 patch="$root/patches/$4"
    shift 4
    local destination="$root/build/${name//_/-}"
    local relative=${destination#"$root/"}
    local marker="$archive_sha256${*:+ $*}"

    if [[ -e "$destination" ]]; then
        if [[ -f "$destination/.fluffychat-archive.sha256" ]] &&
            [[ "$(cat "$destination/.fluffychat-archive.sha256")" == "$marker" ]] &&
            git -C "$root" apply --directory="$relative" --reverse --check "$patch"; then
            echo "Patched $name is already prepared."
            return
        fi
        echo "Refusing to replace existing $destination; move it aside first." >&2
        exit 1
    fi

    temporary=$(mktemp -d "$destination.XXXXXX")
    trap 'rm -rf "$temporary"' EXIT
    curl --fail --silent --show-error --location --output "$temporary/archive.tar.gz" \
        "https://pub.dev/api/archives/$name-$version.tar.gz"
    echo "$archive_sha256  $temporary/archive.tar.gz" | sha256sum --check --quiet
    mkdir "$temporary/package"
    tar -xzf "$temporary/archive.tar.gz" -C "$temporary/package"
    git -C "$root" apply --directory="${temporary#"$root/"}/package" --check "$patch"
    git -C "$root" apply --directory="${temporary#"$root/"}/package" "$patch"
    if (($#)); then
        local base=$1 triple sha256
        shift
        while (($#)); do
            triple=$1 sha256=$2
            shift 2
            curl --fail --silent --show-error --location --output "$temporary/$triple.zip" \
                "$base/build-$triple.zip"
            echo "$sha256  $temporary/$triple.zip" | sha256sum --check --quiet
            python3 -m zipfile -e "$temporary/$triple.zip" "$temporary/package/prebuilt/$triple"
        done
    fi
    printf '%s\n' "$marker" > "$temporary/package/.fluffychat-archive.sha256"
    mv "$temporary/package" "$destination"
    rm -rf "$temporary"
    trap - EXIT
    echo "Prepared patched $name at $destination."
}

mkdir -p "$root/build"
prepare flutter_vodozemac 0.10.0 \
    2849dcd1ceb057f172bfa97ad949925e92e2276c69c3d98b998766fc932e93fc \
    flutter-vodozemac-compile-sdk.patch
prepare flutter_shortcuts_new 2.0.0 \
    16ee1c8a9bc9586b5117ebb774a8ff6b396f856743e97251eb483c4dc5769d7f \
    flutter-shortcuts-new-compile-sdk.patch
prepare livekit_ffi 0.16.0 \
    7493220fa57b5bbee86084db666b0d90c0f1881b419368d6d5dfbdf4c899a1ec \
    livekit-ffi-prebuilt.patch \
    https://github.com/livekit/rust-sdks/releases/download/livekit-ffi/v0.16.0 \
    x86_64-unknown-linux-gnu f7484119455dab4aaf1d1755dc99df3052598fead0777d42d73e8e9bdc0290ff \
    aarch64-linux-android 45c5b992283a27afc5579c33103fdad220ea5b04431e3bade7cd8d29abc4a7ae
