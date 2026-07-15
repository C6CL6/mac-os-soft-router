#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLAN="${1:-}"
REQUEST="${2:-}"

if [ -z "$PLAN" ] || [ -z "$REQUEST" ]; then
  echo "用法：$0 <ten|month|quarter|year> '<授权申请码>'" >&2
  exit 2
fi

cd "$ROOT_DIR"
exec swift run LicenseIssuer issue --plan "$PLAN" --request "$REQUEST"
