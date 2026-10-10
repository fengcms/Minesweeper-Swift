#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
configuration="${1:-release}"
if [[ "$configuration" != "release" && "$configuration" != "debug" ]]; then
  print -u2 'Usage: scripts/build-app.sh [release|debug]'
  exit 2
fi
swift build -c "$configuration" --arch arm64 --product Minesweeper
binary_dir="$(swift build -c "$configuration" --arch arm64 --show-bin-path)"
app_dir="$PWD/build/Minesweeper.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$binary_dir/Minesweeper" "$app_dir/Contents/MacOS/Minesweeper"
cp -R "$binary_dir/Minesweeper_MinesweeperApp.bundle" "$app_dir/Contents/Resources/"
cp App/Info.plist "$app_dir/Contents/Info.plist"
if [[ -f App/Minesweeper.icns ]]; then cp App/Minesweeper.icns "$app_dir/Contents/Resources/Minesweeper.icns"; fi
cp THIRD_PARTY_NOTICES.md "$app_dir/Contents/Resources/THIRD_PARTY_NOTICES.md"
codesign --force --deep --sign - "$app_dir"
print "Built: $app_dir"
