#!/bin/bash
# Download the Zenzai models (Q5_K_M gguf: zenz-v3.2-small, about 74 MB, and zenz-v3.2-xsmall, about 21 MB) into
# Resources/Zenzai so they are bundled with the keyboard. They are not in git because of their size. Each is pinned to a
# Hugging Face commit and checked against its SHA-256.
# Models: https://huggingface.co/Miwa-Keita (CC BY-SA 4.0, by Keita Miwa)
# Without them the build still works; the Zenzai setting then says the model is not in this build.
set -euo pipefail

dir="$(cd "$(dirname "$0")/../.." && pwd)/Resources/Zenzai"
mkdir -p "$dir"

# fetch <name> <Hugging Face commit> <SHA-256>
fetch() {
  local name="$1" revision="$2" sha256="$3"
  local file="$dir/$name.gguf"
  if [ -f "$file" ] && echo "$sha256  $file" | shasum -a 256 -c - >/dev/null 2>&1; then
    echo "$name already present"
    return
  fi
  curl -fsSL --retry 3 -o "$file.download" \
    "https://huggingface.co/Miwa-Keita/$name-gguf/resolve/$revision/ggml-model-Q5_K_M.gguf"
  echo "$sha256  $file.download" | shasum -a 256 -c -
  mv "$file.download" "$file"
}

# Everything in the folder goes into the keyboard, so take out the models of before
rm -f "$dir/zenz-v3-small.gguf"
fetch zenz-v3.2-small ef3e66e3665fe6a19598e6578e9b88a994b647fd 29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673
fetch zenz-v3.2-xsmall 42cab8392a3727d1cf80932cf2275b7d523fbb9f 00c64b3d318045a708d0cad5434faccab10f5481a49e6362864551fd0995fa58
