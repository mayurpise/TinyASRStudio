#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="TinyASR Studio"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/TinyASR-Studio.dmg"
BUILD_DMG=0
UNIVERSAL=0
SKIP_TESTS=0

for arg in "$@"; do
  case "$arg" in
    --dmg)
      BUILD_DMG=1
      ;;
    --universal)
      UNIVERSAL=1
      ;;
    --skip-tests)
      SKIP_TESTS=1
      ;;
    --help|-h)
      echo "Usage: $0 [--dmg] [--universal] [--skip-tests]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: build-app.sh must be run on macOS to bundle a .app/.dmg." >&2
  exit 1
fi

command -v cargo >/dev/null 2>&1 || { echo "Error: cargo (Rust) is required." >&2; exit 1; }
command -v swift >/dev/null 2>&1 || { echo "Error: swift (Xcode Command Line Tools) is required." >&2; exit 1; }

echo "==> Step 1/5: Building TinyASR native library..."
if [[ "$UNIVERSAL" -eq 1 ]]; then
  bash "$ROOT_DIR/scripts/build-tinyasr.sh" --universal
else
  bash "$ROOT_DIR/scripts/build-tinyasr.sh"
fi

if [[ "$SKIP_TESTS" -eq 0 ]]; then
  echo "==> Step 2/5: Running Swift unit tests..."
  swift test --package-path "$ROOT_DIR"
else
  echo "==> Step 2/5: Skipping Swift unit tests (--skip-tests)"
fi

echo "==> Step 3/5: Building TinyASRStudio release binary..."
if [[ "$UNIVERSAL" -eq 1 ]]; then
  swift build --package-path "$ROOT_DIR" -c release --arch arm64 --arch x86_64
  BIN_PATH="$ROOT_DIR/.build/apple/Products/Release/TinyASRStudio"
else
  swift build --package-path "$ROOT_DIR" -c release
  BIN_PATH="$(swift build --package-path "$ROOT_DIR" -c release --show-bin-path)/TinyASRStudio"
fi

echo "==> Step 4/5: Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/TinyASRStudio"
chmod +x "$APP_BUNDLE/Contents/MacOS/TinyASRStudio"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/LICENSE" "$APP_BUNDLE/Contents/Resources/LICENSE"
cp "$ROOT_DIR/THIRD_PARTY_NOTICES.md" "$APP_BUNDLE/Contents/Resources/THIRD_PARTY_NOTICES.md"

ICON_SRC="$ROOT_DIR/Resources/AppIcon-1024.png"
if [[ -f "$ICON_SRC" ]] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
  ICONSET_DIR="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET_DIR"
  for SIZE in 16 32 128 256 512; do
    sips -z "$SIZE" "$SIZE" "$ICON_SRC" --out "$ICONSET_DIR/icon_${SIZE}x${SIZE}.png" >/dev/null
    DOUBLE=$((SIZE * 2))
    sips -z "$DOUBLE" "$DOUBLE" "$ICON_SRC" --out "$ICONSET_DIR/icon_${SIZE}x${SIZE}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$ICONSET_DIR")"
fi

echo "==> Step 5/5: Ad-hoc code signing..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Built: $APP_BUNDLE"

if [[ "$BUILD_DMG" -eq 1 ]]; then
  echo "==> Creating DMG installer..."
  rm -f "$DMG_PATH"
  STAGING_DIR="$(mktemp -d)"
  cp -R "$APP_BUNDLE" "$STAGING_DIR/"
  ln -s /Applications "$STAGING_DIR/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
  rm -rf "$STAGING_DIR"
  echo "==> Created: $DMG_PATH"
fi
