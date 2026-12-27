#!/bin/bash
# Build zenz's engine for the keyboard on macOS: KanariaZenz.xcframework (static, iOS device and simulator).
# llama.cpp is fetched at the commit in LLAMA_COMMIT and built with the C interface in zenz/kanaria.
# Each library is linked into one object that shows only the kanaria_zenz_* functions, so that it can be in the same
# binary as azooKey's llama.cpp. The same thing is made for this Mac and checked with the real model.
# Output: zenz/out/KanariaZenz.xcframework
# Needs Xcode and CMake
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
commit=$(tr -d '[:space:]' < "$here/LLAMA_COMMIT")
work="${ZENZ_WORK_DIR:-$here/.work}"
out="$here/out"
ios=17.0

# azooKey's llama.cpp: ggml-org's with zenz's tokenizer added
if [ ! -d "$work/llama.cpp/.git" ]; then
  rm -rf "$work/llama.cpp"
  git init -q "$work/llama.cpp"
  git -C "$work/llama.cpp" remote add origin https://github.com/azooKey/llama.cpp.git
fi
if [ "$(git -C "$work/llama.cpp" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
  git -C "$work/llama.cpp" fetch -q --depth 1 origin "$commit"
  git -C "$work/llama.cpp" checkout -q --force "$commit"
fi

echo '_kanaria_zenz_*' > "$work/exported-symbols"

# build <name> <SDK> <architecture> <target triple> [CMake options]: makes $work/<name>/libKanariaZenz.a
build() {
  local name="$1" sdk="$2" arch="$3" target="$4"
  shift 4
  local dir="$work/$name"
  rm -rf "$dir"
  cmake -S "$here/kanaria" -B "$dir" -DCMAKE_BUILD_TYPE=Release -DLLAMA_DIR="$work/llama.cpp" \
    -DCMAKE_OSX_SYSROOT="$sdk" -DCMAKE_OSX_ARCHITECTURES="$arch" -DGGML_CCACHE=OFF "$@"
  cmake --build "$dir" --target kanaria_zenz --parallel
  local libraries=()
  while IFS= read -r library; do libraries+=("$library"); done < <(find "$dir/llama" -name '*.a')
  xcrun --sdk "$sdk" clang -target "$target" -nostdlib -r -Wl,-exported_symbols_list,"$work/exported-symbols" \
    -Wl,-force_load,"$dir/libkanaria_zenz.a" "${libraries[@]}" -o "$dir/KanariaZenz.o"
  xcrun libtool -static -o "$dir/libKanariaZenz.a" "$dir/KanariaZenz.o"

  # Nothing of llama.cpp may show, or it would meet azooKey's copy
  local shown
  shown=$(xcrun nm -gU "$dir/KanariaZenz.o" | awk 'NF == 3 { print $3 }' | sort)
  if [ "$shown" != "$(printf '%s\n' _kanaria_zenz_create _kanaria_zenz_destroy _kanaria_zenz_scores)" ]; then
    echo "$name: unexpected symbols are visible:" >&2
    echo "$shown" | head -20 >&2
    exit 1
  fi
  if xcrun nm -U "$dir/KanariaZenz.o" | grep '_OBJC_CLASS_\$_'; then
    echo "$name: it defines Objective-C classes, whose names cannot be hidden" >&2
    exit 1
  fi
}

mac_arch=$(uname -m)
build macos macosx "$mac_arch" "$mac_arch-apple-macos14.0" -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
xcrun --sdk macosx clang++ -std=c++17 -target "$mac_arch-apple-macos14.0" -I "$here/kanaria/headers" \
  "$here/kanaria/kanaria_zenz_smoke.cc" "$work/macos/libKanariaZenz.a" -framework Accelerate -o "$work/smoke"
"$here/../.github/scripts/fetch-zenzai-model.sh"
for model in "$here"/../Resources/Zenzai/*.gguf; do "$work/smoke" "$model"; done

ios_options=(-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_DEPLOYMENT_TARGET="$ios")
build ios iphoneos arm64 "arm64-apple-ios$ios" "${ios_options[@]}"
build simulator-arm64 iphonesimulator arm64 "arm64-apple-ios$ios-simulator" "${ios_options[@]}"
build simulator-x86_64 iphonesimulator x86_64 "x86_64-apple-ios$ios-simulator" "${ios_options[@]}"
mkdir -p "$work/simulator"
xcrun lipo -create "$work/simulator-arm64/libKanariaZenz.a" "$work/simulator-x86_64/libKanariaZenz.a" \
  -output "$work/simulator/libKanariaZenz.a"

# The headers go in a folder named after the module: Xcode copies every library's headers into one folder,
# where two module.modulemap files would clash
rm -rf "$out" "$work/headers"
mkdir -p "$out" "$work/headers"
cp -R "$here/kanaria/headers" "$work/headers/KanariaZenz"
xcodebuild -create-xcframework \
  -library "$work/ios/libKanariaZenz.a" -headers "$work/headers" \
  -library "$work/simulator/libKanariaZenz.a" -headers "$work/headers" \
  -output "$out/KanariaZenz.xcframework"
ls -l "$work"/ios/libKanariaZenz.a
