#!/bin/zsh
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "用法: $0 <帳號名稱>"
  echo "範例: $0 \"Account A\""
  exit 1
fi

NAME="$1"
AGY_BIN="${AGY_BIN:-$HOME/.local/bin/agy}"
if [ ! -x "$AGY_BIN" ]; then
  AGY_BIN="$(command -v agy || true)"
fi
if [ -z "$AGY_BIN" ] || [ ! -x "$AGY_BIN" ]; then
  echo "Error: 找不到 agy CLI" >&2
  exit 1
fi

APP_SUPPORT="$HOME/Library/Application Support/AgyQuotaBar"
PROFILES_DIR="$APP_SUPPORT/profiles"
ACCOUNTS_JSON="$APP_SUPPORT/accounts.json"
mkdir -p "$PROFILES_DIR"

PROFILE_ID="$(/usr/bin/python3 - "$ACCOUNTS_JSON" "$NAME" <<'PY'
import json, os, re, sys
from datetime import datetime, timezone

accounts_path, name = sys.argv[1], sys.argv[2].strip()
accounts = []
if os.path.exists(accounts_path):
    with open(accounts_path, "r", encoding="utf-8") as f:
        accounts = json.load(f)

for acc in accounts:
    if acc.get("name") == name and not acc.get("hankAccount"):
        print(acc["id"])
        sys.exit(0)

slug = re.sub(r"[^a-z0-9_-]+", "-", name.lower()).strip("-") or "account"
used = {a.get("id") for a in accounts}
pid = slug
n = 2
while pid in used:
    pid = f"{slug}-{n}"
    n += 1

accounts.append({
    "id": pid,
    "name": name,
    "createdAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
})
with open(accounts_path, "w", encoding="utf-8") as f:
    json.dump(accounts, f, indent=2, ensure_ascii=False)
print(pid)
PY
)"

PROFILE_DIR="$PROFILES_DIR/$PROFILE_ID"
mkdir -p "$PROFILE_DIR/cache"
echo "$(( $(date +%s) + 315360000 ))" > "$PROFILE_DIR/cache/antigravity-keyring-unavailable"

echo "正在為「$NAME」執行隔離登入（Profile: $PROFILE_DIR）..."
echo "（不會影響系統原本的 agy 或 Antigravity.app 登入）"
unset GEMINI_CLI_HOME
AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1 "$AGY_BIN" --gemini_dir "$PROFILE_DIR" login
echo "完成！請點選右上角 AgyQuotaBar 的「重新整理」。"
