#!/bin/sh
# 1行で入れる（新しい PC 用。Linux）
#   curl -fsSL https://raw.githubusercontent.com/Yurii7812/the-note/main/install/bootstrap.sh | sh
#   curl -fsSL .../bootstrap.sh | sh -s -- --vault ~/notes     ノートの置き場も決める
# すでにあれば最新にして、入れ直す（何度やってもよい）。場所は ~/the-note（THE_NOTE_HOME で変えられる）
set -e
DIR=${THE_NOTE_HOME:-$HOME/the-note}
URL=https://github.com/Yurii7812/the-note.git
command -v git >/dev/null 2>&1 || { echo "git がありません。先に入れてください（例: sudo apt install git）" >&2; exit 1; }
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull --ff-only
else
  git clone "$URL" "$DIR"
fi
exec sh "$DIR/install/install.sh" "$@"
