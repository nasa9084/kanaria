#!/bin/bash
# Type with the installed input method (install.sh or the installer) and check the text. Screenshots go to Mac/build/screenshots
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screenshots
swift build --product TypingCheck
"$(swift build --show-bin-path)/TypingCheck" "$PWD/build/screenshots" "$@"
