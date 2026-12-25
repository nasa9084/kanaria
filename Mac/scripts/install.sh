#!/bin/bash
# Build the input method and install it for this user only (~/Library/Input Methods)
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-app.sh
installed="$HOME/Library/Input Methods/Kanaria.app"
mkdir -p "$(dirname "$installed")"
rm -rf "$installed"
ditto build/Kanaria.app "$installed"
killall KanariaInputMethod 2>/dev/null || true
"$installed/Contents/MacOS/KanariaInputMethod" --register
echo "Installed. The first time: System Settings → Keyboard → Input Sources → Edit → + → Japanese → Kanaria"
