#!/usr/bin/env bash
set -euo pipefail

cat >&2 <<'MESSAGE'
旧版共享密钥授权码已经停用，不能再使用这个脚本直接按日期生成授权码。

请让用户从 App 的“授权”页复制授权申请码，然后运行：
  ./script/issue_license.sh <ten|month|quarter|year> '<授权申请码>'
MESSAGE
exit 2
