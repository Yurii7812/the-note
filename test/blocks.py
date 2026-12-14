#!/usr/bin/env python3
"""形式 3（区切りと tag・2026-12-14）の試験: 読み方（parse_blocks）・自動のタイトル・グループの一覧・移し方・gs の検索"""
import importlib.machinery
import importlib.util
import os
import shutil
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
# 本物の vault（~/notes・~/.config/the-note）に絶対に届かないように、HOME を仮のフォルダにする
_HOME = tempfile.mkdtemp()
os.environ['HOME'] = _HOME
sys.path.insert(0, os.path.join(ROOT, 'bin'))
import thenote as tn  # noqa: E402


def load(name):
    loader = importlib.machinery.SourceFileLoader(name.replace('-', '_'), os.path.join(ROOT, 'bin', name))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


fail = []


def ok(cond, msg):
    if not cond:
        fail.append(msg)


def w(v, i, text):
    with open(os.path.join(v, i + '.md'), 'w', encoding='utf-8') as f:
        f.write(text)


def r(v, i):
    with open(os.path.join(v, i + '.md'), encoding='utf-8') as f:
        return f.read().split('\n')


# ---- 読み方: 大・小ブロックは別々に。- 文 は区切りでない。コードと YAML の中は数えない
L = '''---
created: x
---
# 題

---
tag: PKM/紙のPKM(紙の自由度)

文章A

-

文章B

-
tag: 勉強法(集中について)

文章C

-

文章D
- 箇条書き
```
---
-
```
---

-

'''.split('\n')
bl = tn.parse_blocks(L)
kinds = [b['kind'] for b in bl]
ok(kinds == ['head', 'big', 'small', 'small', 'small', 'big', 'small'], f'ブロックの数と種類: {kinds}')
unc = [tn.auto_title(tn.own_text(L, b)) for b in bl if tn.unclassified(L, b)]
ok(unc == ['文章B', '文章D 箇条書き'] or unc == ['文章B', '文章D'], f'未分類は 文章B と 文章D だけ（大の tag で小を隠さない・空の区切りは出さない）: {unc}')
ok(bl[1]['tags'] == [{'path': 'PKM/紙のPKM', 'title': '紙の自由度', 'line': 6}], f"tag の読み方: {bl[1]['tags']}")
ok(tn.parse_tag('勉強法') == {'path': '勉強法', 'title': ''}, 'タイトルの無い tag')

# ---- 自動のタイトル: URL は数えない・リンクは表示文字・40 文字まで・文字単位
t = tn.auto_title(['[紙のノート](20010101000000.md) について https://example.com/very/long/url ' + 'あ' * 60])
ok(t.startswith('紙のノート について') and 'http' not in t and len(t) <= 40, f'自動のタイトル: {t}')
ok(tn.auto_title(['<a id="b-123456"></a>', 'tag: x', 'from: [a](20010101000000.md)', '本文']) == '本文', 'ID・tag・from は数えない')

# ---- tag を足す・改名（重なりは知らせる）
lines = ['# 題', '', '---', '', '本文']
b = tn.block_info(lines, 4)
new, added = tn.add_tag(lines, b, 'G', 'T1')
new, added2 = tn.add_tag(new, tn.block_info(new, 5), 'G', 'T1')
ok(added and not added2 and new.count('tag: G(T1)') == 1, '完全に同じ tag は足さない')
new, _ = tn.add_tag(new, tn.block_info(new, 5), 'G', 'T2')
ren, dup = tn.rename_at(new, 5, [0, 1], 'X')
ok(ren.count('tag: G(X)') == 1 and dup == [1], f'一括改名で同じ tag ができる所は変えずに知らせる: {ren} {dup}')

with tempfile.TemporaryDirectory() as v:
    os.makedirs(os.path.join(v, '.the-note'))
    with open(os.path.join(v, '.the-note', 'format'), 'w') as f:
        f.write('3\n')
    w(v, 'index', '# index\n')
    w(v, '20010101000001', '---\ntype: group\n---\n# PKM\n🏷️ [index](index.md)\n')
    w(v, '20010101000002', '---\ntype: group\n---\n# 紙のPKM\n🏷️ [PKM](20010101000001.md)\n')
    w(v, '20010101000003', '---\ntype: group\n---\n# 勉強法\n🏷️ [index](index.md)\n')
    w(v, '20010101000010', '---\ncreated: x\n---\n# メモ\ntag: 勉強法\n\n---\ntag: PKM/紙のPKM(紙の自由度)\ntag: PKM/紙のPKM(分類するタイミング)\ntag: 勉強法(分類するタイミング)\n\n'
      '紙のノートでは分類を考えずに書ける。\n\n-\ntag: 料理(だし)\n\nだしの話。\n')
    # ---- 題の下の tag: パス は所属（up）として読む・書くと同じ形に戻る
    n = tn.Note(os.path.join(v, '20010101000010.md'))
    ok('20010101000003' in n.parents, f'題の下の tag: 勉強法 はノート全体の所属: {n.parents}')
    raw = r(v, '20010101000010')
    ok(tn.to_file(tn.to_internal(raw, tn.file_paths(v)), tn.file_paths(v)) == raw, '読んで書いても同じ')
    # ---- グループの一覧は tag から（同じグループに2つのタイトル・知らないグループは知らせるだけ）
    changed, unknown = tn.sync_groups(v)
    g = r(v, '20010101000002')
    ids = [l for l in r(v, '20010101000010') if l.startswith('<a id="b-')]
    bid = ids[0][7:-6] if ids else ''
    ok(f'[紙の自由度](20010101000010.md#{bid})' in g and f'[分類するタイミング](20010101000010.md#{bid})' in g,
       f'グループに2つのタイトル: {g}')
    ok(f'[分類するタイミング](20010101000010.md#{bid})' in r(v, '20010101000003'), '別のグループにも同じタイトルで')
    ok(unknown == [('20010101000010', '料理')], f'知らないグループは知らせるだけ: {unknown}')
    ok(not os.path.exists(os.path.join(v, '料理.md')) and len([f for f in os.listdir(v) if f.endswith('.md')]) == 5, 'グループを作らない')
    ok(r(v, '20010101000010')[r(v, '20010101000010').index('---', 3) + 1].startswith('<a id="b-'), 'tag の付いた区切りに ID が付く（区切りのすぐ下）')
    # 改名しても一覧が付いてくる・リンクは切れない
    lines = r(v, '20010101000010')
    k = lines.index('tag: PKM/紙のPKM(紙の自由度)')
    lines[k] = 'tag: PKM/紙のPKM(自由に書ける)'
    w(v, '20010101000010', '\n'.join(lines))
    tn.sync_groups(v)
    g = r(v, '20010101000002')
    ok(g.index(f'[自由に書ける](20010101000010.md#{bid})') < g.index(f'[分類するタイミング](20010101000010.md#{bid})'),
       f'改名は同じ場所で: {g}')
    ok(tn.find_anchor(r(v, '20010101000010'), bid) >= 0, 'ID でブロックが見つかる')
    # グループの名前を変えると tag のパスも変わる（前のパスを覚えておく）
    tn.retag_plan(v)
    g = r(v, '20010101000002')
    g[g.index('# 紙のPKM')] = '# 紙'
    w(v, '20010101000002', '\n'.join(g))
    plan = tn.retag_plan(v)
    new = plan.get('20010101000010', [])
    ok('tag: PKM/紙(自由に書ける)' in new and 'tag: PKM/紙(分類するタイミング)' in new and 'tag: 勉強法(分類するタイミング)' in new,
       f'グループの改名で tag のパスを合わせる: {new}')
    if new:
        tn.write_lines(os.path.join(v, '20010101000010.md'), new)
    ok(tn.retag_plan(v) == {}, '2回目は何も変えない')

    # ---- gs: どのタイトルでも探せる・ID やアンカーは出さない
    br = load('the-note-browse')
    notes = tn.load(v)
    for q, want in (('分類するタイミング', True), ('自由に書ける', True), ('b-', False)):
        rows = br.search7({'filter7': 'all', 'content': False}, q, notes)
        hit = [x for x in rows if x[1] == '20010101000010']
        ok(bool(hit) == want, f'gs {q}: {rows}')
    rows = br.search7({'filter7': 'all', 'content': True}, 'だし', notes)
    ok(any(x[1] == '20010101000010' for x in rows) and not any('<a id' in x[3] for x in rows), f'本文も探せる: {rows}')

# ---- 移し方（形式 2 → 3）: 本文とリンクを失わない・元に戻せる
with tempfile.TemporaryDirectory() as v:
    os.makedirs(os.path.join(v, '.the-note'))
    with open(os.path.join(v, '.the-note', 'format'), 'w') as f:
        f.write('2\n')
    w(v, 'index', '# index\n')
    w(v, '20010101000001', '---\ntype: group\n---\n# 日記\n🏷️ [index](index.md)\n')
    w(v, '20010101000002', '---\ntype: group\n---\n# 目的\n🏷️ [index](index.md)\n\nnote:\n[目的が消えた](20010101000010.md#m-aaaaaa)\n')
    w(v, '20010101000010', '---\ndiary: 2001-01-01\n---\n# 2001-01-01\n🏷️ [日記](20010101000001.md)\n\n'
      '<a id="m-aaaaaa" data-name="manual"></a>\n\n🔖 目的が消えた  \n🏷️ [目的](20010101000002.md)  \n↖ [まとめ](20010101000011.md)\n\n目的を持てと言われた。\n\n---\n\n'
      '<a id="m-bbbbbb"></a>\n\n🔖 二つ目  \n🏷️ [目的](20010101000002.md)\n\n二つ目の話。\n')
    w(v, '20010101000011', '# まとめ\n\n[目的が消えた](20010101000010.md#m-aaaaaa) を見る。\n')
    before = {f: open(os.path.join(v, f), encoding='utf-8').read() for f in os.listdir(v) if f.endswith('.md')}
    f3 = load('the-note-format3')
    sys.argv = ['x', '--vault', v, '--apply']
    import io
    import contextlib
    with contextlib.redirect_stdout(io.StringIO()):
        f3.main()
    d = r(v, '20010101000010')
    ok(d[3:6] == ['# 2001-01-01', 'tag: 日記', ''] and d[6:9] == ['-', '<a id="m-aaaaaa"></a>', 'tag: 目的(目的が消えた)'],
       f'印 → 小ブロック・ID はそのまま・題の下は tag: パス: {d}')
    k = d.index('---', 5)
    ok(d[k + 1:k + 3] == ['<a id="m-bbbbbb"></a>', 'tag: 目的(二つ目)'], f'--- の下の印 → その大ブロック: {d[k:]}')
    ok(not any(l.startswith(('🔖', '↖')) for l in d), '🔖 と ↖ は残らない')
    ok('目的を持てと言われた。' in d and '二つ目の話。' in d, '本文は残る')
    ok(tn.find_anchor(tn.read_note(os.path.join(v, '20010101000010.md')), 'm-aaaaaa') >= 0, '今あるリンク #m-… の行き先がある')
    g = r(v, '20010101000002')
    ok('[目的が消えた](20010101000010.md#m-aaaaaa)' in g and '[二つ目](20010101000010.md#m-bbbbbb)' in g, f'グループの一覧: {g}')
    bk = os.path.join(v, '.the-note-backups')
    back = os.path.join(bk, os.listdir(bk)[0])
    ok(all(open(os.path.join(back, f), encoding='utf-8').read() == t for f, t in before.items()), 'バックアップで元に戻せる')
    sys.argv = ['x', '--vault', v, '--apply']
    with contextlib.redirect_stdout(io.StringIO()) as out:
        f3.main()
    ok('何もしません' in out.getvalue(), '2回目は何もしない')

# ---- MCP: 同じ形で読む・印の道具は使わない（AI は tag を付けない）
with tempfile.TemporaryDirectory() as v:
    os.makedirs(os.path.join(v, '.the-note'))
    with open(os.path.join(v, '.the-note', 'format'), 'w') as f:
        f.write('3\n')
    w(v, 'index', '# index\n')
    w(v, '20010101000010', '# メモ\n\n---\ntag: 勉強法(集中)\n\n本文。\n\n-\n\n未分類。\n')
    os.environ['THE_NOTE_VAULT'] = v
    os.environ['THE_NOTE_MCP_APPENDS'] = os.path.join(v, '.appends.json')
    mcp = load('the-note-mcp')

    def call(name, args):
        return mcp.rpc({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': name, 'arguments': args}}, 'test')['result']
    call('read_manual', {})
    got = call('read_note', {'id': '20010101000010'})
    ok(not got.get('isError') and 'tag: 勉強法(集中)' in got['content'][0]['text'] and '未分類 1' in got['content'][0]['text'], f'MCP read_note: {got}')
    got = call('add_mark', {'id': '20010101000010', 'line': '本文。', 'mark': 'x'})
    ok(got.get('isError') and 'tag' in got['content'][0]['text'], f'MCP の印の道具は使わない: {got}')
    ok('<a id' not in r(v, '20010101000010') and '###' not in '\n'.join(r(v, '20010101000010')), 'MCP は何も書かない')

shutil.rmtree(_HOME, ignore_errors=True)
print('ok' if not fail else '\n'.join(fail))
sys.exit(1 if fail else 0)
