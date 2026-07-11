#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DISPLAY_NAME="Mac OS软路由"
DIST_DIR="$ROOT_DIR/dist"
PKG_PATH="$DIST_DIR/$APP_DISPLAY_NAME.pkg"
DMG_PATH="$DIST_DIR/$APP_DISPLAY_NAME.dmg"
NOTARY_PROFILE="${NOTARYTOOL_PROFILE:-a-tube-notary}"
WAIT_SECONDS="${WAIT_SECONDS:-0}"
PKG_SUBMISSION_IDS=("$@")

if [ "${#PKG_SUBMISSION_IDS[@]}" -eq 0 ]; then
  echo "usage: $0 <pkg-submission-id> [pkg-submission-id ...]" >&2
  echo "optional: WAIT_SECONDS=600 $0 <pkg-submission-id> [...]" >&2
  exit 2
fi

deadline=$((SECONDS + WAIT_SECONDS))
accepted_id=""

while true; do
  for submission_id in "${PKG_SUBMISSION_IDS[@]}"; do
    echo "Checking pkg notarization status: $submission_id"
    info="$(xcrun notarytool info "$submission_id" --keychain-profile "$NOTARY_PROFILE")"
    echo "$info"

    if printf '%s\n' "$info" | grep -q 'status: Accepted'; then
      accepted_id="$submission_id"
      break 2
    fi

    if printf '%s\n' "$info" | grep -q 'status: Invalid'; then
      echo "pkg submission is Invalid; fetching log for $submission_id" >&2
      xcrun notarytool log "$submission_id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    fi
  done

  if [ "$WAIT_SECONDS" -le 0 ] || [ "$SECONDS" -ge "$deadline" ]; then
    echo "no pkg submission is Accepted yet; wait and rerun this script." >&2
    exit 3
  fi

  echo "No Accepted submission yet. Waiting 60 seconds..."
  sleep 60
done

echo "Using accepted pkg submission: $accepted_id"

xcrun stapler staple "$PKG_PATH"
xcrun stapler validate "$PKG_PATH"

xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"

pkgutil --check-signature "$PKG_PATH"
spctl --assess --type install --verbose "$PKG_PATH"
spctl --assess --type open --verbose "$DMG_PATH"

echo "notarization finalized:"
echo "$PKG_PATH"
echo "$DMG_PATH"
