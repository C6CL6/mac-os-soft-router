#!/usr/bin/env bash
set -euo pipefail

if [[ "${SWIFTFLAGS:-}" == *"TEST_PAYMENT"* ]] || [ "${TEST_PAYMENT:-0}" = "1" ]; then
  echo "refusing public release: TEST_PAYMENT must not be enabled" >&2
  exit 2
fi

APP_DISPLAY_NAME="Mac OS软路由"
EXECUTABLE_NAME="MacMiniVPNGatewayApp"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_DISPLAY_NAME.app"
DMG_PATH="$DIST_DIR/$APP_DISPLAY_NAME.dmg"
PKG_PATH="$DIST_DIR/$APP_DISPLAY_NAME.pkg"

APP_IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
INSTALLER_IDENTITY="${DEVELOPER_ID_INSTALLER:-}"
NOTARY_PROFILE="${NOTARYTOOL_PROFILE:-}"
SKIP_NOTARIZE="${SKIP_NOTARIZE:-0}"

usage() {
  cat <<USAGE
usage: $0

Required environment for full public release:
  DEVELOPER_ID_APPLICATION='Developer ID Application: Name (TEAMID)'
  DEVELOPER_ID_INSTALLER='Developer ID Installer: Name (TEAMID)'
  NOTARYTOOL_PROFILE='keychain profile from xcrun notarytool store-credentials'

Optional:
  GATEWAY_RUNTIME_SOURCE='/path/to/mac-mini-vpn-gateway-runtime'
  SKIP_NOTARIZE=1

This script builds the app, signs it with hardened runtime, builds a signed pkg,
creates a dmg, notarizes pkg and dmg, staples tickets, and runs validation.
USAGE
}

require_env() {
  if [ -z "$2" ]; then
    echo "missing required environment variable: $1" >&2
    usage >&2
    exit 2
  fi
}

require_file() {
  if [ ! -e "$1" ]; then
    echo "missing required file: $1" >&2
    exit 1
  fi
}

require_env DEVELOPER_ID_APPLICATION "$APP_IDENTITY"
require_env DEVELOPER_ID_INSTALLER "$INSTALLER_IDENTITY"

if [ "$SKIP_NOTARIZE" != "1" ]; then
  require_env NOTARYTOOL_PROFILE "$NOTARY_PROFILE"
fi

cd "$ROOT_DIR"

swift build -c release
BUILD_BINARY="$(swift build -c release --show-bin-path)/$EXECUTABLE_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_BINARY" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
  cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

cat >"$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$EXECUTABLE_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>com.a-tube.mac-mini-vpn-gateway</string>
  <key>CFBundleName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_DISPLAY_NAME</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleShortVersionString</key>
  <string>1.1.0</string>
  <key>CFBundleVersion</key>
  <string>3</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

/usr/bin/codesign \
  --force \
  --deep \
  --options runtime \
  --timestamp \
  --sign "$APP_IDENTITY" \
  "$APP_BUNDLE"

/usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"
echo "app code signature verified; Gatekeeper assessment runs on final notarized pkg/dmg"

DEVELOPER_ID_INSTALLER="$INSTALLER_IDENTITY" "$ROOT_DIR/script/package_installer.sh"
require_file "$PKG_PATH"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_DISPLAY_NAME" \
  -srcfolder "$PKG_PATH" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

/usr/bin/codesign \
  --force \
  --timestamp \
  --sign "$APP_IDENTITY" \
  "$DMG_PATH"

/usr/bin/codesign --verify --verbose "$DMG_PATH"

if [ "$SKIP_NOTARIZE" != "1" ]; then
  xcrun notarytool submit "$PKG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$PKG_PATH"
  xcrun stapler validate "$PKG_PATH"

  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
fi

pkgutil --check-signature "$PKG_PATH"
if [ "$SKIP_NOTARIZE" != "1" ]; then
  spctl --assess --type install --verbose "$PKG_PATH"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG_PATH"
else
  echo "skipping Gatekeeper pkg/dmg assessment because SKIP_NOTARIZE=1"
fi

echo "release artifacts:"
echo "$APP_BUNDLE"
echo "$PKG_PATH"
echo "$DMG_PATH"
