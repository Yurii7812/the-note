"""入力し続けても、書いている所が動いたり消えたりしないかを、端末の本物の Vim で確かめる。
自動保存の待ち時間を短くして、手を止めながら打つ（そのたびに入力中の保存が走る）。
使い方: python3 test/typing.py 仮のノートのフォルダ"""
import os, pty, sys, time, select, json, fcntl, termios, struct

notes = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A, B = '20001231235950', '20001231235951'
open(f'{notes}/{B}.md', 'w', encoding='utf-8').write('# 乙\n\n### 印\n\n本文\n')
open(f'{notes}/{A}.md', 'w', encoding='utf-8').write('# 甲\n\n最初の文\n')
dump = os.path.join(notes, '..', 'typing-dump.json')

pid, fd = pty.fork()
if pid == 0:
    os.environ.update(TERM='xterm')
    os.execvp('vim', ['vim', '-Nu', 'NONE', '-i', 'NONE', '-n',
                      '--cmd', f'set rtp^={root}',
                      '--cmd', f'let g:the_note_dir = "{notes}"',
                      '--cmd', 'let g:the_note_autosave_delay = 200',
                      '-c', 'runtime plugin/the_note.vim',
                      '-c', f'edit {notes}/{A}.md'])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 30, 80, 0, 0))

def drain(t=0.4):
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try: os.read(fd, 65536)
            except OSError: return

def keys(s, wait=0.1):
    for ch in s:
        os.write(fd, ch.encode())
        time.sleep(0.03)
    drain(wait)

def file():
    return open(f'{notes}/{A}.md', encoding='utf-8').read().split('\n')

def buf():
    if os.path.exists(dump): os.remove(dump)
    keys(':call writefile([json_encode(the_note#lines())], ' + json.dumps(dump) + ')\r', 0.6)
    return json.load(open(dump, encoding='utf-8'))

ESC, CR = '\x1b', '\r'
fail = []
drain(1.5)
# 入力のまま、手を止めながら打つ（止めるたびに保存が走る）
typed = ['今日は眠い', '---', '### 新しい話', '新しい話の本文 [乙](%s.md#印) のこと' % B, '最後の行']
keys('Go')
for i, t in enumerate(typed):
    for part in (t[:3], t[3:]):
        keys(part, 0.6)          # 途中で止める（保存が走る）
    if i + 1 < len(typed):
        keys(CR, 0.6)            # 改行してまた止める
mid = file()
want = ['# 甲', '', '最初の文'] + typed
if [l for l in mid if l != ''] != [l for l in want if l != '']:
    fail.append('入力中の保存で、書いたものが変わった: %r' % mid)
keys(ESC, 1.2)
b = buf()
f = file()
if f[:len(b)] != b:
    fail.append('Esc のあと、ファイルとバッファが違う: %r / %r' % (f, b))
for t in typed:
    if t != '---' and t not in b and not (t.startswith('###') and t in b):
        fail.append('打った行が無い: %r %r' % (t, b))
k = b.index('### 新しい話') if '### 新しい話' in b else -1
if k < 0 or b[k - 2:k] != ['---', '']:
    fail.append('Esc のあと、名前の上に --- と空行が無い: %r' % b)
if b.count('---') != 1:
    fail.append('--- が増えた: %r' % b)
# 続けて打っても、前の行に混ざらない
keys('o続きの行', 0.6)
keys(ESC, 1.0)
b = buf()
if b[-1] != '続きの行' or '最後の行' not in b:
    fail.append('Esc のあとに続けて打った行がずれた: %r' % b)
keys(':qa!' + CR, 1)
print('ok' if not fail else '\n'.join(fail))
