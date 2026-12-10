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
            try: os.read(fd, 65536)
            except OSError: return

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
keys('Go本文', 2.5)                 # 挿入モードのまま無操作で保存
if not any('本文' in lines for _, lines in notes_by_title().values()):
    fail.append('挿入中のデバウンス自動保存が働かない')
keys(ESC)                          # 日記に本文を書く
keys('\\nh')                       # \n → h: 子を作り、直下にリンク（題はまだ）
keys('子の本文' + ESC, 0.3)        # Esc だけで即保存
if not any('子の本文' in lines for _, lines in notes_by_title().values()):
    fail.append('Esc で即時保存されない')
keys('nt新しい子' + CR)              # あとで題を付ける
keys(':TheNoteFind' + CR + '日記', 0.8)
keys(CR)                           # 検索で「日記」を開く
keys('4G\\l', 1.5)                  # \l → fzf の画面。C-a で全部から探す
keys('\x01', 0.8)
keys('新しい子', 1.2)
keys(CR, 0.8)
keys('h' + ':w' + CR)               # 日記ノートの本文にリンク
keys('gg\t' + CR)                # Tab で最初のリンクへ → Enter で開く
keys('\x7f')                       # ⌫ で戻る
keys(':call writefile([expand("%:t:r")], "' + notes + '/../where")' + CR)
keys('\\n')                         # \n を押しまちがえ → q でやめる（ノートは作られない）
keys('q')
keys(':call writefile([len(glob("' + notes + '/*.md", 0, 1))], "' + notes + '/../count1")' + CR)
keys('\\n')
keys(ESC)
keys(':call writefile([len(glob("' + notes + '/*.md", 0, 1))], "' + notes + '/../count2")' + CR)
keys('5G')                          # 本文のリンクで zl → 表示名を変える
keys('zl子' + CR + ':w' + CR)
keys('\\o')                         # どこにも所属しないノート
keys('ふと思ったこと' + ESC + ':w' + CR)
keys('\\a', 0.8)                   # 未所属の一覧 → 一番上を開く
keys(CR)
keys(':call writefile([join(getline(1, "$"), "|")], "' + notes + '/../orphan")' + CR)
keys('gs', 1.5)                     # gs → fzf の画面で探して開く
keys('\x01', 0.8)
keys('新しい子', 1.2)
keys(CR, 0.8)
keys(':call writefile([expand("%:t:r")], "' + notes + '/../gs")' + CR)
keys('Go目印の行*' + ESC + ':w' + CR)   # 保存で「### 目印の行」になる   # 印を付けて \m で一覧 → その行へ
keys('gg\\m', 3.0)
keys(CR, 0.8)
keys(':call writefile([getline(".")], "' + notes + '/../mark")' + CR)
keys('G\\k', 3.0)                   # \k でこのノートの印へリンク
keys(CR, 0.8)
keys(':call writefile([join(getline(1, "$"), "|")], "' + notes + '/../selflink")' + CR)
keys('\\i')                         # index で
keys('zwりんごの話' + ESC)           # zw で本文の一番下に書く
keys('0v2l\\l', 1.5)               # 「りんご」を選んで \l → 一致なし → Enter → y で作る
keys('\x01', 1.0)
keys(CR, 0.8)
keys('y', 0.5)
keys('\\n')                         # \n → u（親）
keys('u')
keys('上の本文' + ESC + ':w' + CR)
keys('\\i')                         # index で gs → → で「日記」の中へ → ← で戻る → Enter
keys('gs', 1.5)
keys('日記', 1.0)
keys('\x1b[C', 1.0)
keys('\x1b[D', 1.0)
keys(CR, 0.8)
keys(':call writefile([expand("%:t:r")], "' + notes + '/../arrow")' + CR)
keys(':qa!' + CR, 1)

n = notes_by_title()
day = time.strftime('%Y-%m-%d')
try:
    cid, child = n['新しい子']
    did, diary = n[day]
    gid, group = n['日記']
    if child[1:3] != ['context:', f'[{day}]({did}.md)']: fail.append(f'子の up: {child}')
    if '子の本文' not in child: fail.append(f'子の本文: {child}')
    link = f'[新しい子]({cid}.md)'
    if diary[diary.index('本文') + 1] != link: fail.append(f'直下のリンク: {diary}')
    if diary[-3:] != ['down:', link, ''] and diary[-2:] != ['down:', link]:
        fail.append(f'日記の down: {diary}')
    if group[0:6] != ['---', 'type: group', '---', '# 日記', 'group:', '[index](index.md)']: fail.append(f'日記はグループ: {group}')
    if f'[子]({cid}.md)' not in group[:group.index('down:')]: fail.append(f'\\l のリンクと zl: {group}')
except KeyError as e:
    fail.append(f'ノートがない: {e} {list(n)}')
where = open(notes + '/../where').read().strip()
orphan = open(notes + '/../orphan').read()
if 'ふと思ったこと' not in orphan or 'context:' in orphan or 'group:' in orphan: fail.append(f'\\o と \\a: {orphan}')
c1, c2 = (open(notes + f'/../count{k}').read().strip() for k in (1, 2))
before = len(glob.glob(notes + '/*.md'))
if c1 != c2: fail.append(f'\\h を q / Esc でやめる: {c1} {c2}')
gs = open(notes + '/../gs').read().strip()
arrow = open(notes + '/../arrow').read().strip()
if arrow != gid: fail.append(f'→ ← で中へ・上へ: {arrow}')
mark = open(notes + '/../mark').read().strip()
if gs != cid: fail.append(f'gs で開く: {gs}')
selflink = open(notes + '/../selflink').read()
if '[目印の行](' not in selflink or '.md#目印の行)' not in selflink: fail.append(f'\\k で自分の印へ: {selflink}')
if mark != '### 目印の行': fail.append(f'\\m で印へ: {mark}')
if where != gid: fail.append(f'Tab→Enter→⌫ で日記ノートに戻らない: {where}')
try:
    n = notes_by_title()
    rid, ringo = n['りんご']
    idx = open(notes + '/index.md', encoding='utf-8').read().split('\n')
    if f'[りんご]({rid}.md)の話' not in idx: fail.append(f'範囲選択の \\l: {idx}')
    if ringo[1:3] != ['group:', '[index](index.md)']: fail.append(f'新しいノートの up: {ringo}')
    up_id = [os.path.basename(p)[:-3] for p in glob.glob(notes + '/*.md')
             if '上の本文' in open(p, encoding='utf-8').read().split('\n')]
    if not up_id: fail.append('\\h u のノートがない')
    elif idx[1:3] != ['context:', f'[{up_id[0]}]({up_id[0]}.md)']: fail.append(f'\\h u で index の up: {idx}')
    if f'[{up_id[0]}]({up_id[0]}.md)' not in idx[3:]: fail.append(f'\\h の本文のリンク: {idx}')
except Exception as e:
    fail.append(f'範囲選択・\\h: {e!r}')
print('\n'.join(fail) if fail else 'ok')
sys.exit(1 if fail else 0)
