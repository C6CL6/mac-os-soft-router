#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DISPLAY_NAME="Mac OS软路由"
DIST_DIR="$ROOT_DIR/dist"
LOCAL_DIR="$DIST_DIR/local"
LOCAL_DMG="$LOCAL_DIR/MacOSSoftRouter-Local.dmg"
README_PATH="$LOCAL_DIR/README-LOCAL-INSTALL.txt"
STAGING_DIR="$DIST_DIR/local-staging"

find_identity() {
  local prefix="$1"
  security find-identity -v | sed -n "s/.*\"\\($prefix[^\"]*\\)\".*/\\1/p" | head -1
}

APP_IDENTITY="${DEVELOPER_ID_APPLICATION:-$(find_identity 'Developer ID Application:')}"
INSTALLER_IDENTITY="${DEVELOPER_ID_INSTALLER:-$(find_identity 'Developer ID Installer:')}"

cd "$ROOT_DIR"
mkdir -p "$LOCAL_DIR"
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"

if [ -n "$APP_IDENTITY" ] && [ -n "$INSTALLER_IDENTITY" ]; then
  echo "Building Developer ID signed local installer without notarization..."
  DEVELOPER_ID_APPLICATION="$APP_IDENTITY" \
  DEVELOPER_ID_INSTALLER="$INSTALLER_IDENTITY" \
  SKIP_NOTARIZE=1 \
  "$ROOT_DIR/script/release.sh"
else
  echo "Developer ID identities not found; building ad-hoc local app and unsigned pkg..."
  "$ROOT_DIR/script/build_and_run.sh" --package
  "$ROOT_DIR/script/package_installer.sh"
fi

cat >"$STAGING_DIR/README-LOCAL-INSTALL.txt" <<README
Mac OS软路由 local installer

This folder is for local testing or trusted internal testing while Apple
notarization is still pending.

Install:
1. Double-click "$APP_DISPLAY_NAME.pkg".
2. macOS will ask for administrator authorization because the package installs
   the gateway runtime under /Library/Application Support.
3. Open /Applications/$APP_DISPLAY_NAME.app after installation.

Important:
- This local build is not Apple-notarized.
- It may still show a Gatekeeper warning on another Mac.
- Public distribution should use the notarized DMG/PKG after Apple accepts the
  notary submission and stapler validation passes.
README

rm -rf "$LOCAL_DIR/$APP_DISPLAY_NAME.pkg" "$LOCAL_DIR/$APP_DISPLAY_NAME-unsigned.pkg" "$LOCAL_DIR/$APP_DISPLAY_NAME.dmg" "$README_PATH"

if [ -f "$DIST_DIR/$APP_DISPLAY_NAME.pkg" ]; then
  ditto "$DIST_DIR/$APP_DISPLAY_NAME.pkg" "$STAGING_DIR/$APP_DISPLAY_NAME.pkg"
elif [ -f "$DIST_DIR/$APP_DISPLAY_NAME-unsigned.pkg" ]; then
  ditto "$DIST_DIR/$APP_DISPLAY_NAME-unsigned.pkg" "$STAGING_DIR/$APP_DISPLAY_NAME-unsigned.pkg"
fi

if [ -f "$DIST_DIR/$APP_DISPLAY_NAME.dmg" ]; then
  ditto "$DIST_DIR/$APP_DISPLAY_NAME.dmg" "$STAGING_DIR/$APP_DISPLAY_NAME.dmg"
fi

rm -f "$LOCAL_DMG"
hdiutil create \
  -volname "MacOSSoftRouter Local" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$LOCAL_DMG"

ditto "$STAGING_DIR/" "$LOCAL_DIR/"
rm -rf "$STAGING_DIR"

echo "local distribution artifacts:"
find "$LOCAL_DIR" -maxdepth 1 -type f -print
