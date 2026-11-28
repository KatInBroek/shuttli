#!/usr/bin/env bash
# Archive, sign and upload the iOS app to App Store Connect (TestFlight).
#
# Runs on macOS with Xcode. Required environment (never commit these; see docs/mobile/release.md):
#   IOS_DISTRIBUTION_P12_B64, IOS_DISTRIBUTION_P12_PASSWORD   Apple Distribution certificate
#   SHUTTLI_IOS_APPSTORE_PROFILE_B64                          App Store provisioning profile
#   APP_STORE_CONNECT_API_KEY_ID, APP_STORE_CONNECT_API_ISSUER_ID, APP_STORE_CONNECT_API_KEY_P8
#   APPLE_TEAM_ID
# Optional: SHUTTLI_BUILD_NUMBER (default: minutes since 2026-01-01 UTC, strictly increasing).
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo_dir"
[[ $(uname -s) == Darwin ]] || { echo "iOS releases require macOS and Xcode" >&2; exit 1; }
for name in IOS_DISTRIBUTION_P12_B64 IOS_DISTRIBUTION_P12_PASSWORD SHUTTLI_IOS_APPSTORE_PROFILE_B64 \
            APP_STORE_CONNECT_API_KEY_ID APP_STORE_CONNECT_API_ISSUER_ID APP_STORE_CONNECT_API_KEY_P8 APPLE_TEAM_ID; do
    [[ -n ${!name:-} ]] || { echo "Missing $name" >&2; exit 1; }
done
export SHUTTLI_BUILD_NUMBER=${SHUTTLI_BUILD_NUMBER:-$(( ($(date -u +%s) - 1767225600) / 60 ))}

secrets=$(mktemp -d)
chmod 700 "$secrets"
keychain="$secrets/shuttli-signing.keychain-db"
keychain_password=$(openssl rand -hex 24)
profile_dirs=("$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles")
original_keychains=$(security list-keychains -d user | tr -d '"')
cleanup() {
    # shellcheck disable=SC2086 # restore the original search list word by word
    security list-keychains -d user -s $original_keychains >/dev/null 2>&1 || true
    security delete-keychain "$keychain" >/dev/null 2>&1 || true
    [[ -n ${profile_uuid:-} ]] && for dir in "${profile_dirs[@]}"; do rm -f "$dir/$profile_uuid.mobileprovision"; done
    rm -rf "$secrets"
}
trap cleanup EXIT

# Temporary keychain holding only the distribution identity.
printf %s "$IOS_DISTRIBUTION_P12_B64" | base64 -D > "$secrets/dist.p12"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$secrets/dist.p12" -k "$keychain" -f pkcs12 -P "$IOS_DISTRIBUTION_P12_PASSWORD" \
    -T /usr/bin/codesign -T /usr/bin/security >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" "$keychain" >/dev/null
# shellcheck disable=SC2086
security list-keychains -d user -s "$keychain" $original_keychains
identity=$(security find-identity -v -p codesigning "$keychain" | sed -n 's/.*"\(Apple Distribution: [^"]*\)".*/\1/p' | head -1)
[[ -n $identity ]] || { echo "No Apple Distribution identity in the certificate bundle" >&2; exit 1; }

# Provisioning profile.
printf %s "$SHUTTLI_IOS_APPSTORE_PROFILE_B64" | base64 -D > "$secrets/profile.mobileprovision"
security cms -D -i "$secrets/profile.mobileprovision" > "$secrets/profile.plist"
profile_uuid=$(plutil -extract UUID raw "$secrets/profile.plist")
profile_name=$(plutil -extract Name raw "$secrets/profile.plist")
for dir in "${profile_dirs[@]}"; do
    mkdir -p "$dir"
    cp "$secrets/profile.mobileprovision" "$dir/$profile_uuid.mobileprovision"
done

# Generate bindings, XCFramework and the Xcode project, then archive with manual signing.
bash tools/mobile/build_ios.sh --generate-only
bundle_id=$(sed -n 's/^ *PRODUCT_BUNDLE_IDENTIFIER: *\(org\.katinbroek\.shuttli\)$/\1/p' apps/ios/project.yml | head -1)
archive="target/mobile-ios/Shuttli.xcarchive"
rm -rf "$archive"
xcodebuild archive -project apps/ios/Shuttli.xcodeproj -scheme Shuttli -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" \
    -derivedDataPath target/ios-release-derived \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
    CODE_SIGN_IDENTITY="$identity" PROVISIONING_PROFILE_SPECIFIER="$profile_name" \
    OTHER_CODE_SIGN_FLAGS="--keychain $keychain"

cat > "$secrets/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$APPLE_TEAM_ID</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key><dict><key>$bundle_id</key><string>$profile_name</string></dict>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
printf %s "$APP_STORE_CONNECT_API_KEY_P8" > "$secrets/AuthKey.p8"
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$secrets/ExportOptions.plist" \
    -exportPath target/mobile-ios/export \
    -authenticationKeyPath "$secrets/AuthKey.p8" \
    -authenticationKeyID "$APP_STORE_CONNECT_API_KEY_ID" \
    -authenticationKeyIssuerID "$APP_STORE_CONNECT_API_ISSUER_ID"
echo "Uploaded build $SHUTTLI_BUILD_NUMBER to App Store Connect; it appears in TestFlight after processing."
