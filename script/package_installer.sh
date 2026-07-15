#!/usr/bin/env bash
set -euo pipefail

APP_DISPLAY_NAME="Mac OS软路由"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
BUILD_DIR="${TMPDIR:-/private/tmp}/mac-mini-vpn-gateway-installer-$$"
PAYLOAD_DIR="$BUILD_DIR/payload"
SCRIPTS_DIR="$ROOT_DIR/installer/scripts"
APP_BUNDLE="$DIST_DIR/$APP_DISPLAY_NAME.app"
PKG_UNSIGNED="$DIST_DIR/$APP_DISPLAY_NAME-unsigned.pkg"
PKG_SIGNED="$DIST_DIR/$APP_DISPLAY_NAME.pkg"
PKG_UNSIGNED_TMP="$BUILD_DIR/$APP_DISPLAY_NAME-unsigned.pkg"
PKG_SIGNED_TMP="$BUILD_DIR/$APP_DISPLAY_NAME.pkg"
INSTALLED_RUNTIME_SOURCE="/Library/Application Support/Mac Mini VPN Gateway/runtime"
LOCAL_RUNTIME_SOURCE="/Volumes/长城/codex练习/mac-mini-anycast-gateway"
if [ -n "${GATEWAY_RUNTIME_SOURCE:-}" ]; then
  RUNTIME_SOURCE="$GATEWAY_RUNTIME_SOURCE"
elif [ -d "$INSTALLED_RUNTIME_SOURCE/bin" ]; then
  RUNTIME_SOURCE="$INSTALLED_RUNTIME_SOURCE"
else
  RUNTIME_SOURCE="$LOCAL_RUNTIME_SOURCE"
fi
INSTALLER_IDENTITY="${DEVELOPER_ID_INSTALLER:-}"

require_path() {
  if [ ! -e "$1" ]; then
    echo "missing required path: $1" >&2
    exit 1
  fi
}

require_path "$APP_BUNDLE"
require_path "$RUNTIME_SOURCE"
require_path "$RUNTIME_SOURCE/bin"
require_path "$RUNTIME_SOURCE/config.env.example"
require_path "$SCRIPTS_DIR/postinstall"

trap 'rm -rf "$BUILD_DIR"' EXIT
rm -rf "$BUILD_DIR"
mkdir -p "$PAYLOAD_DIR/Applications"
mkdir -p "$PAYLOAD_DIR/Library/Application Support/Mac Mini VPN Gateway"
RUNTIME_TARGET="$PAYLOAD_DIR/Library/Application Support/Mac Mini VPN Gateway/runtime"

ditto --norsrc "$APP_BUNDLE" "$PAYLOAD_DIR/Applications/$APP_DISPLAY_NAME.app"
mkdir -p "$RUNTIME_TARGET/bin" "$RUNTIME_TARGET/pf" "$RUNTIME_TARGET/logs"
ditto --norsrc "$RUNTIME_SOURCE/bin" "$RUNTIME_TARGET/bin"
ditto --norsrc "$RUNTIME_SOURCE/README.md" "$RUNTIME_TARGET/README.md"
ditto --norsrc "$RUNTIME_SOURCE/config.env.example" "$RUNTIME_TARGET/config.env.example"
ditto --norsrc "$RUNTIME_SOURCE/com.a-tube.vpn-gateway.plist" "$RUNTIME_TARGET/com.a-tube.vpn-gateway.plist"
ditto --norsrc "$ROOT_DIR/installer/resources/README-FIRST.txt" "$PAYLOAD_DIR/Library/Application Support/Mac Mini VPN Gateway/README-FIRST.txt"

RUNTIME_INSTALL_PATH="/Library/Application Support/Mac Mini VPN Gateway/runtime"
perl -0pi -e "s#/Volumes/长城/codex练习/mac-mini-vpn-gateway#$RUNTIME_INSTALL_PATH#g; s#/Volumes/长城/codex练习/mac-mini-anycast-gateway#$RUNTIME_INSTALL_PATH#g" \
  "$RUNTIME_TARGET/config.env.example" \
  "$RUNTIME_TARGET/com.a-tube.vpn-gateway.plist"

chmod +x "$RUNTIME_TARGET"/bin/*.sh
find "$PAYLOAD_DIR" -name '._*' -type f -delete
xattr -cr "$PAYLOAD_DIR" 2>/dev/null || true

COPYFILE_DISABLE=1 pkgbuild \
  --root "$PAYLOAD_DIR" \
  --scripts "$SCRIPTS_DIR" \
  --identifier "com.a-tube.mac-mini-vpn-gateway.pkg" \
  --version "1.1.0" \
  --install-location "/" \
  "$PKG_UNSIGNED_TMP"

if [ -n "$INSTALLER_IDENTITY" ]; then
  productsign \
    --sign "$INSTALLER_IDENTITY" \
    "$PKG_UNSIGNED_TMP" \
    "$PKG_SIGNED_TMP"
  ditto "$PKG_SIGNED_TMP" "$PKG_SIGNED"
  rm -f "$PKG_UNSIGNED"
  pkgutil --check-signature "$PKG_SIGNED"
else
  ditto "$PKG_UNSIGNED_TMP" "$PKG_UNSIGNED"
  echo "created unsigned installer: $PKG_UNSIGNED"
  echo "set DEVELOPER_ID_INSTALLER='Developer ID Installer: ...' to create signed pkg"
fi
