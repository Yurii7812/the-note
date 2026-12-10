#!/bin/sh
# the-note を入れる（Linux）
#   git clone https://github.com/Yurii7812/the-note.git ~/the-note
#   sh ~/the-note/install/install.sh
set -e
DIR=$(cd "$(dirname "$0")/.." && pwd)

#   sh install.sh [--vault フォルダ]   ノートの置き場も決める（~/.config/the-note/vaults の1行目）
VAULT=
if [ "${1:-}" = "--vault" ] && [ -n "${2:-}" ]; then VAULT=$2; fi

# 必要なもの: Vim 8.2 以上（+terminal +popupwin）・python3・fzf（無いと探す画面が使えない）・rg（あると速い）
miss=
need() { command -v "$1" >/dev/null 2>&1 || { echo "足りない: $1 … $2" >&2; miss=1; }; }
need vim "例: sudo apt install vim"
need python3 "例: sudo apt install python3"
need fzf "例: sudo apt install fzf（gs / gc / gz などの探す画面に必要）"
if command -v vim >/dev/null 2>&1; then
  f=$(vim --version 2>/dev/null)
  case "$f" in *+terminal*) ;; *) echo "足りない: この Vim は +terminal が無い（vim-gtk3 など機能の多い Vim に）" >&2; miss=1 ;; esac
  case "$f" in *+popupwin*) ;; *) echo "足りない: この Vim は +popupwin が無い（Vim 8.2 以上に）" >&2; miss=1 ;; esac
fi
command -v rg >/dev/null 2>&1 || echo "ripgrep（rg）があると速くなります（無くても動きます）"
[ -z "$miss" ] || { echo "上のものを入れてから、もう一度 sh $0 を実行してください" >&2; exit 1; }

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

if [ -n "$VAULT" ]; then
  mkdir -p "$VAULT" && v=$(cd "$VAULT" && pwd)
  mkdir -p "$HOME/.config/the-note"
  { echo "$v"; [ -f "$HOME/.config/the-note/vaults" ] && grep -vxF "$v" "$HOME/.config/the-note/vaults"; } > "$HOME/.config/the-note/vaults.tmp" || true
  mv "$HOME/.config/the-note/vaults.tmp" "$HOME/.config/the-note/vaults"
  echo "ノートの置き場: $v"
fi

echo "入れました。起動: the-note（index から）・更新: the-note --update"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "~/.local/bin が PATH にありません。~/.profile に追加してください" ;;
esac
