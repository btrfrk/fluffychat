# Matrix SDK token refresh patch

This personal build applies `matrix-sdk-token-refresh.patch` to the Matrix SDK
version in `pubspec.lock`. `scripts/prepare-pub-packages.sh` prepares it in
`build/matrix` like the other patched packages below.

Token refresh updates only the access token, expiry, and refresh token. It does
not rewrite encryption identity or sync state. The update checks the expected
refresh token inside a real SQLite/IndexedDB transaction so a delayed response
cannot overwrite a rotated or cleared session. Since 14.1.0 the SDK also keeps
the client data in secure storage, which `getClient()` lets override the box;
after a successful conditional update the tokens there are rewritten too.

The patch includes native token-refresh regression tests and shared box tests.
In the prepared SDK, run:

```bash
dart test test/token_refresh_test.dart test/box_test.dart
dart test test/box_test.dart --platform chrome
```

The SDK's native tests need the vodozemac library under `rust/target/debug/`
(see `test/fake_client.dart`): clone `famedly/dart-vodozemac` at the version
from the SDK's `pubspec.yaml`, move its `rust/` into the SDK tree and run
`cargo build` there. Without it the token refresh tests fail at the first
`pickledOlmAccount` check.

# Patched pub.dev packages

`scripts/prepare-pub-packages.sh` downloads the pub.dev archives of the versions
in the committed `pubspec.lock`, checks them against the lock's sha256, and
applies a patch from this directory into `build/<package>`.
`pubspec_overrides.yaml` selects the results. The script refuses to replace a
prepared package that differs, as after a version bump; move it aside first.

- `flutter-vodozemac-compile-sdk.patch`: resolves the build tool directory in
  cargokit's `run_build_tool.sh`: its cache key hashes a listing containing
  the path as spelled, and Gradle and rustc's linker setting spell it
  differently, so every other call reran `pub get`. Up to 0.8.1 it also made
  cargokit read `compileSdk`; 0.9.0 no longer reads `compileSdkVersion`,
  which failed to parse `android-37.0`.
- `livekit-ffi-prebuilt.patch`: the build hook takes the library for its
  target from `prebuilt/<triple>/` before falling back to a download. The
  script unpacks the release's Linux x64 and Android arm64 libraries there,
  checked against the release's published sha256, so builds and tests run
  offline. Without the patch the
  hook downloads again whenever the hooks runner's cache misses.

Run `flutter pub get` after changing `pubspec_overrides.yaml`; `flutter build`
does not re-resolve on its own.

# Personal Android release

The toolchain (Flutter, JDK, Android SDK, rustup) is a Nix devShell kept
outside this tree. Its shell keeps a writable Flutter SDK tree and the Rust
toolchain under `$FLUFFYCHAT_STATE_DIR` (default `~/.local/state/fluffychat`).
Inside it, build with the personal signing key:

```bash
scripts/prepare-pub-packages.sh && flutter pub get &&
ORG_GRADLE_PROJECT_personalRelease=true \
ORG_GRADLE_PROJECT_personalKeystore=/path/to/keystore.p12 \
ORG_GRADLE_PROJECT_personalKeyAlias=<alias> \
ORG_GRADLE_PROJECT_personalKeyPasswordFile=/path/to/password-file \
  flutter build apk --release --target-platform android-arm64
```

The Rust version is not pinned: cargokit installs rustup's current `stable`
on first use.

This builds `cx.linke.fluffychat`. The password file holds the keystore
password, which is also used as the key password. Every build must use the same
key, or installed copies cannot update in place.
