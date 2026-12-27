#!/bin/bash
# Build Mozc for the keyboard on macOS: KanariaMozc.xcframework (static, iOS device and simulator) and mozc.data.
# The Mozc source is fetched at the commit in MOZC_COMMIT, and mozc/kanaria (the C interface) is copied into it.
# Output: mozc/out/KanariaMozc.xcframework, mozc/out/mozc.data
# Needs Xcode and bazelisk (Bazel's version is pinned below)
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
commit=$(tr -d '[:space:]' < "$here/MOZC_COMMIT")
work="${MOZC_WORK_DIR:-$here/.work}"
out="$here/out"
export USE_BAZEL_VERSION="${USE_BAZEL_VERSION:-9.0.2}"

if [ ! -d "$work/mozc/.git" ]; then
  rm -rf "$work/mozc"
  git init -q "$work/mozc"
  git -C "$work/mozc" remote add origin https://github.com/google/mozc.git
fi
if [ "$(git -C "$work/mozc" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
  git -C "$work/mozc" fetch -q --depth 1 origin "$commit"
  git -C "$work/mozc" checkout -q --force "$commit"
fi
src="$work/mozc/src"
rm -rf "$src/kanaria"
cp -R "$here/kanaria" "$src/kanaria"

# Patches to the Mozc source (each patch is applied once).
# The open-source tree is not set up for iOS in two places: the version file has no iOS platform, and iOS gets no
# branding macro (MOZC_BUILD)
patch() {
  python3 - "$src/$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1], sys.argv[2].replace("\\n", "\n"), sys.argv[3].replace("\\n", "\n")
text = open(path, encoding="utf-8").read()
if new in text:
    sys.exit(0)
if text.count(old) != 1:
    sys.exit(f"{path}: the text to patch was not found once")
open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
}
patch base/BUILD.bazel \
  '               android = ["--target_platform=Android"],\n' \
  '               android = ["--target_platform=Android"],\n               ios = ["--target_platform=iOS"],\n'
patch BUILD.bazel \
  '        ios = [\n        ],\n        linux = [\n            "GOOGLE_JAPANESE_INPUT_BUILD",' \
  '        ios = [\n            "MOZC_BUILD",\n        ],\n        linux = [\n            "GOOGLE_JAPANESE_INPUT_BUILD",'

# IosEngine::ImportUserDictionary drops the part of speech (every word but 顔文字 becomes 品詞なし), so verbs and adjectives
# would not inflect. Take the names in user_pos.def; an unknown one is still 品詞なし
patch ios/ios_engine.cc \
  '#include "data_manager/data_manager.h"\n' \
  '#include "data_manager/data_manager.h"\n#include "dictionary/user_pos.h"\n'
patch ios/ios_engine.cc \
  '        entry->set_pos(user_dictionary::UserDictionary::NO_POS);\n' \
  '        const auto pos = dictionary::UserPos::ToPosType(fields[2]);\n        entry->set_pos(user_dictionary::UserDictionary::PosType_IsValid(pos)\n                           ? pos\n                           : user_dictionary::UserDictionary::NO_POS);\n'
patch ios/BUILD.bazel \
  '        "//data_manager",\n        "//engine",\n' \
  '        "//data_manager",\n        "//dictionary:user_pos",\n        "//engine",\n'

# IosEngine has no way to save what was learned: a changed config makes Mozc read it again from the files, and what was not
# saved yet would be lost (kanaria_mozc_set_uses_history)
patch ios/ios_engine.h \
  '  bool ClearUserHistory(commands::Command* command);\n' \
  '  bool ClearUserHistory(commands::Command* command);\n\n  // Sends a command that has nothing but its type (SYNC_DATA, RELOAD_AND_WAIT)\n  bool SendInput(commands::Input::CommandType type, commands::Command* command) {\n    command->Clear();\n    command->mutable_input()->set_type(type);\n    return EvalCommandLockGuarded(command);\n  }\n'

# ios_engine is visible only inside Mozc's own package, so visibility is not checked
common=(--noenable_platform_specific_config --config=compiler_gcc_like --config=release_build --nocheck_visibility)
cd "$src"

# The conversion data, and a check of the C interface with it on this Mac
bazelisk build "${common[@]}" --config=macos_env --define TARGET=oss_macos \
  //data_manager/oss:mozc_dataset_for_oss //kanaria:kanaria_mozc_smoke
data="$src/bazel-bin/data_manager/oss/mozc.data"
profile=$(mktemp -d)
"$src/bazel-bin/kanaria/kanaria_mozc_smoke" "$data" "$profile"
rm -rf "$profile"

# The library for the keyboard. TARGET=ios selects Mozc's iOS settings
bazelisk build "${common[@]}" --define TARGET=ios //kanaria:KanariaMozc

rm -rf "$out"
mkdir -p "$out"
cp "$data" "$out/mozc.data"
unzip -q "$src/bazel-bin/kanaria/KanariaMozc.xcframework.zip" -d "$out"
chmod -R u+w "$out"
echo "$commit" > "$out/MOZC_COMMIT"
du -sh "$out"/*
