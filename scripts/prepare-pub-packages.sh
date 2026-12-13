#!/usr/bin/env bash
# Prepares patched copies of pub.dev packages under build/, selected by
# pubspec_overrides.yaml. Version and archive sha256 come from the committed
# pubspec.lock; the working copy lists overridden packages as path sources.
# Optional trailing arguments name a release URL prefix and target triples:
# <prefix>/v<version>/build-<triple>.zip, checked against its published
# .sha256, is unpacked into prebuilt/<triple>/ of the package.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
lock=$(git -C "$root" show HEAD:pubspec.lock)

locked() {
    local value
    value=$(yq ".packages.$1.$2" <<<"$lock")
    if [[ -z "$value" || "$value" == null ]]; then
        echo "pubspec.lock has no $2 for $1" >&2
        exit 1
    fi
    printf '%s\n' "$value"
}

prepare() {
    local name=$1 patch="$root/patches/$2"
    shift 2
    local version archive_sha256
    version=$(locked "$name" version)
    archive_sha256=$(locked "$name" description.sha256)
    local destination="$root/build/${name//_/-}"
    local relative=${destination#"$root/"}
    local marker="$archive_sha256${*:+ $*}"

    if [[ -e "$destination" ]]; then
        if [[ -f "$destination/.fluffychat-archive.sha256" ]] &&
            [[ "$(cat "$destination/.fluffychat-archive.sha256")" == "$marker" ]] &&
            git -C "$root" apply --directory="$relative" --reverse --check "$patch"; then
            echo "Patched $name $version is already prepared."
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
        local url=$1/v$version triple sha256
        shift
        for triple in "$@"; do
            curl --fail --silent --show-error --location --output "$temporary/$triple.zip" \
                "$url/build-$triple.zip"
            sha256=$(curl --fail --silent --show-error --location "$url/build-$triple.zip.sha256")
            echo "${sha256%% *}  $temporary/$triple.zip" | sha256sum --check --quiet
            python3 -m zipfile -e "$temporary/$triple.zip" "$temporary/package/prebuilt/$triple"
        done
    fi
    printf '%s\n' "$marker" > "$temporary/package/.fluffychat-archive.sha256"
    mv "$temporary/package" "$destination"
    rm -rf "$temporary"
    trap - EXIT
    echo "Prepared patched $name $version at $destination."
}

mkdir -p "$root/build"
prepare matrix matrix-sdk-token-refresh.patch
prepare flutter_vodozemac flutter-vodozemac-compile-sdk.patch
prepare livekit_ffi livekit-ffi-prebuilt.patch \
    https://github.com/livekit/rust-sdks/releases/download/livekit-ffi \
    x86_64-unknown-linux-gnu aarch64-linux-android
