#!/bin/bash
# Download the dictionary of Syrinx (our own conversion engine, only in Kanaria Dev) into Vendor/Syrinx.
# Pinned to a release of https://github.com/nasa9084/syrinx and checked against its SHA-256. The format version in the tag
# must be the one the Syrinx package reads (its revision is in project.yml), so change the two together.
set -euo pipefail

TAG="dictionary-v5-51a65dd-cdca041a"
SHA256="cdca041aa399b3fa72547ce3156de479d9a432402a27bec1edd12d8c39ea3108"

dir="$(cd "$(dirname "$0")/../.." && pwd)/Vendor/Syrinx"
file="$dir/mozc.syrinxdict"
mkdir -p "$dir"
if [ -f "$file" ] && echo "$SHA256  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
  echo "Syrinx dictionary already present"
  exit 0
fi
curl -fsSL --retry 3 -o "$file.download" "https://github.com/nasa9084/syrinx/releases/download/$TAG/mozc.syrinxdict"
echo "$SHA256  $file.download" | shasum -a 256 -c -
mv "$file.download" "$file"
