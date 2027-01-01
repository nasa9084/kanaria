#!/bin/bash
# Prepare a test job: select the newest Xcode, install XcodeGen, and generate the project.
# Download a pinned XcodeGen version and verify its contents against the expected hash before using it (same version as testflight.yml)
set -euo pipefail

XCODEGEN_VERSION="2.48.0"
XCODEGEN_SHA256="620c9f0dc10849f94728ab5df52d225ebab8187439dd6fee1925e59e80dff892"

newest=$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)
sudo xcode-select -s "$newest/Contents/Developer"
xcodebuild -version

tmp="${RUNNER_TEMP:-/tmp}"
curl -fsSL -o "$tmp/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
echo "$XCODEGEN_SHA256  $tmp/xcodegen.zip" | shasum -a 256 -c -
rm -rf "$tmp/xcodegen"
unzip -q "$tmp/xcodegen.zip" -d "$tmp"
# The Zenzai model is bundled as a resource, so fetch it before generating the project
"$(dirname "$0")/fetch-zenzai-model.sh"
# Mozc (a conversion engine to choose instead of azooKey) is linked into the keyboard, so fetch it too
"$(dirname "$0")/fetch-mozc.sh"
# Syrinx's dictionary
"$(dirname "$0")/fetch-syrinx-dictionary.sh"
# The fonts to choose for the keyboard
"$(dirname "$0")/fetch-fonts.sh"
"$tmp/xcodegen/bin/xcodegen" generate
