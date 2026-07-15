#!/usr/bin/env bash
set -euo pipefail

: "${PAYMENT_SERVICE_BASE_URL:?请设置 PAYMENT_SERVICE_BASE_URL=https://...}"
case "$PAYMENT_SERVICE_BASE_URL" in
  https://*[^[:space:]]) ;;
  *)
    echo "PAYMENT_SERVICE_BASE_URL 必须是 https://... 地址。" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Mac OS软路由-支付宝沙箱"
EXECUTABLE_NAME="MacMiniVPNGatewayApp"
APP_BUNDLE="$ROOT_DIR/dist/alipay-sandbox/Mac OS软路由-支付宝沙箱.app"
INFO_PLIST="$APP_BUNDLE/Contents/Info.plist"

scan_forbidden_content() {
  local path="$1"
  local marker
  local forbidden_markers=(
    "ALIPAY_SANDBOX_APP_PRIVATE_KEY"
    "SUPABASE_SERVICE_ROLE_KEY"
    "ALIPAY_SANDBOX_LICENSE_PRIVATE_KEY"
  )

  for marker in "${forbidden_markers[@]}"; do
    if /usr/bin/grep -aR -F -q -- "$marker" "$path"; then
      echo "检测到禁止的敏感密钥标记: $marker" >&2
      exit 1
    fi
  done
}

cd "$ROOT_DIR"
scan_forbidden_content "$ROOT_DIR/Sources/MacMiniVPNGatewayApp"

swift build -Xswiftc -DALIPAY_SANDBOX_PAYMENT
BUILD_BINARY="$(swift build -Xswiftc -DALIPAY_SANDBOX_PAYMENT --show-bin-path)/$EXECUTABLE_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_BINARY" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
  cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi
chmod +x "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>$EXECUTABLE_NAME</string>
  <key>CFBundleIdentifier</key><string>com.a-tube.mac-mini-vpn-gateway.alipay-sandbox</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.1.0-alipay-sandbox</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>VPNPaymentServiceBaseURL</key><string>$PAYMENT_SERVICE_BASE_URL</string>
</dict></plist>
PLIST

scan_forbidden_content "$APP_BUNDLE"
/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null
/usr/bin/open -n "$APP_BUNDLE"
echo "$APP_BUNDLE"
