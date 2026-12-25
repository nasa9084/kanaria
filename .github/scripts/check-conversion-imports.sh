#!/bin/bash
# Each conversion engine is used only by its adapter, so that the keyboard works the same with any of them.
# Fails if another file imports an engine, or if the package they share (Packages/Conversion) imports anything but Foundation
set -euo pipefail
cd "$(dirname "$0")/../.."

fail=0
# only <module (regular expression)> <allowed files (regular expression)>
only() {
  local others
  others=$(grep -rlE --include='*.swift' "^ *(@[A-Za-z_]+ +)*import +([a-z]+ +)?$1([ .]|$)" Apps Dev Keyboard Packages Shared Sources Tests | grep -vE "^($2)$" || true)
  if [ -n "$others" ]; then
    echo "::error::$1 をimportしてよいのは $2 だけ: $(echo "$others" | tr '\n' ' ')"
    fail=1
  fi
}
only 'KanaKanjiConverterModule[A-Za-z]*' 'Keyboard/AzooKey[A-Za-z]*\.swift'
only 'KanariaMozc' 'Keyboard/MozcEngine\.swift'
# Also Kanaria Dev's screen for looking up its candidates, and its test
only 'Syrinx' 'Keyboard/Syrinx(Engine|Conversion)\.swift|Dev/App/SyrinxLookup\.swift|Tests/AppUnitTests/SyrinxLookupTests\.swift'

imports=$(grep -rhE '^ *(@[A-Za-z_]+ +)*import ' Packages/Conversion/Sources | grep -vxE 'import Foundation' || true)
if [ -n "$imports" ]; then
  echo "::error::Packages/Conversion がFoundation以外をimportしている: $imports"
  fail=1
fi
exit $fail
