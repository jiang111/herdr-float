#!/bin/bash
# 打一个发给别的 Mac 用的安装包：build/Herdr-Float-<版本>.zip（Apple 芯片）。
# 编译、拼装、签名复用 install.sh --no-install，这里只负责压缩和（可选的）公证。
#
# 默认用 install.sh 里的 Apple Development 证书：这种证书不能公证，
# 别人下载后要先去掉隔离属性才能打开（README 的安装一节写了命令）。
#
# 有 Developer ID 证书和公证凭证时，可以出一个双击就能开的包：
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="钥匙串里的凭证名" bash scripts/package.sh
set -euo pipefail
cd "$(dirname "$0")/.."

bash scripts/install.sh --no-install

APP="build/Herdr Float.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ZIP="build/Herdr-Float-$VERSION.zip"

# ditto 能保住签名需要的扩展属性和符号链接，普通 zip 命令可能弄坏签名
ditto -c -k --keepParent "$APP" "$ZIP"

if [ -n "${NOTARY_PROFILE:-}" ]; then
  echo "▸ 提交公证（约 1-5 分钟）"
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  # 公证票据钉在 App 上，要重新压一次
  rm "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  spctl -a -vv "$APP"
else
  echo "  未公证：对方安装后要执行 xattr -dr com.apple.quarantine \"/Applications/Herdr Float.app\""
fi

echo "安装包：${ZIP}（$(du -h "$ZIP" | cut -f1)）"
shasum -a 256 "$ZIP"
