#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="ClipboardHistory"
BUNDLE_ID="com.computer.ClipboardHistory"
BUILD_DIR="build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"

echo "==> Compiling Swift sources"
mkdir -p "$BUILD_DIR"
swiftc \
    -O \
    -target arm64-apple-macos14 \
    -framework Cocoa \
    -framework SwiftUI \
    -framework Carbon \
    -o "$BUILD_DIR/$APP_NAME" \
    src/*.swift

echo "==> Assembling .app bundle"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
cp Info.plist "$APP_DIR/Contents/Info.plist"

# Ad-hoc code signing (no keychain, no certificate, never prompts).
echo "==> Code signing (ad-hoc)"
codesign --force --deep --sign - "$APP_DIR"

echo "==> Done: $APP_DIR"
