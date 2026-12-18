#!/usr/bin/env bash
# 没有完整 Xcode 时，把 Web 构建包成 macOS WKWebView 壳，装到 /Applications/生活笔记.app。
# 注意：这是 Web 版 macOS 壳，不是 Flutter 原生 macOS 构建。
# 数据目录用 LifeNote（Application Support/LifeNote），旧 Quanzi 目录由壳在启动时自动迁移。
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="生活笔记"
BIN_NAME="LifeNote"
INSTALL="/Applications/${APP_NAME}.app"
LEGACY_INSTALL="/Applications/LifeNote.app"
STAGE="$PWD/build/macos_wrapper/${APP_NAME}.app"
LEGACY_STAGE="$PWD/build/macos_wrapper/LifeNote.app"

echo "== 关闭旧实例 =="
osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
killall -9 "$BIN_NAME" >/dev/null 2>&1 || true
# 清理改名前的旧二进制（仅杀进程，不动数据目录）。
killall -9 "Quanzi" >/dev/null 2>&1 || true

echo "== 准备 App Bundle =="
rm -rf "$STAGE" "$LEGACY_STAGE"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp tool/macos_wrapper/Info.plist "$STAGE/Contents/Info.plist"
rm -rf "$STAGE/Contents/Resources/site_publish"
cp -R site_publish "$STAGE/Contents/Resources/site_publish"
cp tool/AppIcon.icns "$STAGE/Contents/Resources/AppIcon.icns"

echo "== 编译 WKWebView 壳 =="
swiftc -O -target arm64-apple-macosx12.0 \
  tool/macos_wrapper/main.swift \
  -o "$STAGE/Contents/MacOS/$BIN_NAME"

echo "== ad-hoc 签名 =="
codesign --force --deep --sign - "$STAGE" >/dev/null 2>&1 || true

echo "== 安装到 $INSTALL =="
if [[ -d "$INSTALL" ]]; then
  rm -rf "$INSTALL"
fi
if [[ -d "$LEGACY_INSTALL" ]]; then
  rm -rf "$LEGACY_INSTALL"
fi
cp -R "$STAGE" "$INSTALL"
echo "已安装：$INSTALL"
