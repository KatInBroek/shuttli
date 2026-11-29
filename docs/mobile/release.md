# Mobile store releases

Status: TestFlight (internal) and the Google Play internal testing track. Google Play: 0.1.4 is available to internal testers and the
store listing and policy declarations are in review. App Store Connect: the app record, internal tester group and signing are set up. Public App Store review and
Play production access are separate release decisions that follow the real-device gates in the
[iOS plan](ios-development-plan.md) and [Android specification](android.md).

| | iOS | Android |
| --- | --- | --- |
| Store name | Shuttli Clipboard | Shuttli Clipboard |
| Identifier | `org.katinbroek.shuttli` | `org.katinbroek.shuttli` |
| Destination | App Store Connect → TestFlight | Play Console → Internal testing |
| Build script | `tools/mobile/release_ios.sh` (macOS) | `tools/mobile/release_android.sh` + `tools/mobile/play_upload.py` |

The home-screen name still comes from `branding/name.txt`. Store pages link the
[support page](https://katinbroek.github.io/shuttli/) and
[privacy policy](https://katinbroek.github.io/shuttli/privacy.html), published from `site/` by the
`pages` workflow.

## Toolchain

App Store Connect only accepts builds made with Xcode 26 (iOS 26 SDK) or later, and from April 2027 Xcode 27; the
release job runs on the `macos-26` runner and fails early on an older Xcode. The bundle declares portrait on iPhone and all
orientations on iPad, which App Store validation requires for iPad multitasking.

## Build numbers

Both stores require a strictly increasing build number. Release scripts use `SHUTTLI_BUILD_NUMBER` if set,
otherwise the number of minutes since 2026-01-01 UTC, so builds from any branch or machine keep increasing.
The marketing version is the workspace version in `Cargo.toml`. Ordinary CI builds keep build number 4.

## Credentials

Releases run from the manual `mobile-release` workflow. Its secrets belong to the `store-release`
GitHub environment, which only the default branch may use. Pull requests and forks never receive them.
Never commit signing material, export it in logs or attach it to artifacts.

| Secret | Purpose |
| --- | --- |
| `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_API_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_P8` | App Store Connect API key (App Manager) used to upload |
| `APPLE_TEAM_ID` | Apple Developer team that owns the bundle identifier |
| `IOS_DISTRIBUTION_P12_B64`, `IOS_DISTRIBUTION_P12_PASSWORD` | Apple Distribution certificate and key (base64 PKCS#12) |
| `SHUTTLI_IOS_APPSTORE_PROFILE_B64` | App Store provisioning profile for the bundle identifier (base64) |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | Play Developer API service account with release permissions |
| `ANDROID_UPLOAD_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Play upload key (base64 PKCS#12 keystore) |

The release scripts read the same variables when run locally. The iOS script imports the certificate into a
temporary keychain and removes it, the profile and the API key file when it exits. The Android script decodes
the keystore to a temporary directory that is deleted afterwards.

The distribution certificate and provisioning profile expire after one year. Renew them before expiry, update
the secrets, and run a release to confirm.

## Releasing

1. Merge the release commit to `main` and wait for CI to pass.
2. Run **Actions → mobile-release → Run workflow** and choose the platforms.
3. iOS: the build appears in TestFlight after Apple finishes processing. Internal testers must be App Store
   Connect users of the team.
4. Android: until the app's first release has been rolled out in Play Console, uploads are created as
   `draft` releases on the internal track; review and roll them out in Play Console. After that, choose
   `completed` to make uploads available to internal testers immediately.

## Store screenshots

App Store screenshots come from the manual `ios-screenshots` workflow (also run on pull requests that change it):
fresh 6.9" iPhone and 13" iPad simulators, English, neutral status bar, via `tools/mobile/ios_store_screenshots.sh` and
the `StoreScreenshotTests` UI test. Download the `ios-app-store-screenshots` artifact. Google Play screenshots are made
on an Android emulator and kept outside the repository.

## First-time and per-store manual steps

- The App Store Connect app record and Play Console app cannot be created through the APIs; they exist now. Once the Play app
  existed, the first bundle could be uploaded through the API; no manual upload was needed.
- Both apps link the privacy policy from Settings → About, as Google Play requires an in-app link.
- Play App Signing: the first bundle enrolls the upload key; Google then manages the app signing key.
- Before broader testing, complete the store questionnaires in each console (app privacy / data safety,
  content rating, target audience, export compliance). The iOS build declares
  `ITSAppUsesNonExemptEncryption = NO` because Shuttli uses only standard TLS.
- Play production access for a personal developer account requires a closed test with at least 12 testers
  for 14 consecutive days.
- App Review and Play review need a way to exercise the app: Shuttli requires Tailscale and a desktop peer,
  so review notes must explain the setup or provide a demonstration video.

## Desktop releases

Windows and Linux packages are published by the `desktop-release` workflow. Bump `version` in the
workspace `Cargo.toml` on `main`, then run the workflow from the Actions tab (or push the matching
`v<version>` tag). It builds both packages, publishes them as the latest release `v<version>` with
`SHA256SUMS` and build metadata, and deletes older releases; their git tags are kept.

