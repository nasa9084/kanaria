#!/bin/bash
# Every setting is declared with @KeyboardSetting and listed in KeyboardSettings.all, so that the data file, the test host and
# the tests of all settings (KeyboardSettingTests) include it. Fails if one is missing there, or if a file not known to do so stores values on its own
set -euo pipefail
cd "$(dirname "$0")/../.."

fail=0
list=$(sed -n '/static var all: /,/^    }$/p' Shared/Keyboard/KeyboardSettings.swift)
# The property is the first one after the attribute, on its own line
names=$(awk '/^ *@KeyboardSetting\(/ { declared = 1 } declared && match($0, /static var [A-Za-z]+/) { print substr($0, RSTART + 11, RLENGTH - 11); declared = 0 }' \
  $(grep -rl --include='*.swift' '@KeyboardSetting(' Shared | grep -v '/KeyboardSetting\.swift$'))
[ "$(wc -l <<<"$names")" -ge 30 ] || { echo "::error::設定の宣言を読み取れない（check-settings.sh を直す）"; exit 1; }
for name in $names; do
  if ! grep -qE "\\\$$name\b" <<<"$list"; then
    echo "::error::設定 $name が KeyboardSettings.all にない"
    fail=1
  fi
done

# What is not a setting: the user's words and snippets, the log, what the app and the keyboard tell each other, what was
# used last in the keyboard, what was seen or bought, and Kanaria Dev's own tools
allowed='Shared/AppGroup\.swift
Shared/Keyboard/(KeyboardSetting|KeyboardSettings|DefaultEngine|SnippetStore|UserDictionary|EmojiAliases|KeyboardLog|LearningReset|LearningTransfer|PaidFeatures)\.swift
Sources/Capsulets/Keyboard/KeyboardInstallation\.swift
Sources/Capsulets/About/(WhatsNew|WhatsNewView)\.swift
Keyboard/(KeyboardState|EmojiPicker)\.swift
Dev/App/DataCopy\.swift
Dev/Shared/InputRecord\.swift'
others=$(grep -rlE --include='*.swift' 'UserDefaults|AppGroup\.defaults|KanariaStorage|@AppStorage' Apps Dev Keyboard Shared Sources | grep -vxE "$allowed" || true)
if [ -n "$others" ]; then
  echo "::error::設定は @KeyboardSetting で宣言する。設定でない値を保存するなら check-settings.sh の一覧に足す: $(tr '\n' ' ' <<<"$others")"
  fail=1
fi
exit $fail
