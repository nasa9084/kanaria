#!/bin/bash
# Download the Zenzai model (zenz-v3-small, Q5_K_M gguf, about 70 MB) into Resources/Zenzai so it is bundled with the
# keyboard. It is not in git because of its size. Pinned to a Hugging Face commit and checked against its SHA-256.
# Model: https://huggingface.co/Miwa-Keita/zenz-v3-small-gguf (CC BY-SA 4.0, by Keita Miwa)
# Without it the build still works; the Zenzai setting then says the model is not in this build.
set -euo pipefail

REVISION="d48369e21adb9f49903eb7c54be1a1d9723eb805"
SHA256="501f605d088f5b988791a00ae19ed46985ed7c48144f364b2f3f1f951c9b2083"
URL="https://huggingface.co/Miwa-Keita/zenz-v3-small-gguf/resolve/$REVISION/ggml-model-Q5_K_M.gguf"

dir="$(cd "$(dirname "$0")/../.." && pwd)/Resources/Zenzai"
file="$dir/zenz-v3-small.gguf"
mkdir -p "$dir"
if [ -f "$file" ] && echo "$SHA256  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
  echo "Zenzai model already present"
  exit 0
fi
curl -fsSL --retry 3 -o "$file.download" "$URL"
echo "$SHA256  $file.download" | shasum -a 256 -c -
mv "$file.download" "$file"
