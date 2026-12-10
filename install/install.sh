#!/bin/sh
# the-note を入れる（Linux）
#   git clone https://github.com/Yurii7812/the-note.git ~/the-note
#   sh ~/the-note/install/install.sh
set -e
DIR=$(cd "$(dirname "$0")/.." && pwd)

#   sh install.sh [--vault フォルダ] [--yes] [--no-system]
#     --vault フォルダ   ノートの置き場も決める（~/.config/the-note/vaults の1行目）
#     --yes              確認せずに進める（足りないものを OS のパッケージで入れる）
#     --no-system        OS のパッケージは入れない（足りないものは表示だけ）
#     --gui              GUI（Electron）も入れる（node と npm が要る）。CUI と同じ vault を同時に使える
# 足りないものは、OS のパッケージ管理（apt / dnf / pacman / zypper / brew）で入れる（確認してから）。
#   必須 … Vim（+terminal +popupwin）・Python 3　　推奨 … fzf（無ければ the-note 専用に取得）・ripgrep・クリップボード
# Vim のプラグインは the-note 自身（~/the-note）で、ふだんの ~/.vimrc は変えない。他の Vim プラグインは要らない。
VAULT=; YES=0; NO_SYSTEM=0; GUI=0
while [ $# -gt 0 ]; do
  case "$1" in
    --vault) shift; VAULT=${1:-} ;;
    --yes|-y) YES=1 ;;
    --no-system) NO_SYSTEM=1 ;;
    --gui) GUI=1 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "不明なオプション: $1" >&2; exit 2 ;;
  esac
  shift
done
FZF_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/the-note/fzf"
have() { command -v "$1" >/dev/null 2>&1; }
ask() {
  [ "$YES" = 1 ] && return 0
  printf '%s [Y/n] ' "$1"; read -r ans || ans=n
  case "$ans" in n|N|no|NO) return 1 ;; *) return 0 ;; esac
}

# Vim が the-note に使えるか（+terminal +popupwin）
vim_ok() {
  have vim || return 1
  f=$(vim --version 2>/dev/null)
  case "$f" in *+terminal*) ;; *) return 1 ;; esac
  case "$f" in *+popupwin*) ;; *) return 1 ;; esac
}

PM=
if [ "$(uname -s)" = Darwin ]; then have brew && PM=brew
elif have apt-get; then PM=apt
elif have dnf; then PM=dnf
elif have pacman; then PM=pacman
elif have zypper; then PM=zypper
fi
pkg_name() {
  case "$PM:$1" in
    dnf:vim) echo vim-enhanced ;;
    pacman:python3|brew:python3) echo python ;;
    apt:vim-clip) echo vim-gtk3 ;;
    *:vim-clip) echo xclip ;;
    *:rg) echo ripgrep ;;
    *) echo "$1" ;;
  esac
}

echo "== 必要なものを確かめます"
want=
vim_ok || want="$want vim"
have python3 || want="$want python3"
have fzf || [ -x "$FZF_HOME/bin/fzf" ] || want="$want fzf"
have rg || want="$want rg"
if [ "$(uname -s)" != Darwin ]; then
  if [ -n "${WAYLAND_DISPLAY:-}" ]; then have wl-copy || want="$want wl-clipboard"
  elif [ -n "${DISPLAY:-}" ] && ! have xclip && ! have xsel; then want="$want xclip"; fi
fi
if [ -n "$want" ]; then
  echo "  足りないもの:$want"
  if [ "$NO_SYSTEM" = 0 ] && [ -n "$PM" ] && ask "  $PM で入れますか？（管理者のパスワードを聞かれることがあります）"; then
    pkgs=; for x in $want; do
      [ "$x" = vim ] && [ "$PM" = apt ] && x=vim-gtk3   # +terminal の入った Vim
      pkgs="$pkgs $(pkg_name "$x")"
    done
    SUDO=; [ "$PM" = brew ] || [ "$(id -u)" = 0 ] || SUDO=sudo
    case "$PM" in
      apt) $SUDO apt-get update && $SUDO apt-get install -y $pkgs ;;
      dnf) $SUDO dnf install -y $pkgs ;;
      pacman) $SUDO pacman -S --needed --noconfirm $pkgs ;;
      zypper) $SUDO zypper install -y $pkgs ;;
      brew) brew install $pkgs ;;
    esac || echo "  一部を入れられませんでした" >&2
  else
    echo "  OS のパッケージは入れません"
  fi
fi
# fzf がまだ無ければ、the-note 専用に取得する（~/.local/share/the-note/fzf・起動コマンドが PATH に足す）
if ! have fzf && [ ! -x "$FZF_HOME/bin/fzf" ] && have git; then
  echo "  fzf を the-note 専用に取得します"
  mkdir -p "$(dirname "$FZF_HOME")"
  rm -rf "$FZF_HOME"
  git clone --quiet --depth 1 https://github.com/junegunn/fzf.git "$FZF_HOME" \
    && "$FZF_HOME/install" --bin >/dev/null 2>&1 \
    || echo "  fzf を取得できませんでした" >&2
fi
miss=
vim_ok || { echo "足りない: Vim 8.2 以上（+terminal +popupwin）。Debian なら vim-gtk3" >&2; miss=1; }
have python3 || { echo "足りない: python3" >&2; miss=1; }
have fzf || [ -x "$FZF_HOME/bin/fzf" ] || { echo "足りない: fzf（gs / gc などの探す画面に必要）" >&2; miss=1; }
have rg || echo "注意: ripgrep（rg）が無いと本文の検索が遅くなります"
[ -z "$miss" ] || { echo "上のものを入れてから、もう一度 sh $0 を実行してください" >&2; exit 1; }

# Vim プラグイン（vim-plug）: the-note 専用の場所に入れる。一覧は ~/.config/the-note/plugins（1 行 1 プラグイン）
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/the-note"
mkdir -p "$HOME/.config/the-note" "$DATA_HOME/plug/autoload"
if [ ! -f "$HOME/.config/the-note/plugins" ]; then
  printf '%s\n' '# the-note で使う Vim プラグイン（1 行に 1 つ。例: tpope/vim-surround）。' \
    '# 書いて the-note を起動すると、足りないものは自動で入ります（vim-plug）。' > "$HOME/.config/the-note/plugins"
fi
if [ ! -f "$DATA_HOME/plug/autoload/plug.vim" ] && have curl; then
  curl -fsSLo "$DATA_HOME/plug/autoload/plug.vim" https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim \
    && echo "vim-plug を入れました" || echo "vim-plug を取得できませんでした（起動時にもう一度試します）" >&2
fi

# 起動コマンド
mkdir -p "$HOME/.local/bin"
ln -sf "$DIR/bin/the-note" "$HOME/.local/bin/the-note"

# vim -u ~/.vimrc-the-note でも起動できるように
if [ ! -e "$HOME/.vimrc-the-note" ] || grep -q 'the-note' "$HOME/.vimrc-the-note"; then
  printf '" the-note（中身は %s/vimrc）\nsource %s/vimrc\n' "$DIR" "$DIR" > "$HOME/.vimrc-the-note"
fi

# アプリのメニュー（GUI が入っていれば「the-note」＝GUI・「the-note（Vim版）」＝Vim。無ければ「the-note」＝Vim）
mkdir -p "$HOME/.local/share/applications"
APPS="$HOME/.local/share/applications"
write_desktop() { # ファイル名 表示名 実行するもの
  cat > "$APPS/$1" <<DESK
[Desktop Entry]
Type=Application
Name=$2
Comment=up と down だけのノート
Exec=$3
Terminal=false
Icon=accessories-text-editor
Categories=Office;
DESK
}
menu() {
  rm -f "$APPS/the-note-gui.desktop" "$APPS/the-note-vim.desktop"
  if [ -x "$DIR/gui/node_modules/.bin/electron" ]; then
    write_desktop the-note.desktop "the-note" "$DIR/bin/the-note-gui"
    write_desktop the-note-vim.desktop "the-note（Vim版）" "$DIR/bin/the-note"
  else
    # the-note の窓（Konsole）は the-note 自身が開くので、端末は付けない
    write_desktop the-note.desktop "the-note" "$DIR/bin/the-note"
  fi
}
menu

if [ -n "$VAULT" ]; then
  mkdir -p "$VAULT" && v=$(cd "$VAULT" && pwd)
  mkdir -p "$HOME/.config/the-note"
  { echo "$v"; [ -f "$HOME/.config/the-note/vaults" ] && grep -vxF "$v" "$HOME/.config/the-note/vaults"; } > "$HOME/.config/the-note/vaults.tmp" || true
  mv "$HOME/.config/the-note/vaults.tmp" "$HOME/.config/the-note/vaults"
  echo "ノートの置き場: $v"
fi

if [ "$GUI" = 1 ]; then
  if have npm; then
    echo "== GUI を入れます（Electron のダウンロードに少し時間がかかります）"
    (cd "$DIR/gui" && npm install --no-audit --no-fund) || echo "GUI を入れられませんでした" >&2
    ln -sf "$DIR/bin/the-note-gui" "$HOME/.local/bin/the-note-gui"
    menu
    echo "GUI: アプリのメニューの「the-note」が GUI（Vim 版は「the-note（Vim版）」）。コマンドは the-note-gui"
  else
    echo "GUI には node と npm が要ります（例: sudo apt install nodejs npm）" >&2
  fi
fi

echo "入れました。起動: the-note（index から）・更新: the-note --update"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "~/.local/bin が PATH にありません。~/.profile に追加してください" ;;
esac
