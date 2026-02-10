#!/usr/bin/env bash
set -euo pipefail

APP_NAME="NSWTrainsMenuBar"
BUNDLE_ID="au.com.yellowbox.nswtrainsmenubar"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
TEAM_ID="${TEAM_ID:-6DWA99KDNN}"
APP_SIGNING_IDENTITY="${APP_SIGNING_IDENTITY:-Developer ID Application: Yellowbox Co Pty Ltd (6DWA99KDNN)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-laminar-notary}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-/tmp/nsw-trains-menubar-build}"
DIST_DIR="${DIST_DIR:-$HOME/Desktop/NSWTrainsMenuBar-dist}"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ZIP_PATH="$DIST_DIR/$APP_NAME-$VERSION-$BUILD_NUMBER.zip"
ICON_ICNS="$APP_BUNDLE/Contents/Resources/AppIcon.icns"
FALLBACK_ICON="/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns"

mkdir -p "$BUILD_DIR" "$DIST_DIR"

swift build --configuration release --product "$APP_NAME" --package-path "$PROJECT_ROOT"

BIN_PATH="$PROJECT_ROOT/.build/release/$APP_NAME"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: built binary not found at $BIN_PATH" >&2
  exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$FALLBACK_ICON" "$ICON_ICNS"

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --timestamp --options runtime --sign "$APP_SIGNING_IDENTITY" "$APP_BUNDLE"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

cd "$BUILD_DIR"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP_BUNDLE"
spctl -a -vv "$APP_BUNDLE"

echo "Built, signed, and notarized app: $APP_BUNDLE"
echo "Notarization submission archive: $ZIP_PATH"
