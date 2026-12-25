#!/bin/bash
# Type with the installed input method (install.sh or the installer) and check the text. Screenshots go to Mac/build/screenshots
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screenshots
swift build --product TypingCheck
check="$(swift build --show-bin-path)/TypingCheck"

# A person adds the input method in System Settings. Nobody is there on a runner, so write what that would.
# Not on a Mac someone uses: it replaces the other input methods they added
if [ -n "${CI:-}" ]; then
  id=tech.web-apps.inputmethod.Kanaria
  defaults write com.apple.inputsources AppleEnabledThirdPartyInputSources -array \
    "{\"Bundle ID\" = \"$id\"; InputSourceKind = \"Keyboard Input Method\";}" \
    "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Japanese\"; InputSourceKind = \"Input Mode\";}" \
    "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Roman\"; InputSourceKind = \"Input Mode\";}"
  killall cfprefsd TextInputMenuAgent 2>/dev/null || true
  sleep 3
  "$check" --enable
  sleep 1
fi
"$check" "$PWD/build/screenshots"
