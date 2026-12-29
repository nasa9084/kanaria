#!/bin/bash
# Download the fonts to choose for the keyboard (Shared/Keyboard/KeyFont.swift) into Vendor/Fonts, each with its license text,
# which the SIL OFL requires to go with the font. LINE Seed JP and Zero Gothic (its page was no longer public) are not here: they are in Resources/Fonts.
# Pinned to a commit of https://github.com/google/fonts and checked against their SHA-256. The files are used unmodified.
set -euo pipefail

COMMIT="d50d12f162efc7bde4ce60f64b03949c56c9f317"

dir="$(cd "$(dirname "$0")/../.." && pwd)/Vendor/Fonts"
mkdir -p "$dir"

fetch() { # path in google/fonts, file name here, SHA-256
  local file="$dir/$2"
  if [ -f "$file" ] && echo "$3  $file" | shasum -a 256 -c - >/dev/null 2>&1; then return; fi
  curl -fsSL --retry 3 -o "$file.download" "https://raw.githubusercontent.com/google/fonts/$COMMIT/ofl/$1"
  echo "$3  $file.download" | shasum -a 256 -c -
  mv "$file.download" "$file"
}

fetch yujiboku/YujiBoku-Regular.ttf YujiBoku-Regular.ttf 94fda16384f3bdac24376a000c57e99abfa314961bd89ef27badfb7410322003
fetch yujiboku/OFL.txt YujiBoku-OFL.txt ef7c85c72ae94381c8bc4832ae4e6fbabdeafa2bb8a31313cd75dce95a690256
fetch dotgothic16/DotGothic16-Regular.ttf DotGothic16-Regular.ttf 3ad9af88726d42b40f7f365f0dcac785af73cf20ea6f1d5b44e57cc21150b8f1
fetch dotgothic16/OFL.txt DotGothic16-OFL.txt b6630c61ea078cacd7fabe37d14ffe557a0b45b06683374a9aa9e24262993e33
fetch delagothicone/DelaGothicOne-Regular.ttf DelaGothicOne-Regular.ttf 4ff87a0965f1b0505e5a2c58424bc6ad3cff27e56a82f21c2fc9d6b0e3857ee2
fetch delagothicone/OFL.txt DelaGothicOne-OFL.txt c0014792d4f4abc0508c295b277f2b17ae44465c8dc88d12af9cea48279b5fda
fetch yuseimagic/YuseiMagic-Regular.ttf YuseiMagic-Regular.ttf 82098615f39ed9da6a8ccc674b9006e49c70dd5b775a7a1697f6bedd22ce25a2
fetch yuseimagic/OFL.txt YuseiMagic-OFL.txt c74e8c47951ddd9c902f07097761cfa0457993e28d8e1e946e273c0250be77c9
fetch hachimarupop/HachiMaruPop-Regular.ttf HachiMaruPop-Regular.ttf 78408910c8f1a2f174a279cbc1484b48b71780039eba3fe1be2bfcc5d4df3f98
fetch hachimarupop/OFL.txt HachiMaruPop-OFL.txt 8d3c434650e84f42ddb33e9b5929089ea51c39b231b798dacb33087d5f05d9f1
fetch reggaeone/ReggaeOne-Regular.ttf ReggaeOne-Regular.ttf aebe62598732d76036f30ec11bb0ec5f68938e373a06d1b4ceb6b9cf1abf3db2
fetch reggaeone/OFL.txt ReggaeOne-OFL.txt 2756c3dcd85ad997b742330f91332fb478afad302708d4149f7bcd4600543ce2
fetch stick/Stick-Regular.ttf Stick-Regular.ttf 0e582d72b5125c7847d1c46b658333194f7a3f70bfa210d2f8cae1a596a17857
fetch stick/OFL.txt Stick-OFL.txt 35187dd015d0c0006d57f99815fb3f81304c4445f04c3fa35bc533a7a4b00676
echo "Fonts for the keyboard: $(ls "$dir"/*.ttf | wc -l | tr -d ' ')"
