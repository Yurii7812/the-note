#!/bin/sh
# 画面の試験。試験用のノートのフォルダを作って、裏で（xvfb・窓なし）動かす。本物のノートには触らない
set -e
here=$(dirname "$(readlink -f "$0")")
t=$(mktemp -d)
mkdir -p "$t/notes" "$t/shots"
cat > "$t/notes/index.md" <<'N'
# index

group:
[日記](20000101000001.md)
[話題](20000101000002.md)
N
cat > "$t/notes/20000101000002.md" <<'N'
---
type: group
---
# 話題
up:
[index](index.md)
N
cat > "$t/notes/20000101000001.md" <<'N'
---
type: group
---
# 日記
up:
[index](index.md)
N
THE_NOTE_VAULT="$t/notes" xvfb-run -a nice node "$here/smoke.mjs" "$t/notes" "$t/shots" | tee "$t/out.json"
grep -q '"fail":\[\]' "$t/out.json" && echo "gui: ok（画像: $t/shots）" || { echo "gui: 失敗"; exit 1; }
