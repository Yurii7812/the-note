# the-note

up と down だけの、ごく小さなノート（Vim のプラグイン）。Gnosis を極限まで削ったもの。

## ノートの形

```markdown
# 題
up:
[親の題](20261201090000.md)

本文

down:
[子の題](20261210153012.md)
```

- ファイル名は秒までのタイムスタンプ。題は先頭の `# 見出し`。
- `up:` は人が書く（題のすぐ下・1行に1リンク・空行で終わり・複数可）。
- `down:` から下（ファイルの最後）はプログラムが書く。保存のたびに作り直す。
- バックリンクはファイルに書かない。`\b` で探す。
- ノートの置き場所（vault）は選べる（下の「vault」）。最初は `~/notes`。

## キー

| キー | 動き |
|---|---|
| `\n` | 今のノートの子を作る |
| `\h` | 子を作り、カーソル行の直下にリンクを入れる |
| `\d` | 今日の日記を開く。なければ作る（up は `日記`） |
| `\l` | 題で探して、カーソル行の直下にリンクを入れる |
| `\f` | 題で探して開く |
| `\t` | up/down の窓を出す・消す |
| `\b` | バックリンクの一覧 |
| `Enter` | リンク先を開く |
| `Tab` / `Shift+Tab` | 次の / 前のリンクへ |
| `⌫` | 戻る |
| `\.` | 戻るを戻す |
| `_` | 直前のノートと往復 |

検索の窓: 打つと絞り込み・`Ctrl+J`/`Ctrl+K` で選ぶ・`Enter` で決定・`Esc` でやめる。

`:TheNoteRebuild` で全ノートの down を作り直す（Vim の外でファイルをいじったとき）。

## 入れ方（Linux）

```sh
git clone https://github.com/Yurii7812/the-note.git ~/the-note
sh ~/the-note/install/install.sh
```

- 起動コマンド `the-note`（`~/.local/bin`）・`~/.vimrc-the-note`・アプリのメニューを作る。
- 必要なのは Vim（8.2 以上）だけ。ripgrep（`rg`）があると速い。
- ふだんの `~/.vimrc` は読むが、変えない。この PC だけの追加設定は `~/.config/the-note/vimrc` に書く。

## 起動・更新

- `the-note` … the-note の窓を開いて index から（`the-note --here` は今の端末の中で）（`vim -u ~/.vimrc-the-note` でも同じ設定で起動する）
- `the-note --update` … GitHub から最新にする

## vault（ノートを置くフォルダ）

- `:TheNoteVault` … 覚えている vault の一覧から選ぶ（別のフォルダも入力できる）
- `:TheNoteVault ~/どこか` … そのフォルダに切り替える（無ければ作るか聞く）
- `the-note --vault ~/どこか` … その vault で開く
- 選んだ vault は `~/.config/the-note/vaults` に覚える（1行目が今の vault）。次からもそれで開く。

## 大きさ

- `\+` / `\-` … 文字を大きく・小さく（保存する。the-note の窓ならその場で変わる）
- `\=` … 文字の大きさを最初（13）に戻す
- `:TheNoteFontSize 16` … 文字の大きさを数で決める
- 最初は大画面（最大化）で開く。`:TheNoteMaximize off` で次から決まった大きさで開く（`on` で戻す）
- `:TheNoteWindow 100 35` … 大画面でないときの窓の大きさ（横・縦の文字数）。次に開いたときから
- `:TheNoteWindowNow` … 今の窓の大きさを覚える
- 設定は `~/.config/the-note/settings`。the-note の窓は Konsole（専用のプロファイルを使うので、ふだんの Konsole の設定は変えない）。Konsole が無ければ今の端末で開く。

## 試験

`sh test/run.sh`（仮のフォルダでだけ動く）
