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
- ノートの置き場所は `~/notes`（`g:the_note_dir` で変えられる）。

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

- `the-note` … index から開く（`vim -u ~/.vimrc-the-note` でも同じ設定で起動する）
- `the-note --update` … GitHub から最新にする

## 試験

`sh test/run.sh`（仮のフォルダでだけ動く）
