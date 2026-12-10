#!/bin/sh
# 1行で入れる（新しい PC 用。Linux）
#   curl -fsSL https://raw.githubusercontent.com/Yurii7812/the-note/main/install/bootstrap.sh | sh
#   curl -fsSL .../bootstrap.sh | sh -s -- --vault ~/notes     ノートの置き場も決める
# すでにあれば最新にして、入れ直す（何度やってもよい）。場所は ~/the-note（THE_NOTE_HOME で変えられる）
set -e
DIR=${THE_NOTE_HOME:-$HOME/the-note}
URL=https://github.com/Yurii7812/the-note.git
if ! command -v git >/dev/null 2>&1; then
  echo "git を入れます（管理者のパスワードを聞かれることがあります）"
  SUDO=; [ "$(id -u)" = 0 ] || SUDO=sudo
  if command -v apt-get >/dev/null 2>&1; then $SUDO apt-get update && $SUDO apt-get install -y git
  elif command -v dnf >/dev/null 2>&1; then $SUDO dnf install -y git
  elif command -v pacman >/dev/null 2>&1; then $SUDO pacman -S --needed --noconfirm git
  elif command -v zypper >/dev/null 2>&1; then $SUDO zypper install -y git
  elif command -v brew >/dev/null 2>&1; then brew install git; fi
  command -v git >/dev/null 2>&1 || { echo "git を入れられませんでした。先に入れてください" >&2; exit 1; }
fi
if [ -d "$DIR/.git" ]; then
  git -C "$DIR" pull --ff-only
else
  git clone "$URL" "$DIR"
fi
exec sh "$DIR/install/install.sh" "$@"
