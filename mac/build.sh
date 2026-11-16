#!/bin/bash
# 编译 macOS 版，生成 dist/ScreenDraw.app 和 dist/ScreenDraw-mac.zip（Apple 芯片与 Intel 通用）。
# 需要苹果命令行工具（xcode-select --install）。
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="dist"
APP="$OUT/ScreenDraw.app"
rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$OUT/build"

for arch in arm64 x86_64; do
  swiftc -swift-version 5 -O -target "$arch-apple-macos12.0" \
    -o "$OUT/build/ScreenDraw-$arch" mac/main.swift -framework Cocoa -framework Carbon
done
lipo -create -output "$APP/Contents/MacOS/ScreenDraw" "$OUT/build/ScreenDraw-arm64" "$OUT/build/ScreenDraw-x86_64"
cp mac/Info.plist "$APP/Contents/Info.plist"
codesign --force -s - "$APP"
(cd "$OUT" && ditto -c -k --keepParent ScreenDraw.app ScreenDraw-mac.zip)
echo "完成：$APP 和 $OUT/ScreenDraw-mac.zip"
