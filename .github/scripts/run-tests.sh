#!/bin/bash
# Run the tests on an iPhone simulator. Arguments are suite names (one or more):
#   unit        logic tests (KeyboardUnitTests, AppUnitTests)
#   smoke       the few UI tests that run on every PR (KeyboardSmokeUITests, AppSmokeUITests)
#   keyboard-ui all keyboard UI tests
#   app-ui      all UI tests for the app's screens
#   ui          keyboard-ui and app-ui
#   app-launch  launch check of Kanaria itself (KeyboardAppUITests). Built with a separate scheme, KeyboardAppTests
#   extension-e2e-touch / extension-e2e-flick / extension-e2e-dictionary  only the tappable part of extension-e2e / the flick test up to the neighboring key / the user dictionary test
#   extension-e2e-cursor  taps inside the composing text, and the cursor moved by swiping on the space key
#   extension-e2e-code  leaving the fields for one-time codes for the next keyboard (run by hand only)
#   extension-e2e-lexicon  probe: register words in the simulator's user dictionary (and contacts), then log what the keyboard gets
#               from requestSupplementaryLexicon, with Full Access off and on (the lines go to the job summary)
#   extension-e2e uses the real keyboard extension in Kanaria's text field (scheme ExtensionE2E). Enable the keyboard in the simulator settings before running
#   KeyboardUITests/<class>, AppUITests/<class>  one UI test class, to check a fix without the whole suite
#   all         unit, ui, app-launch and extension-e2e
# Build once up front (build-for-testing), then run the chosen suites together with test-without-building
set -euo pipefail

suites=()
for name in "$@"; do
  case "$name" in
    ui) suites+=(keyboard-ui app-ui) ;;
    all) suites+=(unit keyboard-ui app-ui app-launch extension-e2e extension-e2e-switch) ;;
    unit | smoke | keyboard-ui | app-ui | app-launch | extension-e2e | extension-e2e-touch | extension-e2e-flick | extension-e2e-dictionary | extension-e2e-cursor | extension-e2e-commit | extension-e2e-code | extension-e2e-switch | extension-e2e-lexicon) suites+=("$name") ;;
    KeyboardUITests/* | AppUITests/*)
      [[ "$name" =~ ^[A-Za-z]+/[A-Za-z]+$ ]] || { echo "クラスの名前が正しくない: $name" >&2; exit 2; }
      suites+=("$name") ;;
    *) echo "知らないスイート: $name" >&2; exit 2 ;;
  esac
done
[ ${#suites[@]} -gt 0 ] || { echo "スイートを指定してください" >&2; exit 2; }

only_testing() {
  case "$1" in
    unit) echo "-only-testing:KeyboardUnitTests -only-testing:AppUnitTests" ;;
    smoke) echo "-only-testing:KeyboardUITests/KeyboardSmokeUITests -only-testing:KeyboardUITests/CandidateHitAreaSmokeUITests -only-testing:AppUITests/AppSmokeUITests" ;;
    smoke-keyboard) echo "-only-testing:KeyboardUITests/KeyboardSmokeUITests -only-testing:KeyboardUITests/CandidateHitAreaSmokeUITests" ;;
    smoke-app) echo "-only-testing:AppUITests/AppSmokeUITests" ;;
    keyboard-ui) echo "-only-testing:KeyboardUITests" ;;
    app-ui) echo "-only-testing:AppUITests" ;;
    app-launch) echo "-only-testing:KeyboardAppUITests" ;;
    # The lexicon probe changes the simulator (user dictionary, Full Access), so only extension-e2e-lexicon runs it.
    # The switching tests need Full Access on, so they are a suite of their own (extension-e2e-switch)
    extension-e2e) echo "-only-testing:KeyboardExtensionE2ETests -skip-testing:KeyboardExtensionE2ETests/LexiconSeedE2ETests -skip-testing:KeyboardExtensionE2ETests/FullAccessE2ETests -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionLexiconE2ETests -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionCodeFieldE2ETests -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionSwitchE2ETests" ;;
    extension-e2e-touch) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionE2ETests" ;;
    extension-e2e-flick) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionFlickE2ETests" ;;
    extension-e2e-dictionary) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionUserDictionaryE2ETests" ;;
    extension-e2e-cursor) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionCursorE2ETests" ;;
    extension-e2e-commit) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionCommitE2ETests -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionCommitE2ETests/testWebWritten -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionCommitE2ETests/testWebEditable -skip-testing:KeyboardExtensionE2ETests/KeyboardExtensionCommitE2ETests/testWebPlain" ;;
    extension-e2e-code) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionCodeFieldE2ETests" ;;
    extension-e2e-switch) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionSwitchE2ETests" ;;
    extension-e2e-lexicon-seed) echo "-only-testing:KeyboardExtensionE2ETests/LexiconSeedE2ETests" ;;
    extension-e2e-lexicon) echo "-only-testing:KeyboardExtensionE2ETests/KeyboardExtensionLexiconE2ETests" ;;
    extension-e2e-full-access) echo "-only-testing:KeyboardExtensionE2ETests/FullAccessE2ETests" ;;
    class:*) echo "-only-testing:${1#class:}" ;;
  esac
}

summary() {
  echo "$1"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >> "$GITHUB_STEP_SUMMARY"; fi
}

# Use the first iPhone of the newest installed iOS
UDID=$(xcrun simctl list devices available -j | jq -r '
  [.devices | to_entries[] | select(.key | contains("iOS")) ]
  | sort_by(.key | capture("iOS-(?<a>[0-9]+)-(?<b>[0-9]+)") | [(.a | tonumber), (.b | tonumber)])
  | last | .value | map(select(.name | startswith("iPhone"))) | first | .udid')
xcrun simctl list devices available | grep "$UDID"
xcrun simctl list runtimes

# Omit xcodebuild's verbose output (compile commands and so on)
quiet() {
  grep --line-buffered -vE "^\s*(Compile|SwiftCompile|SwiftDriver|Ld |CodeSign|ProcessInfoPlist|Copy|CpResource|builtin-|cd |export |/Applications/Xcode|SwiftEmitModule|SwiftMergeGeneratedHeaders|ExtractAppIntentsMetadata|write-file|mkdir|Touch|RegisterExecutionPolicyException|Validate|GenerateAssetSymbols|ScanDependencies|ClangStatCache|SwiftExplicitDependency|ProcessProductPackaging|EmitSwiftModule|CreateBuildDirectory|GenerateDSYMFile|Linking|Signing)" || true
}

destination=(-project Kanaria.xcodeproj -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build/DerivedData)
common=(-scheme Tests "${destination[@]}")
keyboard_app=(-scheme KeyboardAppTests "${destination[@]}")
extension_e2e=(-scheme ExtensionE2E "${destination[@]}")
wants_app_launch=false
wants_e2e=false
for suite in "${suites[@]}"; do
  if [ "$suite" = app-launch ]; then wants_app_launch=true; fi
  case "$suite" in extension-e2e*) wants_e2e=true ;; esac
done

mkdir -p build
summary "### 所要時間（スイート: ${suites[*]}）"
t=$SECONDS
xcodebuild build-for-testing "${common[@]}" -resultBundlePath build/build.xcresult 2>&1 | quiet
summary "- ビルド: $((SECONDS - t)) 秒"
if [ "$wants_app_launch" = true ]; then
  # Same derivedDataPath, so the conversion engine and the rest are reused from the build above
  t=$SECONDS
  xcodebuild build-for-testing "${keyboard_app[@]}" -resultBundlePath build/build-keyboard-app.xcresult 2>&1 | quiet
  summary "- キーボードのアプリのビルド: $((SECONDS - t)) 秒"
fi

if [ "$wants_e2e" = true ]; then
  t=$SECONDS
  xcodebuild build-for-testing "${extension_e2e[@]}" -resultBundlePath build/build-e2e.xcresult 2>&1 | quiet
  summary "- Kanaria（キーボード拡張機能入り）のビルド: $((SECONDS - t)) 秒"
fi

.github/scripts/turn-off-simulator-services.sh "$UDID"

# Boot the simulator after the build finishes. The first boot uses up the machine for a few minutes,
# and booting during the build stretched it from 2 to 18 minutes (the total wait is the same either way)
t=$SECONDS
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null
summary "- シミュレータの起動: $((SECONDS - t)) 秒"
# Only slower if this stops working in another iOS, so say it in the summary instead of failing
summary "- 止めたiOSのサービス: $(xcrun simctl spawn "$UDID" launchctl print-disabled system 2>/dev/null | grep -cE '=> (disabled|true)' || true) 個"
# Run unit tests and UI tests in separate xcodebuild invocations. Running them back to back in one go sometimes failed the first launch:
# the UI test tried to launch the same app while the test app that hosted the unit tests had not fully exited yet
run_group() {
  local name="$1"
  shift
  local only=()
  for suite in "$@"; do
    # shellcheck disable=SC2207
    only+=($(only_testing "$suite"))
  done
  local t=$SECONDS
  local result=0
  local retry=()
  # The simulator occasionally fails to launch the app in UI tests (does not have a process ID),
  # so rerun only the failed tests once. A real failure fails both times, so it is not missed
  # Time allowance per test. On a busy runner the simulator sometimes stalls for 2 to 3 minutes inside XCTest's own steps
  # (waiting for the app to idle, synthesizing a touch, terminating the app) while the test itself is fine.
  # At 3 minutes such a test was killed, and the rerun inside the same xcodebuild never runs after a timeout,
  # so UI tests get 6 minutes. A real hang is still cut off
  local allowance=180
  if [ "${name#ui-}" != "$name" ]; then
    retry=(-retry-tests-on-failure -test-iterations 2)
    allowance=360
  fi
  local scheme=("${common[@]}")
  case "$name" in ui-app-launch*) scheme=("${keyboard_app[@]}") ;; esac
  case "$name" in ui-extension-e2e*) scheme=("${extension_e2e[@]}") ;; esac
  xcodebuild test-without-building "${scheme[@]}" "${only[@]}" ${retry[@]+"${retry[@]}"} \
    -parallel-testing-enabled NO \
    -collect-test-diagnostics never \
    -test-timeouts-enabled YES -default-test-execution-time-allowance "$allowance" \
    -resultBundlePath "build/$name.xcresult" 2>&1 | quiet | tee "build/$name.log" || result=$?
  if [ "$result" -eq 0 ]; then
    summary "- ${name}（$*）: 成功、$((SECONDS - t)) 秒 （アプリの準備を含む）"
  else
    summary "- ${name}（$*）: **失敗**、$((SECONDS - t)) 秒 （アプリの準備を含む）"
  fi
  # Per-bundle test counts and times (the time the tests themselves took).
  # They can be mixed into the same line as app logs, so also search from the middle of a line
  grep -oE "Test Suite '[A-Za-z]+\.xctest' (passed|failed)|Executed [0-9]+ tests?, with [^)]*\) in [0-9.]+ \([0-9.]+\) seconds" \
    "build/$name.log" \
    | awk -F"'" '/^Test Suite/ { bundle = $2; next } bundle != "" { print "  - " bundle ": " $0; bundle = "" }' \
    | while read -r line; do summary "  $line"; done
  return "$result"
}

# Install Kanaria and enable its keyboard extension in the simulator settings (without driving the Settings app).
# Read the extension ID from the built product (no need to fix it when project.yml changes)
enable_extension_keyboard() {
  local app_path
  app_path=$(ls -d build/DerivedData/Build/Products/Debug-iphonesimulator/KeyboardApp.app)
  local appex
  appex=$(ls -d "$app_path"/PlugIns/KeyboardAppExtension.appex)
  local extension_id
  extension_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$appex/Info.plist")
  summary "- キーボード拡張機能: $extension_id"
  # The keyboards to have, in order (arguments; "kanaria" stands for this extension). By default Kanaria and emoji
  local keyboards=() other="emoji@sw=Emoji" name
  for name in "${@:-kanaria}"; do
    if [ "$name" = kanaria ]; then keyboards+=("$extension_id"); else keyboards+=("$name"); fi
  done
  if [ $# -eq 0 ]; then keyboards+=("$other"); fi
  for name in "$@"; do
    if [ "$name" != kanaria ]; then other="$name"; break; fi
  done
  xcrun simctl install "$UDID" "$app_path"
  # The keyboard settings in the global domain from before writing (to check under which names they are installed)
  xcrun simctl spawn "$UDID" defaults read -g 2>/dev/null | grep -iE "keyboard|AppleLanguages|AppleLocale" | head -20 || true
  # Limit the available keyboards to the Kanaria keyboard (and emoji) so it always appears when a field is selected.
  # Where a write takes effect differs by iOS version, so write to both the Settings app's domain and the global domain (-g)
  for domain in com.apple.Preferences -g; do
    xcrun simctl spawn "$UDID" defaults write $domain AppleKeyboards -array "${keyboards[@]}"
    xcrun simctl spawn "$UDID" defaults write $domain AppleKeyboardsExpanded -bool YES
    xcrun simctl spawn "$UDID" defaults write $domain KeyboardsCurrentAndNext -array "$extension_id" "$other"
    xcrun simctl spawn "$UDID" defaults write $domain KeyboardLastUsed -string "$extension_id"
  done
  xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool YES
  xcrun simctl spawn "$UDID" defaults read com.apple.Preferences AppleKeyboards || true
  xcrun simctl spawn "$UDID" defaults read com.apple.Preferences 2>/dev/null | grep -iE "keyboard" | head -20 || true
  # Restart the simulator to make it reload the settings
  xcrun simctl shutdown "$UDID"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b >/dev/null
}

# After an extension E2E suite: what the keyboard extension logged and how its processes ended
# (XCTest reports any end of the extension, including exit(0), as "Critical process ... crashed")
dump_extension_diagnostics() {
  local since="${E2E_LOG_SINCE:-2h}"
  echo "::group::キーボード拡張機能のログ（$1）"
  xcrun simctl spawn "$UDID" log show --last "$since" --style compact \
    --predicate 'eventMessage CONTAINS "KeyboardLog " OR (eventMessage CONTAINS[c] "KeyboardAppExtension" AND (eventMessage CONTAINS[c] "exit" OR eventMessage CONTAINS[c] "terminat" OR eventMessage CONTAINS[c] "crash" OR eventMessage CONTAINS[c] "jetsam" OR eventMessage CONTAINS[c] "kill"))' \
    2>/dev/null | grep -E "KeyboardLog |KeyboardAppExtension" | tail -1500 || true
  echo "::endgroup::"
  echo "::group::キーボード拡張機能のクラッシュレポート（$1）"
  local report
  for report in $(ls -t ~/Library/Logs/DiagnosticReports/KeyboardAppExtension* 2>/dev/null | head -5); do
    echo "== $report"
    head -c 20000 "$report"
    echo
  done
  echo "::endgroup::"
}

# hasFullAccess is read when the extension starts, so end its process (and the app) before showing it again
restart_extension() {
  xcrun simctl terminate "$UDID" "$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" build/DerivedData/Build/Products/Debug-iphonesimulator/KeyboardApp.app/Info.plist)" >/dev/null 2>&1 || true
  pkill -f KeyboardAppExtension.appex || true
  sleep 3
}

# Going back and forth between fields, a sheet and apps, with Full Access on. If it fails, once more from the start
run_switching() {
  local try
  for try in "" -again; do
    if enable_extension_keyboard && run_group "ui-extension-e2e-full-access$try" extension-e2e-full-access; then
      restart_extension
      if run_group "ui-extension-e2e-switch$try" extension-e2e-switch; then
        dump_extension_diagnostics extension-e2e-switch
        return 0
      fi
    fi
    terminate_test_apps
  done
  dump_extension_diagnostics extension-e2e-switch
  return 1
}

# The probe of the supplementary lexicon (suite extension-e2e-lexicon).
# Words go into the user dictionary through the Settings app before the Kanaria keyboard is enabled (typed with the standard keyboard),
# and contacts (one with a Japanese name and phonetic reading, one in English) through simctl addmedia
run_lexicon_probe() {
  local status=0
  local vcf
  vcf=$(mktemp -d)/contacts.vcf
  cat > "$vcf" <<'VCF'
BEGIN:VCARD
VERSION:3.0
N:山田;花子;;;
FN:山田 花子
X-PHONETIC-LAST-NAME:やまだ
X-PHONETIC-FIRST-NAME:はなこ
END:VCARD
BEGIN:VCARD
VERSION:3.0
N:Lexiconprobe;Zelda;;;
FN:Zelda Lexiconprobe
END:VCARD
VCF
  xcrun simctl addmedia "$UDID" "$vcf" || summary "- 連絡先を足せなかった"
  run_group ui-extension-e2e-lexicon-seed extension-e2e-lexicon-seed || status=1
  enable_extension_keyboard || status=1
  E2E_LOG_SINCE=1h
  run_group ui-extension-e2e-lexicon-off extension-e2e-lexicon || status=1
  run_group ui-extension-e2e-full-access extension-e2e-full-access || status=1
  restart_extension
  run_group ui-extension-e2e-lexicon-on extension-e2e-lexicon || status=1
  summary "### 補助レキシコン（キーボードのログから）"
  summary '```'
  xcrun simctl spawn "$UDID" log show --last 1h --style compact --predicate 'eventMessage CONTAINS "KeyboardLog "' 2>/dev/null \
    | grep -E "レキシコン|読み込み（フルアクセス" | sed -E 's/.*KeyboardLog //' | tail -300 \
    | while IFS= read -r line; do summary "$line"; done
  summary '```'
  dump_extension_diagnostics extension-e2e-lexicon
  return $status
}

# Leaving the fields for one-time codes. iOS picks the keyboard to move to, so put which one it was in the summary
run_code_fields() {
  local status=0
  local kana="ja_JP-Kana@sw=Kana;hw=Automatic" emoji="emoji@sw=Emoji"
  enable_extension_keyboard kanaria "$kana" "$emoji" || status=1
  run_group ui-extension-e2e-code extension-e2e-code || status=1
  summary "### 認証コードの欄で切り替わった先"
  grep -hoE "E2E-CODE .*" build/ui-extension-e2e-code.log | while IFS= read -r line; do summary "- ${line#E2E-CODE }"; done
  dump_extension_diagnostics extension-e2e-code
  return $status
}

unit=()
ui=()
for suite in "${suites[@]}"; do
  if [ "$suite" = unit ]; then unit+=("$suite"); else ui+=("$suite"); fi
done
terminate_test_apps() {
  xcrun simctl terminate "$UDID" tech.web-apps.kanaria.tests.KeyboardTestHost >/dev/null 2>&1 || true
  xcrun simctl terminate "$UDID" tech.web-apps.kanaria.tests.AppTestHost >/dev/null 2>&1 || true
}

# Run one UI test class (or a few, or a suite with the real app) in its own xcodebuild, and if it fails, once more.
# -retry-tests-on-failure does not help when a test hangs: after the time allowance xcodebuild restarts the runner
# and goes on with the next test, and the retry of the hung test is never run ("Executed 0 tests"). A real failure fails both times
run_ui_group() {
  local name="$1"
  shift
  if run_group "ui-$name" "$@"; then return 0; fi
  summary "  - $name をもう 1 回動かす"
  terminate_test_apps
  # Also restarts the simulator, which may be why it stalled
  case "$name" in extension-e2e*) enable_extension_keyboard || return 1 ;; esac
  run_group "ui-$name-again" "$@"
}

status=0
if [ ${#unit[@]} -gt 0 ]; then
  run_group unit-tests "${unit[@]}" || status=1
  # How many of the example sentences each engine gets right (ConversionExampleTests). The misses are in the log
  { grep -ohE "CONVERSION-EXAMPLES .*" build/unit-tests.log || true; } | while IFS= read -r line; do
    summary "- 変換の例文、${line#CONVERSION-EXAMPLES }"
  done
fi
# Run each UI test suite in its own xcodebuild (so a simulator problem in one suite does not carry over to the next)
for suite in ${ui[@]+"${ui[@]}"}; do
  # Terminate the app from the previous suite
  terminate_test_apps
  if [ "$suite" = extension-e2e-lexicon ]; then
    run_lexicon_probe || status=1
    continue
  fi
  if [ "$suite" = extension-e2e-switch ]; then
    run_switching || status=1
    continue
  fi
  if [ "$suite" = extension-e2e-code ]; then
    run_code_fields || status=1
    continue
  fi
  case "$suite" in extension-e2e*) enable_extension_keyboard || status=1 ;; esac
  case "$suite" in
    keyboard-ui | app-ui)
      # Run each test class in its own xcodebuild. If the simulator hangs and a test times out,
      # xcodebuild ends without running the rest of that run (and does not retry), so keep the scope small.
      # Rerun only the failed classes once. A real failure fails both times
      target=$([ "$suite" = keyboard-ui ] && echo KeyboardUITests || echo AppUITests)
      for class in $(grep -hoE "^final class [A-Za-z]+UITests" "Tests/$target"/*.swift | awk '{print $3}' | sort); do
        run_ui_group "$class" "class:$target/$class" || status=1
        terminate_test_apps
      done
      ;;
    smoke)
      # Keyboard and app smoke tests in separate xcodebuild runs, with the test apps terminated in between.
      # In one run, the app UI tests started while the keyboard test app was still running or exiting,
      # and the launch of the app test host (or the runner itself) sometimes hung
      run_ui_group smoke-keyboard smoke-keyboard || status=1
      terminate_test_apps
      run_ui_group smoke-app smoke-app || status=1
      ;;
    KeyboardUITests/* | AppUITests/*) run_ui_group "${suite#*/}" "class:$suite" || status=1 ;;
    *) run_ui_group "$suite" "$suite" || status=1 ;;
  esac
  case "$suite" in extension-e2e*) dump_extension_diagnostics "$suite" ;; esac
done
exit $status
