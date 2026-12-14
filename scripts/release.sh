#!/bin/bash
# Release build for Apple Silicon: xcodebuild (Release, arm64) → ad-hoc signature → zip.
#   scripts/release.sh            → dist/Mukoku-<version>-arm64.zip
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(awk -F' = ' '/MARKETING_VERSION = /{ sub(/;.*/, "", $2); print $2; exit }' Mukoku.xcodeproj/project.pbxproj)"
DERIVED="build/DerivedData"
APP="$DERIVED/Build/Products/Release/Mukoku.app"
OUT="dist/Mukoku-$VERSION-arm64.zip"

LOG="build/release.log"
mkdir -p build

echo "▸ xcodebuild Release (arm64)"
if ! xcodebuild -project Mukoku.xcodeproj -scheme Mukoku -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$DERIVED" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  build > "$LOG" 2>&1; then
  grep -E "error:" "$LOG" | sort -u | head -20 || true
  echo "✗ 编译失败，完整日志：$LOG" >&2
  exit 1
fi
grep -E "warning:" "$LOG" | sort -u || true

echo "▸ ad-hoc 签名"
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/Mukoku"

echo "▸ 打包"
mkdir -p dist
rm -f "$OUT"
ditto -c -k --keepParent "$APP" "$OUT"
shasum -a 256 "$OUT"
echo "✓ $OUT"
