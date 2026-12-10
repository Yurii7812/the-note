#!/bin/sh
# the-note の試験。仮のフォルダでだけ動かす
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
export THE_NOTE_BROWSE_PREFS="$T/browse.json"  # 本物の設定に触らない
for t in run keys; do
  rm -rf "$T/notes" "$T/result"; mkdir -p "$T/notes"
  if [ $t = run ]; then
    NOTES=$T/notes timeout 60 vim -Nu NONE -i NONE -n -es -S test/run.vim || true
  else
    timeout 120 python3 -I test/keys.py "$T/notes" > "$T/result" || true
  fi
  if [ "$(cat "$T/result" 2>/dev/null)" = ok ]; then
    echo "$t: ok"
  else
    echo "$t: 失敗"; cat "$T/result" 2>/dev/null || echo '（結果なし）'; fail=1
  fi
done
python3 -I test/mcp.py || fail=1
o=$(python3 -I test/org.py) || fail=1
echo "org: $o"
if command -v node >/dev/null 2>&1; then
  g=$(node gui/test/core-test.js 2>&1) || fail=1
  echo "gui-core: $g"
  E=gui/node_modules/.bin/electron
  [ -x "$E" ] || E=
  if [ -n "$E" ]; then
    gv=$(mktemp -d "$T/gv.XXXX"); gc=$(mktemp -d "$T/gc.XXXX")
    g=$(THE_NOTE_E2E="$PWD/gui/test/e2e.js" THE_NOTE_VAULT="$gv" THE_NOTE_CONFIG="$gc" timeout 90 "$E" gui --no-sandbox 2>/dev/null | tail -3) || fail=1
    echo "gui-e2e: $g"
  else
    echo "gui-e2e: 省略（gui で npm install すると動く）"
  fi
fi
exit $fail
