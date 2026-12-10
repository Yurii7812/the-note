#!/usr/bin/env python3
"""グループの整理（the-note-browse org）と、グループを選ぶ画面の一覧の試験"""
import os
import subprocess
import sys
import tempfile

B = os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(__file__))), 'bin', 'the-note-browse')
fail = []


def w(v, i, text):
    with open(os.path.join(v, i + '.md'), 'w', encoding='utf-8') as f:
        f.write(text)


def r(v, i):
    with open(os.path.join(v, i + '.md'), encoding='utf-8') as f:
        return f.read()


def org(v, *a):
    p = subprocess.run(['python3', '-I', B, 'org', v, *a], capture_output=True, text=True)
    return p.returncode, p.stdout


def listing(v, special, q, scope='index', self=''):
    st = tempfile.mktemp()
    subprocess.run(['python3', '-I', B, 'init', st, v, scope, '0', '0', '0', self, special], check=True)
    out = subprocess.run(['python3', '-I', B, 'list', st, q], capture_output=True, text=True).stdout
    os.unlink(st)
    return [l.split('\t') for l in out.splitlines()]


with tempfile.TemporaryDirectory() as v:
    G = lambda t, parent: f'---\ntype: group\n---\n# {t}\ngroup:\n[{parent[1]}]({parent[0]}.md)\n\ndown:\n'  # noqa: E731
    w(v, 'index', '# index\n\ndown:\n')
    w(v, '20260101000001', G('歴史', ('index', 'index')))
    w(v, '20260101000002', G('古代', ('20260101000001', '歴史')))
    w(v, '20260101000003', G('中世', ('index', 'index')))
    w(v, '20260101000004', '# ノートA\ngroup:\n[古代](20260101000002.md)\n\n本文\n')
    # 検索が空なら階層を全部（小グループは親の下）
    top = [x[1] for x in listing(v, 'grouporg', '')]
    if top != ['20260101000003', '20260101000001', '20260101000002']:
        fail.append(f'階層を全部出す（新しい順・小グループはその下）: {top}')
    # 中へ入ると小グループ
    sub = [x[1] for x in listing(v, 'grouporg', '', scope='20260101000001')]
    if sub != ['20260101000002']:
        fail.append(f'中へ: {sub}')
    # 検索すると、親の名前でも小グループが出る。新しく作る行が先頭
    found = listing(v, 'groupadd', '歴')
    ids = [x[1] for x in found]
    if found[0][0] != 'new' or '20260101000002' not in ids:
        fail.append(f'検索: {found}')
    # 選ぶ → 移す先を選ぶ画面: 選んだもの自身と、その中は出ない。先頭は「一番上」
    st = tempfile.mktemp()
    subprocess.run(['python3', '-I', B, 'init', st, v, 'index', '0', '0', '0', '', 'grouporg'], check=True)
    run = lambda *a: subprocess.run(['python3', '-I', B, *a], capture_output=True, text=True).stdout  # noqa: E731
    run('act', st, 'toggle', '20260101000001')
    if '✔' not in run('list', st, ''):
        fail.append('選ぶと ✔ が付く')
    run('act', st, 'opstart', 'move', '')
    pick = [l.split('\t') for l in run('list', st, '').splitlines()]
    pids = [x[1] for x in pick]
    if pids[0] != 'index' or '20260101000001' in pids or '20260101000002' in pids:
        fail.append(f'移す先の一覧: {pids}')
    named = [l.split('\t')[0] for l in run('list', st, '新規X').splitlines()]
    if named[0] != 'new':
        fail.append(f'移す先でも ＋ が先頭: {named}')
    if run('key', st, 'enter', 'group', '20260101000003', '') != 'accept\n':
        fail.append('Enter で決める')
    import json
    res = json.load(open(st))['result']
    if res != {'op': 'move', 'ids': ['20260101000001'], 'target': '20260101000003'}:
        fail.append(f'結果: {res}')
    if 'clear-query+reload' not in run('key', st, 'esc'):
        fail.append('Esc で選ぶ画面へ戻る')
    if run('key', st, 'esc') != 'abort\n':
        fail.append('戻ったあとの Esc は閉じる')
    os.unlink(st)
    # 移す
    code, out = org(v, 'move', '20260101000003', '20260101000001')
    if code or '20260101000003' not in r(v, '20260101000001') or '[歴史](20260101000001.md)' not in r(v, '20260101000003'):
        fail.append(f'移す: {out}')
    # 自分の中へは移せない
    code, out = org(v, 'move', '20260101000001', '20260101000002')
    if not code:
        fail.append('自分の中へ移せてしまった')
    # 新しいグループにまとめる
    code, out = org(v, 'make', '20260101000002,20260101000003', '世界', 'index')
    new = out.splitlines()[0] if out else ''
    if code or not new.isdigit() or '20260101000002' not in r(v, new) or '[世界](' + new + '.md)' not in r(v, '20260101000002'):
        fail.append(f'まとめる: {out}')
    # 統合（子が移り、元は消える）
    code, out = org(v, 'merge', '20260101000003', '20260101000002')
    if code or os.path.exists(os.path.join(v, '20260101000003.md')):
        fail.append(f'統合: {out}')
    # 改名
    code, out = org(v, 'rename', '20260101000002', '大昔')
    if code or '# 大昔' not in r(v, '20260101000002') or '[大昔](20260101000002.md)' not in r(v, '20260101000004') + r(v, new):
        fail.append(f'改名: {out} {r(v, new)}')
    # 解体（子は親へ）
    code, out = org(v, 'dissolve', '20260101000002')
    if code or '[ノートA]' not in r(v, new) or os.path.exists(os.path.join(v, '20260101000002.md')):
        fail.append(f'解体: {out} {r(v, new)}')
    if not os.path.isdir(os.path.join(v, '.the-note-backups')):
        fail.append('バックアップがない')

print('ok' if not fail else '\n'.join(fail))
sys.exit(0 if not fail else 1)
