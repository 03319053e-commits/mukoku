#!/bin/bash
# Builds Mukoku.app without opening Xcode (needs the Xcode 26+ command line tools).
#   ./build.sh            → build/Mukoku.app
#   ./build.sh install    → also copy it to /Applications
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Mukoku.app"
ARCH="$(uname -m)"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SOURCES=( $(find Mukoku -name '*.swift' | sort) )

echo "▸ 编译 ${#SOURCES[@]} 个 Swift 文件（$ARCH，macOS 26+）"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc \
  -swift-version 5 \
  -parse-as-library \
  -O \
  -target "$ARCH-apple-macos26.0" \
  -sdk "$SDK" \
  "${SOURCES[@]}" \
  -o "$APP/Contents/MacOS/Mukoku"

echo "▸ 生成图标"
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
cp Mukoku/Assets.xcassets/AppIcon.appiconset/icon_*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>Mukoku</string>
  <key>CFBundleExecutable</key><string>Mukoku</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>app.mukoku.Mukoku</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Mukoku</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "▸ 本地签名"
codesign --force --sign - "$APP"

if [[ "${1:-}" == "install" ]]; then
  echo "▸ 安装到 /Applications"
  rm -rf "/Applications/Mukoku.app"
  cp -R "$APP" /Applications/
  echo "✓ 已安装：/Applications/Mukoku.app"
else
  echo "✓ 完成：$APP（运行 open \"$APP\"）"
fi
