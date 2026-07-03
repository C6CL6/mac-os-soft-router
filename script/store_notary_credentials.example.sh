#!/usr/bin/env bash
set -euo pipefail

xcrun notarytool store-credentials "a-tube-notary" \
  --apple-id "YOUR_APPLE_ID@example.com" \
  --team-id "YOUR_TEAM_ID" \
  --password "YOUR_APP_SPECIFIC_PASSWORD"
