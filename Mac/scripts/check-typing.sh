#!/bin/bash
# Type with the installed input method (install.sh or the installer) and check the text. Screenshots go to Mac/build/screenshots
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screenshots
swift build --product TypingCheck
check="$(swift build --show-bin-path)/TypingCheck"

id=tech.web-apps.inputmethod.Kanaria
sources=(
  "{\"Bundle ID\" = \"$id\"; InputSourceKind = \"Keyboard Input Method\";}"
  "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Japanese\"; InputSourceKind = \"Input Mode\";}"
  "{\"Bundle ID\" = \"$id\"; \"Input Mode\" = \"$id.Roman\"; InputSourceKind = \"Input Mode\";}"
)
restart() { killall cfprefsd TextInputMenuAgent TextInputSwitcher imklaunchagent 2>/dev/null || true; sleep 3; }

echo "== enable"; "$check" --enable; sleep 2
if ! "$check" --select; then
  echo "== third-party preferences"
  defaults read com.apple.inputsources || true
  defaults write com.apple.inputsources AppleEnabledThirdPartyInputSources -array "${sources[@]}"
  restart; "$check" --enable; sleep 1
  if ! "$check" --select; then
    echo "== HIToolbox preferences"
    defaults write com.apple.HIToolbox AppleEnabledInputSources -array-add "${sources[@]}"
    restart
    if ! "$check" --select; then
      echo "== running already"
      open "/Library/Input Methods/Kanaria.app"; sleep 3
      "$check" --enable; sleep 1; "$check" --select || true
    fi
  fi
fi
defaults read com.apple.inputsources || true
"$check" "$PWD/build/screenshots"
