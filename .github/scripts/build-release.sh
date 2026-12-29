#!/bin/bash
# Build Kanaria in Release without signing, and check that the built app contains only the permissions and settings it uses.
# Nothing is published from here (distribution is TestFlight only: testflight.yml).
# Shares build/DerivedData with run-tests.sh, so the packages are fetched once
set -euo pipefail

summary() {
  echo "$1"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >> "$GITHUB_STEP_SUMMARY"; fi
}

# The version comes from project.yml (MARKETING_VERSION), so it is changed in one place
version=$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9.]*\)"\{0,1\} *$/\1/p' project.yml | head -1)
[ -n "$version" ] || { echo "::error::MARKETING_VERSION not found in project.yml"; exit 1; }

# build <scheme> <name for the summary>
build() {
  local start=$SECONDS
  xcodebuild \
    -project Kanaria.xcodeproj \
    -scheme "$1" \
    -configuration Release \
    -sdk iphoneos \
    -destination 'generic/platform=iOS' \
    -derivedDataPath build/DerivedData \
    MARKETING_VERSION="$version" \
    CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build
  summary "- $2 のビルド（Release）: $((SECONDS - start)) 秒"
}

fail=0

# Check that the app and its extension contain only the permissions and settings they use
check_app() {
  P=build/DerivedData/Build/Products/Release-iphoneos
  APP=KeyboardApp.app
  EXT=KeyboardApp.app/PlugIns/KeyboardAppExtension.appex
  get() { /usr/libexec/PlistBuddy -c "Print :$2" "$P/$1/Info.plist" 2>/dev/null; }
  expect() { if [ "$2" != "$3" ]; then echo "::error::$1: 「$3」のはずが「$2」"; fail=1; fi; }
  for target in "$APP" "$EXT"; do
    echo "$target: $(get "$target" CFBundleIdentifier) / $(get "$target" CFBundleDisplayName)"
    [ -f "$P/$target/PrivacyInfo.xcprivacy" ] || { echo "::error::$target に PrivacyInfo.xcprivacy がない"; fail=1; }
    expect "$target CFBundleURLTypes" "$(get "$target" CFBundleURLTypes)" ""
    # iPhone only (UIDeviceFamily = [1]). With iPad, App Store Connect requires all four orientations
    expect "$target UIDeviceFamily:0" "$(get "$target" UIDeviceFamily:0)" 1
    expect "$target UIDeviceFamily:1" "$(get "$target" UIDeviceFamily:1)" ""
  done
  expect "KeyboardApp CFBundleIdentifier" "$(get "$APP" CFBundleIdentifier)" tech.web-apps.kanaria
  expect "KeyboardAppExtension CFBundleIdentifier" "$(get "$EXT" CFBundleIdentifier)" tech.web-apps.kanaria.keyboard
  expect "KeyboardApp ITSAppUsesNonExemptEncryption" "$(get "$APP" ITSAppUsesNonExemptEncryption)" false
  # No location permission and no background modes
  expect "KeyboardApp UIBackgroundModes" "$(get "$APP" UIBackgroundModes)" ""
  expect "KeyboardApp NSLocationWhenInUseUsageDescription" "$(get "$APP" NSLocationWhenInUseUsageDescription)" ""
  expect "KeyboardApp NSLocationAlwaysAndWhenInUseUsageDescription" "$(get "$APP" NSLocationAlwaysAndWhenInUseUsageDescription)" ""
  # Exactly one extension: the keyboard
  expect "KeyboardApp PlugIns" "$(ls "$P/$APP/PlugIns")" KeyboardAppExtension.appex
  expect "KeyboardAppExtension RequestsOpenAccess" \
    "$(get "$EXT" NSExtension:NSExtensionAttributes:RequestsOpenAccess)" true
  # Without it, iOS leaves the keyboard out of URL, email and other ASCII-only fields
  expect "KeyboardAppExtension IsASCIICapable" \
    "$(get "$EXT" NSExtension:NSExtensionAttributes:IsASCIICapable)" true
  # The name is "Kanaria" in every language: no localized name overrides, and the display name is Kanaria
  for target in "$APP" "$EXT"; do
    expect "$target CFBundleDisplayName" "$(get "$target" CFBundleDisplayName)" Kanaria
    if [ -f "$P/$target/ja.lproj/InfoPlist.strings" ]; then echo "::error::$target に日本語の名前の上書きがある"; fail=1; fi
  done
  # The app's font (LINE Seed JP) and Zero Gothic for the keyboard, with their license texts, which the SIL OFL requires to go with the font.
  # Without the font files the app silently falls back to the system font
  for file in LINESeedJP-Regular.ttf LINESeedJP-Bold.ttf LINESeedJP-OFL.txt ZeroGothic.otf ZeroGothic-OFL.txt; do
    [ -f "$P/$APP/$file" ] || { echo "::error::KeyboardApp.app に $file がない"; fail=1; }
  done
  # The fonts to choose for the keyboard, each with its license text (KeyFont). The keyboard falls back to the system font
  for name in YujiBoku-Regular DotGothic16-Regular DelaGothicOne-Regular YuseiMagic-Regular HachiMaruPop-Regular ReggaeOne-Regular Stick-Regular; do
    for file in "$name.ttf" "${name%-*}-OFL.txt"; do
      [ -f "$P/$APP/$file" ] || { echo "::error::KeyboardApp.app に $file がない"; fail=1; }
    done
  done
  # Without them the keyboard falls back to azooKey
  for file in mozc.data mozc.syrinxdict; do
    [ -f "$P/$EXT/$file" ] || { echo "::error::KeyboardAppExtension.appex に $file がない"; fail=1; }
  done
  # Every @rpath framework the app or the keyboard links must be inside the app. An app extension cannot carry
  # frameworks of its own; a missing one makes the keyboard fail to launch (1.0 (105): llama.framework for Zenzai)
  for binary in "$P/$APP/KeyboardApp" "$P/$EXT/KeyboardAppExtension"; do
    for framework in $(otool -L "$binary" | awk '/@rpath\/.*\.framework/ { sub("@rpath/", "", $1); print $1 }'); do
      if [ -f "$P/$APP/Frameworks/$framework" ]; then
        echo "$(basename "$binary") links $framework: in the app"
      else
        echo "::error::$(basename "$binary") links $framework, but it is not in KeyboardApp.app/Frameworks"
        fail=1
      fi
    done
  done
}

# Nothing of Kanaria Dev (Dev/) may be in Kanaria. Swift keeps type names in the binary, so look for its types there
check_nothing_of_dev() {
  P=build/DerivedData/Build/Products/Release-iphoneos/KeyboardApp.app
  for type in $(grep -rhoE '^(final class|class|struct|enum|actor) [A-Za-z]+' Dev | awk '{ print $NF }' | sort -u); do
    for binary in "$P/KeyboardApp" "$P/PlugIns/KeyboardAppExtension.appex/KeyboardAppExtension"; do
      if strings -a "$binary" | grep -w "$type" >/dev/null; then echo "::error::$(basename "$binary") に開発版の $type が入っている"; fail=1; fi
    done
  done
}

check_dev() {
  APP=build/DerivedData/Build/Products/Release-iphoneos/KanariaDev.app
  EXT=$APP/PlugIns/KanariaDevExtension.appex
  expect_in() {
    local actual
    actual=$(/usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist")
    if [ "$actual" != "$3" ]; then echo "::error::$(basename "$1") $2: 「$3」のはずが「$actual」"; fail=1; fi
  }
  expect_in "$APP" CFBundleIdentifier tech.web-apps.kanaria-dev
  expect_in "$EXT" CFBundleIdentifier tech.web-apps.kanaria-dev.keyboard
  expect_in "$APP" CFBundleDisplayName "Kanaria Dev"
  expect_in "$EXT" CFBundleDisplayName "Kanaria Dev"
  # Its own controller, which starts the record of what is typed
  expect_in "$EXT" NSExtension:NSExtensionPrincipalClass KanariaDevExtension.DevKeyboardViewController
  # The keyboard cannot carry the converter's framework itself (see the check of Kanaria above)
  [ -d "$APP/Frameworks/llama.framework" ] || { echo "::error::KanariaDev.app に llama.framework がない"; fail=1; }
  # The check above that Kanaria has none of it works only if such names can be found at all
  strings -a "$APP/KanariaDev" | grep -w DataCopyView >/dev/null || { echo "::error::開発版の型の名前がバイナリに見つからない（Kanariaに入っていないことの確認が効かない）"; fail=1; }
  strings -a "$EXT/KanariaDevExtension" | grep -w InputRecorder >/dev/null || { echo "::error::開発版のキーボードに入力の記録が入っていない"; fail=1; }
}

build Kanaria Kanaria
check_app
check_nothing_of_dev

# Kanaria Dev shares almost everything with Kanaria, and the tests compile what is its own (Dev/), so build the
# app itself only when something of its own, or the way it is put together, changed (HEAD^1: needs fetch-depth 2)
if ! git diff --quiet HEAD^1 HEAD -- Dev Apps/KanariaDev Entitlements project.yml .github/scripts/build-release.sh; then
  build KanariaDev "Kanaria Dev"
  check_dev
fi
exit $fail
