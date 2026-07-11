#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<USAGE
usage: $0 <ten|month|quarter|year> [start-date]

Examples:
  $0 month
  $0 year 2026-07-09

Plans:
  ten      4.8 yuan / 10 days
  month    9.8 yuan / 30 days
  quarter 19.8 yuan / 90 days
  year    59.8 yuan / 365 days
USAGE
}

PLAN="${1:-}"
START_DATE="${2:-}"

if [ -z "$PLAN" ] || [ "$PLAN" = "-h" ] || [ "$PLAN" = "--help" ]; then
  usage
  exit 0
fi

python3 - "$PLAN" "$START_DATE" <<'PY'
import datetime
import hashlib
import sys

secret = "A-tube-Mac-OS-Soft-Router-License-v1"
plans = {
    "ten": ("TEN", 10, "4.8 yuan / 10 days"),
    "month": ("MONTH", 30, "9.8 yuan / 30 days"),
    "quarter": ("QUARTER", 90, "19.8 yuan / 90 days"),
    "year": ("YEAR", 365, "59.8 yuan / 365 days"),
}

plan_arg = sys.argv[1].lower()
start_arg = sys.argv[2]

if plan_arg not in plans:
    print(f"unknown plan: {plan_arg}", file=sys.stderr)
    sys.exit(2)

if start_arg:
    try:
        start_date = datetime.datetime.strptime(start_arg, "%Y-%m-%d").date()
    except ValueError:
        print("start-date must be YYYY-MM-DD", file=sys.stderr)
        sys.exit(2)
else:
    start_date = datetime.date.today()

plan_code, days, price = plans[plan_arg]
expiry_date = start_date + datetime.timedelta(days=days)
expiry = expiry_date.strftime("%Y%m%d")
payload = f"MOSR|{plan_code}|{expiry}|{secret}"
checksum = hashlib.sha256(payload.encode("utf-8")).hexdigest().upper()[:10]
key = f"MOSR-{plan_code}-{expiry}-{checksum}"

print(f"plan:        {plan_arg} ({price})")
print(f"start date:  {start_date.isoformat()}")
print(f"expiry date: {expiry_date.isoformat()}")
print(f"license key: {key}")
PY
