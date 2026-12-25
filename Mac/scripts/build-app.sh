#!/bin/bash
# Build Kanaria.app (the input method) into Mac/build. With --pkg, also the installer.
#   BUILD_NUMBER         CFBundleVersion (1 without it)
#   SIGN_IDENTITY        "Developer ID Application: ..." for the application. Without it, signed only for this Mac (ad hoc)
#   INSTALLER_IDENTITY   "Developer ID Installer: ..." for the installer. Without it, not signed
set -euo pipefail
cd "$(dirname "$0")/.."

repo="$(cd .. && pwd)"
"$repo/.github/scripts/fetch-syrinx-dictionary.sh"
# The licenses that must go with the dictionary come from the same release
tag=$(sed -n 's/^TAG="\(.*\)"$/\1/p' "$repo/.github/scripts/fetch-syrinx-dictionary.sh")
license="$repo/Vendor/Syrinx/LICENSE-dictionary-$tag.txt"
if [ ! -s "$license" ]; then
  curl -fsSL --retry 3 -o "$license.download" "https://github.com/nasa9084/syrinx/releases/download/$tag/LICENSE-dictionary.txt"
  mv "$license.download" "$license"
fi

arguments=(-c release --product KanariaInputMethod --arch arm64 --arch x86_64)
swift build "${arguments[@]}"
binary="$(swift build "${arguments[@]}" --show-bin-path)/KanariaInputMethod"

app=build/Kanaria.app
rm -rf build
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-1}" "$app/Contents/Info.plist"
cp -R Resources/*.lproj Resources/*.pdf "$app/Contents/Resources/"
cp "$repo/Vendor/Syrinx/mozc.syrinxdict" "$app/Contents/Resources/"
cp "$license" "$app/Contents/Resources/LICENSE-dictionary.txt"

iconset=build/Kanaria.iconset
mkdir "$iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size "$repo/Sources/Assets.xcassets/AppIcon.appiconset/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$repo/Sources/Assets.xcassets/AppIcon.appiconset/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/Kanaria.icns"
rm -r "$iconset"

sign=(--force --options runtime --entitlements Resources/Kanaria.entitlements)
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign "${sign[@]}" --timestamp --sign "$SIGN_IDENTITY" "$app"
else
  codesign "${sign[@]}" --sign - "$app"
fi
codesign --verify --strict --verbose=2 "$app"
echo "Built $app"

[ "${1:-}" = --pkg ] || exit 0
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
mkdir build/root
ditto "$app" build/root/Kanaria.app
pkgbuild --analyze --root build/root build/components.plist >/dev/null
# Always into Input Methods, not to where another copy of the application happens to be
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" build/components.plist
pkgbuild --root build/root --component-plist build/components.plist --scripts scripts/installer \
  --identifier tech.web-apps.inputmethod.Kanaria.pkg --version "$version" \
  --install-location "/Library/Input Methods" build/component.pkg
if [ -n "${INSTALLER_IDENTITY:-}" ]; then
  productbuild --package build/component.pkg --timestamp --sign "$INSTALLER_IDENTITY" "build/Kanaria-$version.pkg"
else
  productbuild --package build/component.pkg "build/Kanaria-$version.pkg"
fi
rm -r build/root build/component.pkg build/components.plist
echo "Built build/Kanaria-$version.pkg"
