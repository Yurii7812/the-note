#!/bin/sh
# the-note を入れる（Linux）
#   git clone https://github.com/Yurii7812/the-note.git ~/the-note
#   sh ~/the-note/install/install.sh
set -e
DIR=$(cd "$(dirname "$0")/.." && pwd)

if ! command -v vim >/dev/null 2>&1; then
  echo "Vim がありません。先に入れてください（例: sudo apt install vim）" >&2
  exit 1
fi
command -v rg >/dev/null 2>&1 || echo "ripgrep（rg）があると速くなります（無くても動きます）"

# 起動コマンド
mkdir -p "$HOME/.local/bin"
ln -sf "$DIR/bin/the-note" "$HOME/.local/bin/the-note"

# vim -u ~/.vimrc-the-note でも起動できるように
if [ ! -e "$HOME/.vimrc-the-note" ] || grep -q 'the-note' "$HOME/.vimrc-the-note"; then
  printf '" the-note（中身は %s/vimrc）\nsource %s/vimrc\n' "$DIR" "$DIR" > "$HOME/.vimrc-the-note"
fi

# アプリのメニュー
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/the-note.desktop" <<DESK
[Desktop Entry]
Type=Application
Name=the-note
Comment=up と down だけのノート
Exec=$DIR/bin/the-note
Terminal=true
Icon=accessories-text-editor
Categories=Office;
DESK

echo "入れました。起動: the-note（index から）・更新: the-note --update"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "~/.local/bin が PATH にありません。~/.profile に追加してください" ;;
esac
