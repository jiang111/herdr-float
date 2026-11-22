#!/bin/bash
# 编译 release，拼成 ~/Applications/Herdr Float.app，ad-hoc 签名后启动。
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP="$HOME/Applications/Herdr Float.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/HerdrFloat "$APP/Contents/MacOS/HerdrFloat"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.herdr-float</string>
  <key>CFBundleName</key><string>Herdr Float</string>
  <key>CFBundleDisplayName</key><string>Herdr Float</string>
  <key>CFBundleExecutable</key><string>HerdrFloat</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force -s - "$APP"
pkill -x HerdrFloat || true
# 等旧进程真的退出，否则新进程会被单实例保护挡掉
for _ in $(seq 1 50); do pgrep -x HerdrFloat >/dev/null || break; sleep 0.1; done
open "$APP"
echo "已安装并启动：$APP"
