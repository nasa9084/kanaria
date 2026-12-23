#!/bin/bash
# Download the dictionary of Syrinx (our own conversion engine, only in Kanaria Dev) into Vendor/Syrinx.
# Pinned to a release of https://github.com/nasa9084/syrinx and checked against its SHA-256. The format version in the tag
# must be the one the Syrinx package reads (its revision is in project.yml), so change the two together.
set -euo pipefail

TAG="dictionary-v4-51a65dd-e6141ce5"
SHA256="e6141ce5b9c93ed82bc46cee831a9ef5ff37b21de4a60619561acde17b738fb3"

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
