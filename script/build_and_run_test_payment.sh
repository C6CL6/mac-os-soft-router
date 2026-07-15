#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Mac OS软路由-测试支付"
EXECUTABLE_NAME="MacMiniVPNGatewayApp"
APP_BUNDLE="$ROOT_DIR/dist/test-payment/$APP_NAME.app"
PUBLIC_KEY_SOURCE="$ROOT_DIR/Sources/MacMiniVPNGatewayApp/Configuration/TestLicensePublicKey.swift"

if [ ! -f "$PUBLIC_KEY_SOURCE" ]; then
  echo "缺少测试公钥，请先运行 ./script/setup_test_payment_key.sh" >&2
  exit 1
fi
if ! lsof -nP -iTCP@127.0.0.1:8787 -sTCP:LISTEN >/dev/null 2>&1; then
  echo "本地测试支付服务未启动，请先运行 ./script/run_test_payment_server.sh" >&2
  exit 1
fi

cd "$ROOT_DIR"
swift build -Xswiftc -DTEST_PAYMENT
BUILD_BINARY="$(swift build --show-bin-path)/$EXECUTABLE_NAME"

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
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>$EXECUTABLE_NAME</string>
  <key>CFBundleIdentifier</key><string>com.a-tube.mac-mini-vpn-gateway.test-payment</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.1.0-test</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null
pkill -x "$EXECUTABLE_NAME" >/dev/null 2>&1 || true
open -n "$APP_BUNDLE"
sleep 2
pgrep -x "$EXECUTABLE_NAME" >/dev/null
echo "$APP_BUNDLE"
