#!/bin/bash
# Build zenz's engine for the keyboard on macOS: KanariaZenz.xcframework (static, iOS device and simulator).
# ZenzInfer is fetched at the commit in ZENZINFER_COMMIT and built with the C interface in zenz/kanaria, for arm64
# twice: with the SDOT instruction and without. Each library is linked into one object that shows only the
# kanaria_zenz_* functions. The same thing is made for this Mac and checked with the real models.
# Output: zenz/out/KanariaZenz.xcframework
# Needs Xcode. Zig is downloaded
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
commit=$(tr -d '[:space:]' < "$here/ZENZINFER_COMMIT")
work="${ZENZ_WORK_DIR:-$here/.work}"
out="$here/out"
ios=17.0
macos=14.0
mac_arch=$(uname -m)

# The version in ZenzInfer's build.zig.zon
zig_version=0.17.1
case "$mac_arch" in
  arm64) zig_name="zig-aarch64-macos-$zig_version" zig_sha256=75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d ;;
  x86_64) zig_name="zig-x86_64-macos-$zig_version" zig_sha256=9af07b20319fbd0c92ee46ad23e81d6a782b1aaea2cfb8dcbff35f1d2c7ddbb7 ;;
  *) echo "no Zig for $mac_arch" >&2; exit 1 ;;
esac
zig="$work/$zig_name/zig"
mkdir -p "$work"
if [ ! -x "$zig" ]; then
  archive="$work/zig.tar.xz"
  curl -fsSL --retry 5 --retry-all-errors -o "$archive" "https://ziglang.org/download/$zig_version/$zig_name.tar.xz"
  echo "$zig_sha256  $archive" | shasum -a 256 -c -
  tar -xJf "$archive" -C "$work"
  rm "$archive"
fi

if [ ! -d "$work/ZenzInfer/.git" ]; then
  rm -rf "$work/ZenzInfer"
  git init -q "$work/ZenzInfer"
  git -C "$work/ZenzInfer" remote add origin https://github.com/nuskey8/ZenzInfer.git
fi
if [ "$(git -C "$work/ZenzInfer" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
  git -C "$work/ZenzInfer" fetch -q --depth 1 origin "$commit"
  git -C "$work/ZenzInfer" checkout -q --force "$commit"
fi

exported=$(printf '%s\n' _kanaria_zenz_create _kanaria_zenz_destroy _kanaria_zenz_scores)
echo "$exported" > "$work/exported-symbols"

# What the library may call, all of it public on iOS. Zig's standard library also knows functions that are not
# (__ulock_wait2, __getdirentries64, close$NOCANCEL), and the App Store rejects an app that calls them.
# Before adding one, make sure that Apple documents it and that the privacy manifest needs no reason for it
cat > "$work/allowed-symbols" <<'SYMBOLS'
___extendhfsf2
___sincosf_stret
___stack_chk_fail
___stack_chk_guard
___truncsfhf2
_bzero
_clock_gettime
_close
_exp
_expf
_fmaf
_free
_log
_logf
_lseek
_malloc
_malloc_size
_memcpy
_memmove
_memset
_memset_pattern16
_mmap
_munmap
_open
_posix_memalign
_pthread_attr_destroy
_pthread_attr_init
_pthread_attr_setguardsize
_pthread_attr_setstacksize
_pthread_cond_broadcast
_pthread_cond_wait
_pthread_create
_pthread_join
_pthread_mutex_lock
_pthread_mutex_unlock
_realloc
_strlen
_sysctlbyname
SYMBOLS

# engine <output> <Zig target> <CPU>
engine() {
  "$zig" build-obj -OReleaseFast -fstrip -fllvm -target "$2" -mcpu="$3" \
    --cache-dir "$work/zig-cache" --global-cache-dir "$work/zig-cache" \
    --dep zenzinfer -Mroot="$here/kanaria/kanaria_zenz.zig" -Mzenzinfer="$work/ZenzInfer/src/root.zig" \
    -femit-bin="$1"
}

# build <name> <SDK> <clang target> <Zig target> [clang options]: makes $work/<name>/libKanariaZenz.a
build() {
  local name="$1" sdk="$2" target="$3" zig_target="$4"
  shift 4
  local dir="$work/$name"
  rm -rf "$dir"
  mkdir -p "$dir"
  xcrun --sdk "$sdk" clang++ -std=c++17 -O2 -Wall -Werror -fno-exceptions -fno-rtti -target "$target" \
    -I "$here/kanaria/headers" "$@" -c "$here/kanaria/kanaria_zenz.cc" -o "$dir/interface.o"
  local objects=("$dir/interface.o" "$dir/baseline.o")
  # Zig's own choice for iOS is the A7. What is added is in every CPU that runs iOS 17 (A12 and later)
  case "$zig_target" in
    aarch64-*)
      engine "$dir/baseline.o" "$zig_target" generic+fullfp16+lse
      engine "$dir/dotprod.o" "$zig_target" generic+fullfp16+lse+dotprod
      objects+=("$dir/dotprod.o")
      # Without the instruction it would work, but three times as slowly. Counted to the end, for pipefail
      if [ "$(xcrun objdump -d "$dir/dotprod.o" | grep -c 'sdot')" -lt 100 ]; then
        echo "$name: the build for SDOT has no SDOT" >&2
        exit 1
      fi
      if xcrun objdump -d "$dir/baseline.o" | grep 'sdot'; then
        echo "$name: the build for the A12 has SDOT" >&2
        exit 1
      fi
      ;;
    *) engine "$dir/baseline.o" "$zig_target" x86_64_v2 ;;
  esac
  xcrun --sdk "$sdk" clang -target "$target" -nostdlib -r -Wl,-exported_symbols_list,"$work/exported-symbols" \
    "${objects[@]}" -o "$dir/KanariaZenz.o"
  xcrun libtool -static -o "$dir/libKanariaZenz.a" "$dir/KanariaZenz.o"

  local shown
  shown=$(xcrun nm -gU "$dir/KanariaZenz.o" | awk 'NF == 3 { print $3 }' | sort)
  if [ "$shown" != "$exported" ]; then
    echo "$name: unexpected symbols are visible:" >&2
    echo "$shown" | head -20 >&2
    exit 1
  fi
  if xcrun nm -u "$dir/KanariaZenz.o" | awk '{ print $NF }' | grep -vxF -f "$work/allowed-symbols"; then
    echo "$name: it calls the functions above, which are not in allowed-symbols of build.sh" >&2
    exit 1
  fi
}

# smoke <name> [clang options]: tries the models with a build for this Mac
smoke() {
  local name="$1"
  build "$@"
  xcrun --sdk macosx clang++ -std=c++17 -target "$3" -I "$here/kanaria/headers" \
    "$here/kanaria/kanaria_zenz_smoke.cc" "$work/$name/libKanariaZenz.a" -o "$work/$name/smoke"
  for model in "$here"/../Resources/Zenzai/*.gguf; do
    echo "== $name: $(basename "$model")"
    "$work/$name/smoke" "$model"
  done
}

"$here/../.github/scripts/fetch-zenzai-model.sh"
mac_target="$mac_arch-apple-macos$macos"
zig_mac_target="${mac_arch/arm64/aarch64}-macos.$macos"
smoke macos macosx "$mac_target" "$zig_mac_target"
# What the A12 runs
smoke macos-baseline macosx "$mac_target" "$zig_mac_target" -DKANARIA_ZENZ_ONLY_BASELINE

build ios iphoneos "arm64-apple-ios$ios" "aarch64-ios.$ios"
build simulator-arm64 iphonesimulator "arm64-apple-ios$ios-simulator" "aarch64-ios.$ios-simulator"
build simulator-x86_64 iphonesimulator "x86_64-apple-ios$ios-simulator" "x86_64-ios.$ios-simulator"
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
