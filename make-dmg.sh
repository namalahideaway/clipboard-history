#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="ClipboardHistory"
VOL_NAME="Clipboard History"
VERSION="1.0"
BUILD_DIR="build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"
DMG_OUT="$HOME/Downloads/$APP_NAME-$VERSION.dmg"

FRAMEWORKS=(-framework Cocoa -framework SwiftUI -framework Carbon -framework ServiceManagement)

echo "==> Compiling universal binary (arm64 + x86_64)"
mkdir -p "$BUILD_DIR"
swiftc -O -target arm64-apple-macos14  "${FRAMEWORKS[@]}" -o "$BUILD_DIR/${APP_NAME}_arm64"  src/*.swift
if swiftc -O -target x86_64-apple-macos14 "${FRAMEWORKS[@]}" -o "$BUILD_DIR/${APP_NAME}_x86_64" src/*.swift 2>/dev/null; then
    echo "==> Linking universal (arm64 + x86_64)"
    lipo -create "$BUILD_DIR/${APP_NAME}_arm64" "$BUILD_DIR/${APP_NAME}_x86_64" -output "$BUILD_DIR/$APP_NAME"
else
    echo "==> x86_64 slice unavailable; shipping arm64-only (Apple Silicon)"
    cp "$BUILD_DIR/${APP_NAME}_arm64" "$BUILD_DIR/$APP_NAME"
fi
echo "    archs: $(lipo -archs "$BUILD_DIR/$APP_NAME")"

echo "==> Assembling .app bundle"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
cp Info.plist "$APP_DIR/Contents/Info.plist"

echo "==> Code signing (ad-hoc)"
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --verbose=1 "$APP_DIR" || true

echo "==> Staging DMG contents"
STAGE="$BUILD_DIR/dmg_stage"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp -R "$APP_DIR" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp dist/README.txt "$STAGE/Read Me First.txt"

echo "==> Building DMG -> $DMG_OUT"
rm -f "$DMG_OUT"
hdiutil create \
    -volname "$VOL_NAME" \
    -srcfolder "$STAGE" \
    -ov -format UDZO \
    "$DMG_OUT" >/dev/null

echo "==> Done"
echo "    $DMG_OUT"
ls -lh "$DMG_OUT"
