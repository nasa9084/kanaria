#!/bin/bash
# Take the App Store screenshots on an iPhone simulator with the real keyboard extension (Tests/Screenshots).
# Argument: which iPhone, as a regular expression on the simulator's name ("Pro$" for the medium display,
# the set App Store Connect requires, "Pro Max$" for the large display).
# Output: build/screenshots/*.png (named after the attachments, e.g. 01-flick.png)
set -euo pipefail

DEVICE_PATTERN="${1:?Pass a pattern for the simulator name, such as "Pro Max$"}"
EXPECTED=4

# The newest iOS runtime on which an iPhone matching the pattern exists or can be created (general runtimes first)
runtimes=$(xcrun simctl list runtimes available -j)
devices=$(xcrun simctl list devices available -j)
echo "$runtimes" | jq -r '.runtimes[] | select(.platform == "iOS") | .identifier'
# RUNTIME (optional): use only runtimes whose identifier contains it, such as "iOS-26"
candidates=$(echo "$runtimes" | jq -r --arg only "${RUNTIME:-}" '[.runtimes[] | select(.platform == "iOS") | select(.identifier | contains($only))]
  | sort_by([(.identifier | test("iOS-[0-9]+-[0-9]+$") | not), (.version | split(".") | map(-tonumber))]) | .[].identifier')
UDID=""
for runtime in $candidates; do
  UDID=$(echo "$devices" | jq -r --arg rt "$runtime" --arg p "$DEVICE_PATTERN" '.devices[$rt] // [] | map(select(.name | test("^iPhone.* " + $p))) | last | .udid // empty')
  if [ -n "$UDID" ]; then echo "Runtime: $runtime (existing simulator)"; break; fi
  devicetype=$(echo "$runtimes" | jq -r --arg rt "$runtime" --arg p "$DEVICE_PATTERN" '.runtimes[] | select(.identifier == $rt) | .supportedDeviceTypes
    | map(select(.name | test("^iPhone.* " + $p))) | last | .identifier // empty')
  if [ -n "$devicetype" ]; then
    echo "Runtime: $runtime, creating a simulator: $devicetype"
    UDID=$(xcrun simctl create "Screenshots" "$devicetype" "$runtime")
    break
  fi
done
[ -n "$UDID" ] || { echo "::error::No iPhone matching \"$DEVICE_PATTERN\" on any runtime"; exit 1; }
xcrun simctl list devices | grep "$UDID"

destination=(-project Kanaria.xcodeproj -scheme Screenshots -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build/DerivedData)
mkdir -p build
xcodebuild build-for-testing "${destination[@]}" -resultBundlePath build/screenshots-build.xcresult 2>&1 \
  | grep -E "error:|BUILD (SUCCEEDED|FAILED)|TEST BUILD (SUCCEEDED|FAILED)" || true

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b >/dev/null

# Install Kanaria and make its keyboard the only one (with emoji), as run-tests.sh does for extension-e2e
app=$(ls -d build/DerivedData/Build/Products/Debug-iphonesimulator/KeyboardApp.app)
extension_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/PlugIns/KeyboardAppExtension.appex/Info.plist")
xcrun simctl install "$UDID" "$app"
for domain in com.apple.Preferences -g; do
  xcrun simctl spawn "$UDID" defaults write $domain AppleKeyboards -array "$extension_id" "emoji@sw=Emoji"
  xcrun simctl spawn "$UDID" defaults write $domain AppleKeyboardsExpanded -bool YES
  xcrun simctl spawn "$UDID" defaults write $domain KeyboardsCurrentAndNext -array "$extension_id" "emoji@sw=Emoji"
  xcrun simctl spawn "$UDID" defaults write $domain KeyboardLastUsed -string "$extension_id"
done
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool YES
# Restart so the settings are read again
xcrun simctl shutdown "$UDID"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

# A clean status bar (Apple's usual 9:41, full battery and signal)
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100

# The simulator sometimes fails to launch the app; run the test again once then
xcodebuild test-without-building "${destination[@]}" -retry-tests-on-failure -test-iterations 2 \
  -resultBundlePath build/screenshots.xcresult 2>&1 \
  | grep -E "Test (Case|Suite)|error|XCTAssert" || true

rm -rf build/attachments build/screenshots
mkdir -p build/screenshots
xcrun xcresulttool export attachments --path build/screenshots.xcresult --output-path build/attachments
jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName] | @tsv' build/attachments/manifest.json \
  | while IFS=$'\t' read -r file name; do
      base="${name%%_*}"
      base="${base%.png}"
      if [[ "$base" =~ ^[0-9][0-9]-[a-z-]+$ ]]; then cp "build/attachments/$file" "build/screenshots/$base.png"; fi
    done
for f in build/screenshots/*.png; do
  echo "$f: $(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ { printf "%s ", $2 }')"
done
count=$(ls build/screenshots | wc -l | tr -d ' ')
[ "$count" -eq "$EXPECTED" ] || { echo "::error::$count of $EXPECTED screenshots were taken (see the test log above)"; exit 1; }
