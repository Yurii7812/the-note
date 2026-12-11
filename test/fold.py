"""リンク先を行から外す（畳む）しくみを、端末の本物の Vim で確かめる。
使い方: python3 test/fold.py 仮のノートのフォルダ"""
import os, pty, sys, time, select, fcntl, termios, struct, json

notes = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A, B = '20001231235950', '20001231235951'
open(f'{notes}/{B}.md', 'w', encoding='utf-8').write('# 長い題のノート\n\n### 印の名前\n\n本文\n')
long = 'ああああああああああああ [長い題のノート](%s.md#印の名前) おわり' % B
open(f'{notes}/{A}.md', 'w', encoding='utf-8').write(
    '# 甲\n\n%s\n\n二行目\n\n三行目\n' % long)
dump = os.path.join(notes, '..', 'fold-dump.json')

pid, fd = pty.fork()
if pid == 0:
    os.environ.update(TERM='xterm', NOTES=notes)
    os.execvp('vim', ['vim', '-Nu', 'NONE', '-i', 'NONE', '-n',
                      '--cmd', f'set rtp^={root}',
                      '--cmd', f'let g:the_note_dir = "{notes}"',
                      '-c', 'runtime plugin/the_note.vim',
                      '-c', f'edit {notes}/{A}.md'])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 20, 50, 0, 0))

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

def state():
    if os.path.exists(dump): os.remove(dump)
    keys(':call writefile([json_encode({"lines": the_note#lines(), "raw": getline(1, "$"), '
         '"rows": screenpos(win_getid(), 4, 1).row - screenpos(win_getid(), 3, 1).row})], '
         + json.dumps(dump) + ')\r', 0.8)
    return json.load(open(dump, encoding='utf-8'))

def file():
    return open(f'{notes}/{A}.md', encoding='utf-8').read().split('\n')

ESC, CR = '\x1b', '\r'
fail = []
drain(1.5)
s = state()
link = '[長い題のノート](%s.md#印の名前)' % B
if s['raw'][2] != 'ああああああああああああ 長い題のノート おわり':
    fail.append('行にリンク先が残っている: %r' % s['raw'][2])
if s['lines'][2] != long:
    fail.append('元の形に戻せない: %r' % s['lines'][2])
if s['rows'] != 1:
    fail.append('リンク先の分だけ折り返している（%s 行）' % s['rows'])
# yy p で、リンクごと写す
keys('3Gyyjp', 0.8)
keys(':w' + CR, 0.8)
if file().count(long) != 2:
    fail.append('yy p でリンク先が消えた: %r' % file())
s = state()
if s['raw'][4] != s['raw'][2]:
    fail.append('貼ったリンクが畳まれない: %r' % s['raw'][4])
# dd して一番下に p
keys('5GddGp', 0.8)
keys(':w' + CR, 0.8)
if file().count(long) != 2 or file()[-2] != long:
    fail.append('dd p でリンク先が消えた: %r' % file())
# リンクの文字だけ（yiW）写す
keys('3G0f長yiWGo' + ESC + 'p', 0.8)
keys(':w' + CR, 0.8)
if file()[-2] != link:
    fail.append('yiW p でリンク先が消えた: %r' % file()[-3:])
# 手で打ったリンクも畳まれる
keys('o手で[乙](%s.md)を打つ' % B + ESC, 1.0)
s = state()
if s['raw'][-1] != '手で乙を打つ' or s['lines'][-1] != '手で[乙](%s.md)を打つ' % B:
    fail.append('打ったリンクが畳まれない: %r / %r' % (s['raw'][-1], s['lines'][-1]))
# 元に戻す（u）: 打つ前に戻り、リンク先は残る
keys('u', 0.8)
s = state()
if any('手で' in l for l in s['raw']) or s['lines'][2] != long:
    fail.append('u で元に戻らない: %r' % s['lines'])
keys(':w' + CR, 0.8)
if any('手で' in l for l in file()):
    fail.append('u のあとの保存に残っている: %r' % file())
# 文字を書き足しても、リンクの行き先はそのまま
keys('3G0fおiまだ' + ESC, 0.8)
keys(':w' + CR, 0.8)
if 'ああああああああああああ [長い題のノート](%s.md#印の名前) まだおわり' % B not in file():
    fail.append('リンクのそばに書き足すと壊れる: %r' % file())
# Tab で最初のリンク → Enter で開く
keys('gg\t' + CR, 1.0)
keys(':call writefile([expand("%:t:r")], ' + json.dumps(dump) + ')' + CR, 0.6)
if open(dump, encoding='utf-8').read().strip() != B:
    fail.append('Tab → Enter で開けない')
# 畳んだリンクのある行で、別の文字を選んで gn（子ノートにしてリンク）
keys(':e %s/%s.md' % (notes, A) + CR, 1.0)
keys('3G0fまvlgn', 2.0)
keys(':w' + CR, 0.8)
import re
if not any(re.fullmatch(r'ああああああああああああ \[長い題のノート\]\(%s\.md#印の名前\) \[まだ\]\(\d{14}\.md\)おわり' % B, l) for l in file()):
    fail.append('選んだ文字のリンクで、そばのリンクが壊れる: %r' % file())
keys(':qa!' + CR, 1)
print('ok' if not fail else '\n'.join(fail))
