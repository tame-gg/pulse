#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

unset SDKROOT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

CONFIGURATION="${CONFIGURATION:-Release}"
DERIVED="${ROOT}/build"
ARCHIVE_PATH="${DERIVED}/Pulse.xcarchive"
EXPORT_PATH="${DERIVED}/export"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :MARKETING_VERSION' Pulse.xcodeproj/project.pbxproj 2>/dev/null || true)"
if [[ -z "${VERSION}" ]]; then
  VERSION=$(grep -m1 'MARKETING_VERSION:' project.yml | awk '{print $2}' | tr -d '"')
fi
VERSION="${VERSION:-0.1.0}"

echo "==> Generating project"
xcodegen generate

echo "==> Building arm64 Release"
xcodebuild \
  -project Pulse.xcodeproj \
  -scheme Pulse \
  -configuration "$CONFIGURATION" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DERIVED/DerivedData" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  build

APP_PATH="${DERIVED}/DerivedData/Build/Products/${CONFIGURATION}/Pulse.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Build product not found at $APP_PATH" >&2
  exit 1
fi

echo "==> Verifying architecture"
FILE_OUT="$(file "$APP_PATH/Contents/MacOS/Pulse")"
echo "$FILE_OUT"
if echo "$FILE_OUT" | grep -qi 'x86_64'; then
  echo "Error: Intel slice detected. Pulse must be arm64-only." >&2
  exit 1
fi
if ! echo "$FILE_OUT" | grep -qi 'arm64'; then
  echo "Error: arm64 binary not found." >&2
  exit 1
fi

DMG_PATH="${DERIVED}/Pulse-${VERSION}-arm64.dmg"
ZIP_PATH="${DERIVED}/Pulse-${VERSION}-arm64.zip"

echo "==> Packaging ZIP"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Packaging DMG"
rm -f "$DMG_PATH"
STAGE="${DERIVED}/dmg-stage"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp -R "$APP_PATH" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Pulse" -srcfolder "$STAGE" -ov -format UDZO "$DMG_PATH"

echo "App: $APP_PATH"
echo "ZIP: $ZIP_PATH"
echo "DMG: $DMG_PATH"
