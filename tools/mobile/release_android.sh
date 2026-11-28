#!/usr/bin/env bash
# Build a signed Android App Bundle for Google Play.
#
# Required environment (never commit these; see docs/mobile/release.md):
#   ANDROID_UPLOAD_KEYSTORE_B64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
# Optional: SHUTTLI_BUILD_NUMBER (default: minutes since 2026-01-01 UTC, strictly increasing).
# Output: target/mobile-android/shuttli-<version>-<build>.aab
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo_dir"
for name in ANDROID_UPLOAD_KEYSTORE_B64 ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS ANDROID_KEY_PASSWORD; do
    [[ -n ${!name:-} ]] || { echo "Missing $name" >&2; exit 1; }
done
export SHUTTLI_BUILD_NUMBER=${SHUTTLI_BUILD_NUMBER:-$(( ($(date -u +%s) - 1767225600) / 60 ))}

keystore_dir=$(mktemp -d)
trap 'rm -rf "$keystore_dir"' EXIT
chmod 700 "$keystore_dir"
printf %s "$ANDROID_UPLOAD_KEYSTORE_B64" | base64 -d > "$keystore_dir/upload.jks"
export SHUTTLI_UPLOAD_KEYSTORE="$keystore_dir/upload.jks"

bash tools/mobile/build_android.sh --store-bundle

bundle=apps/android/app/build/outputs/bundle/release/app-release.aab
# jarsigner exits 0 for unsigned jars too, so require the "jar verified" line.
jarsigner -verify "$bundle" | grep -q '^jar verified' || { echo "Bundle is not signed" >&2; exit 1; }
version=$(grep -m1 -A3 '^\[workspace.package\]' Cargo.toml | sed -n 's/^version = "\(.*\)"/\1/p')
out="target/mobile-android/shuttli-$version-$SHUTTLI_BUILD_NUMBER.aab"
mkdir -p target/mobile-android
cp "$bundle" "$out"
echo "Signed bundle: $out (versionCode $SHUTTLI_BUILD_NUMBER)"
