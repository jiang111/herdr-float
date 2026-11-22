#!/bin/bash
# 打包成正式 App：Apple 芯片原生二进制、图标、版本号、开发者证书签名（Hardened Runtime），装到 /Applications 并启动。
# 不打 Intel：macOS 27 起 x86_64 已被标为弃用，本机也是 Apple 芯片。
# 换证书：SIGN_IDENTITY="证书名或 SHA-1" bash scripts/install.sh
# 只打包不安装：bash scripts/install.sh --no-install（产物在 build/Herdr Float.app）
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Apple Development: YUESONG JIANG (5Z773D82M3)}"
VERSION="1.0.0"
BUILD="$(git rev-list --count HEAD)"
APP_NAME="Herdr Float.app"
STAGE="build/$APP_NAME"
DEST="/Applications/$APP_NAME"

echo "▸ 编译 release"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/HerdrFloat"

echo "▸ 拼装 $STAGE"
rm -rf build
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "$BIN" "$STAGE/Contents/MacOS/HerdrFloat"
cp Resources/AppIcon.icns "$STAGE/Contents/Resources/"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$STAGE/Contents/Info.plist"
plutil -lint "$STAGE/Contents/Info.plist" >/dev/null

echo "▸ 签名：${IDENTITY}"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$STAGE"
codesign --verify --strict --verbose=1 "$STAGE"

[ "${1:-}" = "--no-install" ] && { echo "已打包：${STAGE}"; exit 0; }

echo "▸ 安装到 $DEST"
pkill -x HerdrFloat || true
# 等旧进程真的退出，否则新进程会被单实例保护挡掉
for _ in $(seq 1 50); do pgrep -x HerdrFloat >/dev/null || break; sleep 0.1; done
rm -rf "$DEST"
ditto "$STAGE" "$DEST"

# 以前的开发版装在 ~/Applications，挪进废纸篓，免得出现两个
OLD="$HOME/Applications/$APP_NAME"
if [ -d "$OLD" ]; then
  mv "$OLD" "$HOME/.Trash/Herdr Float 旧版 $(date +%Y%m%d-%H%M%S).app"
  echo "  旧版 ${OLD} 已移到废纸篓"
fi

open "$DEST"
echo "已安装并启动：${DEST}（${VERSION} build ${BUILD}）"
