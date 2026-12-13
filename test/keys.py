"""端末で Vim に本当にキーを打ち、できたファイルを確かめる試験。
使い方: python3 test/keys.py 仮のノートのフォルダ"""
import os, pty, sys, time, glob, re, select, json
from pathlib import Path

notes = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
pid, fd = pty.fork()
if pid == 0:
    os.environ.update(TERM='xterm', NOTES=notes)
    os.execvp('vim', ['vim', '-Nu', 'NONE', '-i', 'NONE', '-n',
                      '--cmd', f'set rtp^={root}',
                      '--cmd', f'let g:the_note_dir = "{notes}"',
                      '-c', 'runtime plugin/the_note.vim', '-c', 'TheNoteDiary'])

def drain(t=0.4):
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try: SEEN.append(os.read(fd, 65536))
            except OSError: return

SEEN = []

def keys(s, wait=0.5):
    for ch in s:
        os.write(fd, ch.encode())
        time.sleep(0.02)
    drain(wait)

def notes_by_title():
    d = {}
    for p in glob.glob(notes + '/*.md'):
        lines = open(p, encoding='utf-8').read().split('\n')
        if lines[0] == '---' and '---' in lines[1:]:  # 作成日時（created:）は比べない
            e = lines.index('---', 1)
            lines = [l for i, l in enumerate(lines) if i > e or not l.startswith('created:')]
            if lines[:2] == ['---', '---']:
                lines = lines[2:]
        t = next((l for l in lines if l.startswith('# ')), '# ')
        d[t[2:]] = (os.path.basename(p)[:-3], lines)
    return d

ESC, CR = '\x1b', '\r'
fail = []
drain(1.5)
keys(ESC)                          # gj は入力状態で開くので、まず Esc
keys('Go本文', 2.5)                 # 挿入モードのまま無操作で保存
if not any('本文' in lines for _, lines in notes_by_title().values()):
    fail.append('挿入中のデバウンス自動保存が働かない')
keys(ESC)
keys('gn', 1.5)                     # 子ノートを作り、カーソル行の直下にリンク
keys('子の本文' + ESC, 1.8)        # Esc だけで即保存
if not any('子の本文' in lines for _, lines in notes_by_title().values()):
    fail.append('Esc で即時保存されない')
keys('gr新しい子' + CR)              # あとで題を付ける
keys('gs', 1.2)                     # 探す画面（打つと全体から）
keys('2026', 0.8)
keys(CR, 0.8)                       # 日付ノートを開く
keys('gl', 1.5)                     # ブロックへのリンク: Esc（一覧）→ o で個別ノートの中も → / で入力 → 探して Enter（名前は自動で付く）
keys(ESC, 1.8)                      # -Nu NONE の Vim は Esc の後 1 秒、続きのキーを待つ
keys('o', 1.0)
keys('/', 1.0)
keys('子の本文', 1.5)
keys(CR, 1.5)
keys(':w' + CR)
keys('gg\t' + CR)                   # Tab で最初のリンクへ → Enter で開く
keys('\x7f')                        # ⌫ で戻る
keys('gi', 1.0)
keys('gggoa', 1.0)                   # index の go → a → 小グループを作る
keys(CR, .7)
keys('分類X' + CR, 1.5)
keys('/^分類X$' + CR)
keys(CR, 1.0)                       # 分類Xを開く（go は継続）
keys('gga', 1.0)
keys(CR, .7)
keys('分類Y' + CR, 1.5)
keys('go', 1.0)                     # go を閉じる

# 行のビジュアル選択から gt。範囲の先頭に印を付け、元の本文をそのまま残す。
visual_note = Path(notes) / '20000101000700.md'
visual_lines = ['選択前の文', '選択範囲の先頭', '選択範囲の末尾', '選択後の文']
visual_note.write_text('# ビジュアルタグ\n\n' + '\n'.join(visual_lines) + '\n', encoding='utf-8')
keys(':e ' + str(visual_note) + CR)
keys('/^選択範囲の先頭$' + CR + 'Vjgt')
keys('分類X' + CR, 1.2)
saved = visual_note.read_text(encoding='utf-8').splitlines()
marks = [i for i, line in enumerate(saved) if line.startswith('### ')]
if len(marks) != 1 or saved[marks[0]] != '### ' + visual_lines[1] or not (
        saved.index(visual_lines[0]) < marks[0] < saved.index(visual_lines[1])):
    fail.append(f'ビジュアル gt: 選択範囲の先頭に印がない: {saved}')
if [line for line in saved if line in visual_lines] != visual_lines:
    fail.append(f'ビジュアル gt: 元の本文が変わった: {saved}')
scopes = Path(notes) / '.the-note' / 'ranges.json'
if not scopes.exists() or not any(row['text'] == '\n'.join(visual_lines[1:3])
                                 for row in json.loads(scopes.read_text(encoding='utf-8')).values()):
    fail.append('ビジュアル gt: 選んだ複数行が範囲として記録されない')

# go でチェックボックスを有効にしてから、通常画面の Space でチェックする。
check_group = next((p for p in Path(notes).glob('*.md') if '# 分類X' in p.read_text(encoding='utf-8').splitlines()), None)
if check_group:
    keys(':e ' + str(check_group) + CR)
    keys('/^選択範囲の先頭$' + CR + 'goCgo')
    keys(' ')
    current = check_group.read_text(encoding='utf-8').splitlines()
    if '- [x] [選択範囲の先頭](20000101000700.md#選択範囲の先頭)' not in current:
        fail.append(f'通常画面 Space: Markdown チェックが保存されない: {current}')
    keys('goC')
    keys('no' + CR)
    if '- [x]' not in check_group.read_text(encoding='utf-8'):
        fail.append('C: yes 以外でチェック欄が消えた')
    keys('C')
    keys('yes' + CR)
    if '- [x]' in check_group.read_text(encoding='utf-8'):
        fail.append('C: yes でチェック欄が外れない')
    keys('go')

keys('gj', 1.0)                     # 今日のノートを入力状態で開く
keys('末尾の追記', 2.5)             # 入力中の自動保存のあとで改行して続けても、行が消えない
keys(CR + '二行目', 2.5)
keys(ESC + 'Go', 2.5)               # ファイルの最後（バックリンクの下ではなく本文の最後）に新しい行を開いて書く
keys('三行目', 2.5)
keys(ESC, 0.5)
keys(':qa!' + CR, 1)

n = notes_by_title()
day = time.strftime('%Y-%m-%d')
try:
    cid, child = n['新しい子']
    did, diary = n[day]
    if child[1:3] != ['from:', f'[{day}]({did}.md)']: fail.append(f'子の親: {child}')
    if '子の本文' not in child: fail.append(f'子の本文: {child}')
    if '### 子の本文' not in child or child.index('### 子の本文') > child.index('子の本文'): fail.append(f'選んだブロックの先頭に名前: {child}')
    link = f'[子の本文]({cid}.md#子の本文)'
    if link not in diary: fail.append(f'日記のリンク: {diary}')
    if '末尾の追記' not in diary: fail.append(f'gj で入力状態: {diary}')
    elif '二行目' not in diary or diary.index('二行目') != diary.index('末尾の追記') + 1: fail.append(f'改行して続けた行が前の行と混ざった: {diary}')
    elif '三行目' not in diary or diary.index('三行目') < diary.index('二行目') or any('三行目' in l and l != '三行目' for l in diary): fail.append(f'末尾に開いた行の文字が混ざった: {diary}')
    gid, group = n['分類X']
    heading = group.index('# 分類X')
    if group[heading:heading + 3] != ['# 分類X', 'parent:', '[index](index.md)']:
        fail.append(f'go の a で作ったグループ: {group}')
    yid, ygroup = n['分類Y']
    if ygroup[:3] != ['# 分類Y', 'parent:', f'[分類X]({gid}.md)']: fail.append(f'分類X の go で a: 分類Y は 分類X の下: {ygroup}')
    index = open(notes + '/index.md', encoding='utf-8').read()
    if f'[分類X]({gid}.md)' not in index: fail.append('index の下にグループがない')
    for name, (_, lines) in n.items():
        if len(lines) > 1 and lines[-1] == '' and lines[-2] == '': fail.append(f'末尾に余分な空行: {name}')
except KeyError as e:
    fail.append(f'できたはずのノートが無い: {e} {sorted(n)}')

import re
errs = sorted(set(re.findall(r'E\d{2,4}: [^\r\n\x1b]{0,60}', b''.join(SEEN).decode('utf-8', 'ignore'))))
if errs: fail.append('画面に Vim のエラーが出た: ' + ' / '.join(errs[:3]))

print('ok' if not fail else '\n'.join(fail))
