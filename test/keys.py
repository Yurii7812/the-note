"""端末で Vim に本当にキーを打ち、できたファイルを確かめる試験。
使い方: python3 test/keys.py 仮のノートのフォルダ"""
import os, pty, sys, time, glob, re, select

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
keys('gs', 1.2)                     # 探す画面（このノートから。S-Tab で全体）
keys('\x1b[Z', 1.0)
keys('2026', 0.8)
keys(CR, 0.8)                       # 日付ノートを開く
keys('gl', 1.5)                     # ブロックへのリンク: S-Tab で全体 → Esc（一覧）→ o でノート内ブロック ON → / で入力 → 探して Enter → 名前を聞かれて、そのまま Enter（最初の文が名前）
keys('\x1b[Z', 1.0)
keys(ESC, 1.8)                      # -Nu NONE の Vim は Esc の後 1 秒、続きのキーを待つ
keys('o', 1.0)
keys('/', 1.0)
keys('子の本文', 1.5)
keys(CR, 1.5)
keys(CR, 1.5)
keys(':w' + CR)
keys('gg\t' + CR)                   # Tab で最初のリンクへ → Enter で開く
keys('\x7f')                        # ⌫ で戻る
keys('gz', 1.5)                     # グループの木（テキスト）。最後に1行足して :w で作る
keys('Go分類X' + ESC, 2.0)
keys(':w' + CR, 1.5)
keys('o  分類Y' + ESC, 2.0)          # 字下げ＝分類X の下の小グループ
keys(':w' + CR, 1.5)
keys('q', 1.0)                      # q で、gz の画面から前のノートへ戻る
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
    if group[0:3] != ['---', 'type: group', '---'] or group[4:6] != ['up:', '[index](index.md)']:
        fail.append(f'gz で作ったグループ: {group}')
    yid, ygroup = n['分類Y']
    if ygroup[4:6] != ['up:', f'[分類X]({gid}.md)']: fail.append(f'Ctrl+O で 分類Y が 分類X の下へ移る: {ygroup}')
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
