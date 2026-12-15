#!/bin/bash
# Download the Mozc build pinned in mozc/RELEASE (published by .github/workflows/mozc.yml) into Vendor/Mozc:
# KanariaMozc.xcframework (linked into the keyboard) and mozc.data (bundled with it). Checked against the SHA-256 in mozc/RELEASE.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=/dev/null
source "$root/mozc/RELEASE"
dir="$root/Vendor/Mozc"
base="https://github.com/nasa9084/kanaria/releases/download/$tag"
mkdir -p "$dir"

fetch() {
  local name="$1" sha="$2" file="$dir/$1"
  if [ -f "$file" ] && echo "$sha  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
    return 1
  fi
  curl -fsSL --retry 3 -o "$file.download" "$base/$name"
  echo "$sha  $file.download" | shasum -a 256 -c -
  mv "$file.download" "$file"
}

fetch mozc.data "$data_sha256" || true
if fetch KanariaMozc.xcframework.zip "$xcframework_sha256" || [ ! -d "$dir/KanariaMozc.xcframework" ]; then
  rm -rf "$dir/KanariaMozc.xcframework"
  unzip -q "$dir/KanariaMozc.xcframework.zip" -d "$dir"
fi
echo "Mozc ($tag) ready in Vendor/Mozc"
