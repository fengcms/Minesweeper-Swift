#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
./scripts/build-app.sh
app_dir="$PWD/build/Minesweeper.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_dir/Contents/Info.plist")"
staging_dir="$(mktemp -d /tmp/minesweeper-dmg.XXXXXX)"
trap 'rm -rf "$staging_dir"' EXIT
ditto "$app_dir" "$staging_dir/Minesweeper.app"
ln -s /Applications "$staging_dir/Applications"
cat > "$staging_dir/安装说明.txt" <<'NOTES'
扫雷 · Minesweeper

将 Minesweeper.app 拖到 Applications 安装。
要求 Apple Silicon Mac、macOS 14 或更新版本。

应用目前使用临时签名，未经过 Apple 公证。
首次打开如遇 macOS 安全提示，请在“系统设置 → 隐私与安全性”中查看并确认打开。

升级时先退出旧版。当前对局、成绩与设置保存在用户应用支持目录，替换应用不会清除它们。

项目：https://github.com/fengcms/Minesweeper-Swift
博客：http://fungleo.com
NOTES
output="$PWD/build/Minesweeper-$version-arm64.dmg"
hdiutil create -volname "扫雷 $version" -srcfolder "$staging_dir" -format UDZO -ov "$output"
hdiutil verify "$output"
(cd build && shasum -a 256 "Minesweeper-$version-arm64.dmg") > "$output.sha256"
print "Built: $output"
