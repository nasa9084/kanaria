#!/bin/bash
# Type with the installed input method (install.sh or the installer) and check the text. Screenshots go to Mac/build/screenshots
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screenshots
swift build --product TypingCheck
check="$(swift build --show-bin-path)/TypingCheck"

"$check" --enable
sleep 2
if ! "$check" --is-enabled; then
  # On GitHub's runners nobody is there to add it in System Settings, so write what that would
  echo "Adding the input sources to the preferences"
  id=tech.web-apps.inputmethod.Kanaria
  defaults write com.apple.HIToolbox AppleEnabledInputSources -array-add \
    "{\"Bundle ID\" = \"$id\"; InputSourceKind = \"Keyboard Input Method\";}" \
    "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Japanese\"; InputSourceKind = \"Input Mode\";}" \
    "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Roman\"; InputSourceKind = \"Input Mode\";}"
  killall cfprefsd TextInputMenuAgent TextInputSwitcher 2>/dev/null || true
  sleep 3
fi
"$check" "$PWD/build/screenshots"
