#!/usr/bin/env bash
# Generate App Store screenshots on fresh simulators: a 6.9" iPhone and a 13" iPad,
# the two sizes App Store Connect requires for an iPhone + iPad app.
#
# Usage (macOS with Xcode 26+): bash tools/mobile/ios_store_screenshots.sh
# Output: target/ios-store-screenshots/<device>/<NN-screen>.png
set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo_dir"
[[ $(uname -s) == Darwin ]] || { echo "Screenshots require macOS and Xcode" >&2; exit 1; }
out="$repo_dir/target/ios-store-screenshots"
rm -rf "$out" target/ios-screenshots-*.xcresult
mkdir -p "$out"

bash tools/mobile/build_ios.sh --generate-only

# device-key | device name shown in the app | preferred device types (first available wins) | expected portrait size
devices=(
  "iphone-6.9|iPhone|iPhone 17 Pro Max,iPhone 16 Pro Max|1320x2868"
  "ipad-13|iPad|iPad Pro 13-inch (M5),iPad Pro 13-inch (M4)|2064x2752"
)
runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
rs = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
if not rs: raise SystemExit("No iOS simulator runtime")
print(max(rs, key=lambda r: [int(x) for x in r["version"].split(".")])["identifier"])')
echo "Runtime: $runtime"

created=()
cleanup() { for id in "${created[@]:-}"; do [[ -n $id ]] && xcrun simctl delete "$id" >/dev/null 2>&1 || true; done; }
trap cleanup EXIT

for entry in "${devices[@]}"; do
  IFS='|' read -r key display_name candidates expected <<<"$entry"
  type_id=$(xcrun simctl list devicetypes -j | CANDIDATES="$candidates" python3 -c '
import json, os, sys
types = {t["name"]: t["identifier"] for t in json.load(sys.stdin)["devicetypes"]}
for name in os.environ["CANDIDATES"].split(","):
    if name in types: print(types[name]); break
else: raise SystemExit("None of these device types is available: " + os.environ["CANDIDATES"])')
  # The app shows the device name in Settings, so give it a plain one.
  udid=$(xcrun simctl create "$display_name" "$type_id" "$runtime")
  created+=("$udid")
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
  xcrun simctl ui "$udid" appearance light

  result="target/ios-screenshots-$key.xcresult"
  TEST_RUNNER_SHUTTLI_STORE_SCREENSHOTS=1 xcodebuild test -project apps/ios/Shuttli.xcodeproj -scheme Shuttli \
    -destination "platform=iOS Simulator,id=$udid" -derivedDataPath target/ios-derived \
    -resultBundlePath "$result" -only-testing:ShuttliUITests/StoreScreenshotTests \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-

  raw="$out/.raw-$key"
  xcrun xcresulttool export attachments --path "$result" --output-path "$raw"
  python3 - "$raw" "$out/$key" "$expected" <<'PY'
import json, re, shutil, subprocess, sys
from pathlib import Path
raw, dest, expected = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
dest.mkdir(parents=True, exist_ok=True)
found = 0
for test in json.loads((raw / "manifest.json").read_text()):
    for att in test.get("attachments", []):
        m = re.match(r"(\d\d-[a-z-]+)", att.get("suggestedHumanReadableName", ""))
        if not m: continue
        target = dest / f"{m.group(1)}.png"
        shutil.copy(raw / att["exportedFileName"], target)
        info = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", str(target)],
                              capture_output=True, text=True, check=True).stdout
        w = re.search(r"pixelWidth: (\d+)", info).group(1); h = re.search(r"pixelHeight: (\d+)", info).group(1)
        if f"{w}x{h}" != expected:
            raise SystemExit(f"{target.name}: {w}x{h}, expected {expected}")
        print(f"{dest.name}/{target.name} {w}x{h}"); found += 1
if found != 3:
    raise SystemExit(f"Expected 3 screenshots for {dest.name}, found {found}")
PY
  rm -rf "$raw"
  xcrun simctl shutdown "$udid" || true
done
echo "Screenshots in $out"
