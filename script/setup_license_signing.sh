#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="/Volumes/长城/codex练习/mac-os-soft-router-license-private"

mkdir -p "$BACKUP_DIR"
chmod 700 "$BACKUP_DIR"
cd "$ROOT_DIR"
exec swift run LicenseIssuer setup \
  --backup "$BACKUP_DIR/license-private.backup" \
  --public-key-source "$ROOT_DIR/Sources/MacMiniVPNGatewayApp/Configuration/LicensePublicKey.swift"
