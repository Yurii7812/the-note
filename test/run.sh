#!/bin/sh
# the-note の試験。仮のフォルダでだけ動かす
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
export THE_NOTE_BROWSE_PREFS="$T/browse.json"  # 本物の設定に触らない
mkdir -p "$T/home"; export HOME="$T/home"         # 既定の vault（~/notes・~/.config/the-note）に届かない
for t in run fmt2 blocks keys fold; do
  rm -rf "$T/notes" "$T/result"; mkdir -p "$T/notes"
  if [ $t = run ] || [ $t = fmt2 ] || [ $t = blocks ]; then
    NOTES=$T/notes timeout -s KILL 110 vim -Nu NONE -i NONE -n -es -S test/$t.vim || true
  else
    timeout 120 python3 -I test/$t.py "$T/notes" > "$T/result" || true
  fi
  if [ "$(cat "$T/result" 2>/dev/null)" = ok ]; then
    echo "$t: ok"
  else
    echo "$t: 失敗"; cat "$T/result" 2>/dev/null || echo '（結果なし）'; fail=1
  fi
done
python3 -I test/mcp.py || fail=1
b=$(python3 -I test/blocks.py) || fail=1
echo "blocks.py: $b"
o=$(python3 -I test/org.py) || fail=1
echo "org: $o"
exit $fail
