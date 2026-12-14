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

# Mozc's version file has no iOS entry in the open-source tree, so add one (the build stops without a platform)
python3 - "$src/base/BUILD.bazel" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
old = '               android = ["--target_platform=Android"],\n'
new = old + '               ios = ["--target_platform=iOS"],\n'
if new not in text:
    if text.count(old) != 1:
        sys.exit("base/BUILD.bazel: the version file's platform list was not found")
    text = text.replace(old, new)
    open(path, "w").write(text)
PY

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
