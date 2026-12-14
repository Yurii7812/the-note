"""the-note のノートを読む・書くための核（the-note-ai と the-note-mcp が使う）"""
import datetime
import hashlib
import os
import re
import sys

LINK = re.compile(r'\[([^\]]*)\]\((\d{14}|index)\.md(?:#([^)]*))?\)')
TASK_BOX = re.compile(r'^\s*[-*+]\s+\[([ xX])\]\s+')


def member_link(line):
    return LINK.fullmatch(re.sub(r'^\s*[-*+]\s+(?:\[[ xX]\]\s+)?', '', line.strip()))


HEAD = re.compile(r'^(context|from|group|up|parent|refparent|refgroup|backlinks):\s*$')
HEAD_G = re.compile(r'^(context|from|up|parent|refparent|refgroup|backlinks):\s*$')      # グループの group: は子の一覧
TAIL = re.compile(r'^(down|group|note):\s*$')
MARK = re.compile(r'^###\s+(\S.*?)\s*$')


META = re.compile(r'^(context|from|up|parent|refparent|refgroup|group|down|backlinks):\s*$')


def in_meta(lines, k):
    """k 行目が印（### 語）のすぐ下の関係のかたまりの中か"""
    i = k - 1
    while i >= 0 and lines[i].strip():
        if MARK.match(lines[i]):
            return True
        if not META.match(lines[i]) and not lines[i].lstrip().startswith('['):
            return False
        i -= 1
    return False


def meta_end(lines, i):
    """印の行 i のすぐ下のかたまりの最後の行（無ければ i）"""
    j = i + 1
    if j >= len(lines) or not META.match(lines[j]):
        return i
    while j + 1 < len(lines) and (META.match(lines[j + 1]) or (lines[j + 1].lstrip().startswith('[') and LINK.search(lines[j + 1]))):
        j += 1
    return j


def strip_meta(lines):
    out, i = [], 0
    while i < len(lines):
        out.append(lines[i])
        i = (meta_end(lines, i) if MARK.match(lines[i]) else i) + 1
    return out


def mark_meta(lines, i):
    """印の行 i の下の関係 {'from': [ID], 'group': [...], 'down': [...], 'backlinks': [...]}"""
    out, cur = {}, None
    for l in lines[i + 1:meta_end(lines, i) + 1]:
        m = META.match(l)
        if m:
            cur = m.group(1)
        elif cur:
            out.setdefault(cur, []).extend(x.group(2) for x in LINK.finditer(l))
    return out


def yaml_len(lines):
    if lines and lines[0] == '---':
        for i in range(1, min(len(lines), 30)):
            if lines[i] == '---':
                return i + 1
    return 0


def is_group_lines(lines):
    n = yaml_len(lines)
    if n and any(l.strip() == 'type: group' for l in lines[1:n - 1]):
        return True
    first = next((i for i in range(n, len(lines)) if lines[i].strip()), n)
    head = first + 1
    while head < len(lines) and not lines[head].strip():
        head += 1
    return (first < len(lines) and lines[first] == '# index') or (
        head < len(lines) and re.fullmatch(r'parent:\s*', lines[head]) is not None)


def head_range(lines):
    """親の見出しのかたまり [最初の行, 最後の行]（無ければ None）。バックリンクもここに入る"""
    pat = HEAD_G if is_group_lines(lines) else HEAD
    i = yaml_len(lines)
    while i < len(lines):
        if pat.match(lines[i]):
            j = i
            tail = r'^(down|group|note):\s*$' if is_group_lines(lines) else r'^(down|note):\s*$'
            while j + 1 < len(lines) and lines[j + 1].strip() and not re.match(tail, lines[j + 1]):
                j += 1
            return i, j
        if lines[i].strip() and not lines[i].startswith('# '):
            return None
        i += 1
    return None


def _back_at(lines):
    """旧形（ファイルの最後）の backlinks:。見出しの中のものは数えない"""
    r = head_range(lines)
    backs = [k for k, l in enumerate(lines) if l == 'backlinks:' and not in_meta(lines, k)
             and not (r and r[0] <= k <= r[1])]
    return backs[-1] if backs else len(lines)


def _down_at(lines, b):
    """子の一覧（down: / group: / note:）の最初の行。見出しの中・印の中は数えない"""
    r = head_range(lines)
    start = r[1] + 1 if r else yaml_len(lines)
    for k in range(start, b):
        if TAIL.match(lines[k]) and not in_meta(lines, k):
            return k
    return None


def tail_start(lines):
    """プログラムが書く所（down: と backlinks:）の始まり。無ければ len"""
    b = _back_at(lines)
    d = _down_at(lines, b)
    return b if d is None else d


def down_lines(lines):
    """子の一覧（グループの group: と note: の中身。見出しは含めない）"""
    b = _back_at(lines)
    d = _down_at(lines, b)
    return [] if d is None else [l for l in lines[d:b] if not TAIL.match(l)]


def back_lines(lines):
    b = _back_at(lines)
    return lines[b + 1:] if b < len(lines) else []


# 新しい形の印（中の形）: ### m-8f392c 表示名（自動の名前）/ ### m-8f392c* 表示名（自分で付けた名前）
MARK_KEY = re.compile(r'^(m-[0-9a-z]+)(\*?)(?:\s+(.*?))?\s*$')


def mark_label(t):
    """A heading consisting of one internal link is named by its visible label."""
    k = MARK_KEY.match(t.strip())
    if k:
        return k.group(3) or k.group(1)
    m = LINK.fullmatch(t.strip())
    return m.group(1) if m else t


# 印へのリンクの # のあとは、Markdown ビューアと同じ形（スラッグ）にする: 小文字・記号なし・空白は -
_PUNCT = re.compile('[\\x00-\\x1f\\x21-\\x2c\\x2e\\x2f\\x3a-\\x40\\x5b-\\x5e\\x60\\x7b-\\x7f'
                    '\\u00a1-\\u00a9\\u00ab-\\u00b4\\u00b6-\\u00b9\\u00bb-\\u00bf\\u2000-\\u206f'
                    '\\u3000-\\u3004\\u3008-\\u3020\\u3030\\u30fb\\uff01-\\uff0f\\uff1a-\\uff20'
                    '\\uff3b-\\uff40\\uff5b-\\uff65]')


def slug(t):
    return _PUNCT.sub('', t.replace('%20', ' ').lower()).replace(' ', '-')


def anchor(t):
    """印へのリンクの # のあと（スラッグ。表示名は元の文字のまま。新しい形の印は ID）"""
    k = MARK_KEY.match(t.strip())
    return k.group(1) if k else slug(mark_label(t))


def anchor_key(a):
    """くらべるとき用。古い形（記号あり・%20）のリンクも同じ印を指す"""
    k = MARK_KEY.match((a or '').strip())
    return k.group(1) if k else slug(mark_label(a or ''))


# ---------------------------------------------------------------- 保存の形（2026-12-14）
# プログラムの中は今までの形（### 印・up: などの見出し）のまま。ファイルとの読み書きの所だけで新しい形に変える。
#   印:   ### m-8f392c            ⇔  <a id="m-8f392c"></a> / 空行 / 🔖
#   関係: up: と [G](g.md) の行  ⇔  🏷️ [G](g.md)（題のすぐ下と、🔖 のすぐ下だけ）
#   普通の見出し ### 語 は、中では ###<U+200B> 語（印と見分ける。ファイルでは ### 語 のまま）
# vault の .the-note/format が 2 のときだけ変える（移行前の vault はそのまま）。

ICONS = [('refparent', '⏫🔗'), ('refgroup', '📁🔗'), ('parent', '⏫'), ('group', '📁'),
         ('up', '🏷️'), ('backlinks', '↖'), ('from', '↳'), ('context', '↳')]
ICON_OF = {k: v for k, v in ICONS if k != 'context'}
ICON_OF['context'] = '↳'
_ICON_RE = re.compile(r'^(⏫🔗|📁🔗|⏫|📁|🏷\ufe0f?|tag:|↖|↳)[ \t]+(.*?)\s*$')
_NAME_OF = {'⏫🔗': 'refparent', '📁🔗': 'refgroup', '⏫': 'parent', '📁': 'group', '🏷️': 'up', '🏷': 'up',
            'tag:': 'up', '↖': 'backlinks', '↳': 'from'}
ANCHOR_RE = re.compile(r'^<a id="(m-[0-9a-z]+)"( data-name="manual")?></a>\s*$')
BOOK_RE = re.compile(r'^🔖(?:[ \t]+(.*?))?\s*$')
MARK_ID = re.compile(r'^m-[0-9a-z]+$')
ZW = '\u200b'
BOOKMARK = '🔖'


def vault_format(v):
    try:
        with open(os.path.join(v, '.the-note', 'format'), encoding='utf-8') as f:
            return int(f.read().strip() or 1)
    except (OSError, ValueError):
        return 1


def _icon_line(line):
    m = _ICON_RE.match(line)
    if not m or not LINK.search(m.group(2)):
        return None
    return _NAME_OF[m.group(1)], m.group(2)


def _icon_block(lines, i, out):
    """i から続くアイコンの行を、見出しの形にして out に足す。次の行の番号を返す"""
    cur = None
    while i < len(lines):
        r = _icon_line(lines[i])
        if not r:
            break
        if r[0] != cur:
            out.append(r[0] + ':')
            cur = r[0]
        out.append(r[1])
        i += 1
    return i


def _title_tags(lines, i, out, paths):
    """形式 3: 題のすぐ下の tag: パス（ノート全体の所属）→ up: [G](g.md)。次の行の番号"""
    got = []
    while i < len(lines):
        m = TAG_LINE.match(lines[i])
        if not m:
            break
        t = parse_tag(m.group(1))
        if t.get('gid'):
            got.append(f"[{t['label']}]({t['gid']}.md)")
        else:
            gid = 'index' if t['path'] == 'index' else resolve_path(t['path'], (paths or {}).get('rev', {}))
            if not gid:
                break
            got.append(f"[{t['path'].rsplit('/', 1)[-1]}]({gid}.md)")
        i += 1
    if got:
        out.append('up:')
        out.extend(got)
    return i


def to_internal(lines, paths=None):
    """ファイルの行 → 中の形（paths があれば形式 3: 題の下の tag: パス も読む）"""
    out, i, code = [], 0, False
    y = yaml_len(lines)
    out.extend(lines[:y])
    i = y
    title_done = False
    group = is_group_lines(lines)
    while i < len(lines):
        l = lines[i]
        if l.lstrip().startswith('```'):
            code = not code
        if code:
            out.append(l)
            i += 1
            continue
        if not title_done and l.startswith('# '):
            title_done = True
            out.append(l)
            if paths is not None:
                i = _title_tags(lines, i + 1, out, paths)
            else:
                i += 1
            k = len(out)
            i = _icon_block(lines, i, out)
            if out[k:k + 1] == ['up:'] and 'up:' in out[:k]:
                # tag: と 🏷️ が両方あれば一つの up: に
                del out[k]
            if group and k == len(out):
                # 見出しの形（backlinks: と リンクの行）のまま書かれたかたまりは、そのまま
                while i < len(lines) and lines[i].strip() and (re.match(r'^\w+:\s*$', lines[i]) or LINK.fullmatch(lines[i].strip())):
                    out.append(lines[i])
                    i += 1
            if group and i + 1 < len(lines) and not lines[i].strip() \
                    and (TAG_LINE.match(lines[i + 1]) or lines[i + 1].startswith('🏷')):
                # 古いグループ: 関係の行と 🏷️（親）の間に空行がある → 一つにまとめる
                extra = []
                j = _title_tags(lines, i + 1, extra, paths) if paths is not None else i + 1
                j = _icon_block(lines, j, extra)
                links = [x for x in extra if x != 'up:']
                if links and extra.count('up:') and all(x == 'up:' or LINK.search(x) for x in extra):
                    if 'up:' in out[k - 1:] or 'up:' in out[:k]:
                        at = out.index('up:') + 1
                        while at < len(out) and LINK.search(out[at]):
                            at += 1
                        out[at:at] = links
                    else:
                        out[k:k] = ['up:'] + links
                    i = j
            continue
        m = ANCHOR_RE.match(l)
        if m:
            j = i + 1
            if j < len(lines) and not lines[j].strip():
                j += 1
            b = BOOK_RE.match(lines[j]) if j < len(lines) else None
            if b:
                out.append('### ' + m.group(1) + ('*' if m.group(2) else '') + (' ' + b.group(1) if b.group(1) else ''))
                i = _icon_block(lines, j + 1, out)
                continue
        if re.match(r'^###[ \t]', l):
            l = '###' + ZW + l[3:]
        out.append(l)
        i += 1
    return out


def _flush_meta(block):
    """見出しの形のかたまり → アイコンの行（行末の空白2つで Markdown でも改行）。知らない見出しはそのまま"""
    out, cur = [], None
    for l in block:
        m = re.match(r'^(\w+):\s*$', l)
        if m:
            cur = m.group(1)
            if cur not in ICON_OF:
                out.append(l)
            continue
        out.append(ICON_OF[cur] + ' ' + l.strip() if cur in ICON_OF else l)
    return out


def _meta_block(lines, i, pat):
    """i から続く関係の見出しのかたまり（見出しとリンクの行）の終わり（次の行）"""
    j = i
    if j >= len(lines) or not pat.match(lines[j]):
        return i
    while j < len(lines) and lines[j].strip() and (pat.match(lines[j]) or LINK.search(lines[j])):
        j += 1
    return j


def _hard_breaks(block):
    return [l + '  ' for l in block[:-1]] + block[-1:]


def _flush_title(block, paths):
    """形式 3: 題の下の up: の行は tag: パス に（パスが無いグループは tag: [G](g.md)）。ほかはアイコン"""
    up, rest, cur = [], [], None
    for l in block:
        m = re.match(r'^(\w+):\s*$', l)
        if m:
            cur = m.group(1)
            if cur != 'up':
                rest.append(l)
            continue
        if cur == 'up':
            for x in LINK.finditer(l):
                p = 'index' if x.group(2) == 'index' else paths.get('fwd', {}).get(x.group(2))
                up.append(tag_text(p) if p else f'tag: {x.group(0)}')
        else:
            rest.append(l)
    return up + _flush_meta(rest)


def to_file(lines, paths=None):
    """中の形 → ファイルの行（paths があれば形式 3）"""
    out, i, code = [], 0, False
    y = yaml_len(lines)
    out.extend(lines[:y])
    i = y
    group = is_group_lines(lines)
    title_done = False
    while i < len(lines):
        l = lines[i]
        if l.lstrip().startswith('```'):
            code = not code
        if code:
            out.append(l)
            i += 1
            continue
        if not title_done and l.startswith('# '):
            title_done = True
            out.append(l)
            j = _meta_block(lines, i + 1, HEAD_G if group else HEAD)
            if paths is not None:
                out.extend(_hard_breaks(_flush_title(lines[i + 1:j], paths)))
            else:
                out.extend(_hard_breaks(_flush_meta(lines[i + 1:j])))
            i = j
            continue
        m = MARK.match(l)
        k = MARK_KEY.match(m.group(1)) if m else None
        if k:
            j = _meta_block(lines, i + 1, META)
            out += ['<a id="' + k.group(1) + '"' + (' data-name="manual"' if k.group(2) else '') + '></a>', '']
            out.extend(_hard_breaks([BOOKMARK + (' ' + k.group(3) if k.group(3) else '')] + _flush_meta(lines[i + 1:j])))
            i = j
            continue
        out.append(l.replace('###' + ZW, '###', 1) if l.startswith('###' + ZW) else l)
        i += 1
    return out


def new_mark_id(lines, seed=''):
    """新しい印の ID（ノートの中で重ならない）"""
    import random
    used = '\n'.join(lines)
    h = hashlib.sha256((seed + str(random.random())).encode()).hexdigest()
    for k in range(0, 50):
        mid = 'm-' + h[k:k + 6]
        if mid not in used:
            return mid
    return 'm-' + h[:10]


def mark_line(lines, name, path):
    """差し込む印の行。新しい形の vault では ID の印（名前は自分で付けた名前）"""
    if vault_format(os.path.dirname(path)) >= 2:
        return '### ' + new_mark_id(lines, name) + ('* ' + name if name else '')
    return '### ' + name


def rename_mark_line(line, name):
    """印の行の名前だけを変える（新しい形なら ID はそのまま・自分で付けた名前になる）"""
    m = MARK.match(line)
    k = MARK_KEY.match(m.group(1)) if m else None
    return '### ' + k.group(1) + '* ' + name if k else '### ' + name


_PATHS_CACHE = {}


def file_paths(v):
    """形式 3 の読み書き用: {'fwd': グループ ID → パス, 'rev': パス → ID}（ファイルの更新時刻で覚える）"""
    try:
        names = sorted(f for f in os.listdir(v) if re.fullmatch(r'(\d{14}|index)\.md', f))
        key = tuple((f, os.stat(os.path.join(v, f)).st_mtime_ns) for f in names)
    except OSError:
        return {'fwd': {}, 'rev': {}}
    hit = _PATHS_CACHE.get(v)
    if hit and hit[0] == key:
        return hit[1]
    raws = {}
    for f in names:
        with open(os.path.join(v, f), encoding='utf-8') as fh:
            raw = fh.read().split('\n')
        if f == 'index.md' or is_group_lines(raw):
            raws[f[:-3]] = raw
    # グループの題の下の「tag: 親のパス」は、パスが分かってから読む（2回: 1回目は最後の名前が一つだけのものを）
    titles = {}
    for i, raw in raws.items():
        t = next((l[2:].strip() for l in raw if l.startswith('# ')), '')
        titles.setdefault(t, []).append(i)
    rev = {'index': 'index'}
    fwd = {}
    for _ in range(3):
        notes = {}
        for i, raw in raws.items():
            lines = list(raw)
            for k, l in enumerate(lines):
                m = TAG_LINE.match(l)
                if not m or LINK.search(l):
                    continue
                path = parse_tag(m.group(1))['path']
                gid = rev.get(path)
                if not gid:
                    c = titles.get(path.rsplit('/', 1)[-1], [])
                    gid = c[0] if len(c) == 1 else None
                if gid:
                    lines[k] = f'tag: [{path.rsplit("/", 1)[-1]}]({gid}.md)'
            notes[i] = Note(os.path.join(v, i + '.md'), to_internal(lines))
        new = group_paths(notes)
        if new == fwd:
            break
        fwd = new
        rev = {'index': 'index', **{p: i for i, p in fwd.items()}}
    res = {'fwd': fwd, 'rev': {p: i for i, p in fwd.items()}}
    _PATHS_CACHE[v] = (key, res)
    return res


def read_note(path, fmt=None):
    with open(path, encoding='utf-8') as f:
        lines = f.read().split('\n')
    v = os.path.dirname(path)
    if fmt is None:
        fmt = vault_format(v)
    if fmt >= 3:
        return to_internal(lines, file_paths(v))
    return to_internal(lines) if fmt >= 2 else lines


def vault():
    if '--vault' in sys.argv:
        i = sys.argv.index('--vault')
        d = sys.argv[i + 1]
        del sys.argv[i:i + 2]
        return os.path.expanduser(d)
    try:
        with open(os.path.expanduser('~/.config/the-note/vaults'), encoding='utf-8') as f:
            first = f.readline().strip()
            if first:
                return os.path.expanduser(first)
    except OSError:
        pass
    return os.path.expanduser('~/notes')


class Note:
    def __init__(self, path, lines=None):
        self.path = path
        self.id = os.path.basename(path)[:-3]
        self.lines = read_note(path) if lines is None else lines
        self.yaml = {}
        self.ylen = 0
        if self.lines and self.lines[0] == '---':
            for i in range(1, min(len(self.lines), 40)):
                if self.lines[i] == '---':
                    self.ylen = i + 1
                    break
                k, _, v = self.lines[i].partition(':')
                self.yaml[k.strip()] = v.strip()
        rest = self.lines[self.ylen:]
        self.title = next((l[2:].strip() for l in rest if l.startswith('# ')), '') or self.id
        # 親の見出し
        self.parents = []
        self.anchors = {}
        self.head = (0, 0)
        self.back_at = None
        self.sections = {}
        r = head_range(self.lines)
        if r:
            start, end = r
            self.head = (start, end + 1)
            section = ''
            for k, line in enumerate(self.lines[start:end + 1]):
                if HEAD.fullmatch(line):
                    section = line.strip()[:-1]
                    self.sections.setdefault(section, [])
                    if section == 'backlinks':
                        self.back_at = k
                else:
                    self.sections.setdefault(section, []).extend(LINK.finditer(line))
            parent_sections = ('context', 'from', 'group', 'up', 'parent')
            if self.is_group and 'parent' in self.sections:
                parent_sections = ('parent',)
            links = [m for name, entries in self.sections.items() if name in parent_sections for m in entries]
            self.parents = [m.group(2) for m in links]
            self.anchors = {m.group(2): (m.group(1), m.group(3)) for m in links if m.group(3)}
        # 本文（YAML・題・親・down を除く）
        end = tail_start(self.lines)
        self.body = strip_meta([l for k, l in enumerate(self.lines[:end])
                                if k >= self.ylen and not (self.head[0] <= k < self.head[1])
                                and not (k < (self.head[0] or end) and l.startswith('# '))])
        while self.body and not self.body[-1].strip():
            self.body.pop()
        while self.body and not self.body[0].strip():
            self.body.pop(0)

    @property
    def is_group(self):
        return self.id == 'index' or is_group_lines(self.lines)

    @property
    def is_ai(self):
        return 'ai' in self.yaml or self.title.endswith(' AI') or self.title == 'AI向けマニュアル'

    def hash(self):
        return hashlib.sha1('\n'.join(self.body).encode()).hexdigest()[:12]

    def new_part(self):
        """まだ処理していない本文。(行の一覧, 説明)"""
        if 'ai_done' not in self.yaml:
            return self.body, 'まだ一度も処理していない'
        if self.yaml.get('ai_hash') == self.hash():
            return [], ''
        until = self.yaml.get('ai_until', '')
        idx = [k for k, l in enumerate(self.body) if l.strip() == until] if until else []
        if idx:
            new = self.body[idx[-1] + 1:]
            while new and not new[0].strip():
                new.pop(0)
            if new:
                return new, f'「{until[:20]}」より下に書き足された'
        return self.body, '処理のあとに途中が書き換えられた（全体を見直す）'

    def set_yaml(self, updates):
        y = dict(self.yaml)
        y.update(updates)
        block = ['---'] + [f'{k}: {v}' for k, v in y.items()] + ['---']
        lines = block + self.lines[self.ylen:]
        write_lines(self.path, lines)


def load(v):
    return {n.id: n for n in (Note(os.path.join(v, f)) for f in sorted(os.listdir(v))
                              if re.fullmatch(r'(\d{14}|index)\.md', f))}


def status(notes):
    todo, orphans = [], []
    for n in notes.values():
        if n.id != 'index' and n.title != 'AI向けマニュアル' and not n.parents:
            orphans.append(n)
        if n.is_group or n.is_ai or not n.body:
            continue
        new, why = n.new_part()
        if new:
            todo.append((n, len(new), why))
    print(f'処理が要るもの: {len(todo)}')
    for n, k, why in todo:
        print(f'  {n.id}  {n.title}  … {why}（{k} 行）')
    print(f'未所属: {len(orphans)}')
    for n in orphans:
        print(f'  {n.id}  {n.title}  … {(n.body[0][:30] if n.body else "（本文なし）")}')
    if not todo and not orphans:
        print('全部処理済み')



# ---------------------------------------------------------------- ブロック（2026-12-14・形式 3）
# 単独行の --- は大ブロック、単独行の - は小ブロックの区切り。区切りのすぐ下に
#   <a id="b-…"></a>（ID。リンクされた・分類不要のブロックだけ）/ tag: パス(タイトル) / from: [名前](….md#…)
# を書く。Vim・gs・MCP はみなこの parse_blocks を使う（基準を一つにする）。

BID_RE = re.compile(r'^<a id="([bm]-[0-9a-z]+)"(?: data-name="manual")?></a>\s*$')
TAG_LINE = re.compile(r'^tag:[ \t]+(\S.*?)\s*$')
FROM_LINE = re.compile(r'^from:[ \t]+(\S.*?)\s*$')
TITLE_MAX = 40


def parse_tag(text):
    """'PKM/紙(タイトル)' → {'path': 'PKM/紙', 'title': 'タイトル'}（タイトル無しは ''）。
    古い形 '[G](g.md)' は {'path': '', 'gid': g, 'label': G}"""
    m = LINK.fullmatch(text.strip())
    if m:
        return {'path': '', 'title': '', 'gid': m.group(2), 'label': m.group(1)}
    t = text.strip()
    k = t.find('(')
    if k > 0 and t.endswith(')'):
        return {'path': t[:k].strip(), 'title': t[k + 1:-1].strip()}
    return {'path': t, 'title': ''}


def tag_text(path, title=''):
    return f'tag: {path}({title})' if title else f'tag: {path}'


def is_div(line):
    return line == '---' or line == '-'


def _meta_run(lines, i, end):
    """i から続く ID・tag・from の行の終わり（次の行）"""
    while i < end and (BID_RE.match(lines[i]) or TAG_LINE.match(lines[i]) or FROM_LINE.match(lines[i])):
        i += 1
    return i


def parse_blocks(lines):
    """ブロックの一覧。各ブロック:
    kind: 'head'（題から最初の区切りまで）/ 'big' / 'small'、start: 区切りの行（head は本文の最初の行）、
    end: 最後の行の次、meta: (始め, 終わり)、id、tags: [{path,title,line}]、froms: [{text,line}]、
    own: 直下の本文の行番号（子の小ブロックを除く）、parent: 親のブロックの番号（無ければ -1）"""
    y = yaml_len(lines)
    divs, code = [], False
    for k in range(y, len(lines)):
        l = lines[k]
        if l.lstrip().startswith('```'):
            code = not code
            continue
        if not code and is_div(l):
            divs.append(k)
    out = []
    head = {'kind': 'head', 'start': y, 'parent': -1}
    out.append(head)
    for k in divs:
        out.append({'kind': 'big' if lines[k] == '---' else 'small', 'start': k})
    big = 0
    for n, b in enumerate(out):
        if b['kind'] == 'big':
            big = n
        elif b['kind'] == 'small':
            b['parent'] = big
        else:
            b['parent'] = -1
        if b['kind'] == 'big':
            b['parent'] = -1
    for n, b in enumerate(out):
        # 終わり: 大・題は次の ---（無ければ最後）。小は次の区切り
        nxt = len(lines)
        for m in out[n + 1:]:
            if b['kind'] == 'small' or m['kind'] == 'big':
                nxt = m['start']
                break
        b['end'] = nxt
        first_child = next((m['start'] for m in out[n + 1:] if m['start'] < nxt), nxt)
        if b['kind'] == 'head':
            i = y
            while i < first_child and not lines[i].strip():
                i += 1
            if i < first_child and lines[i].startswith('# '):
                i += 1
            ms = i
        else:
            ms = b['start'] + 1
        me = _meta_run(lines, ms, first_child)
        b['meta'] = (ms, me)
        b['id'] = ''
        b['tags'], b['froms'] = [], []
        for k in range(ms, me):
            m = BID_RE.match(lines[k])
            if m:
                b['id'] = b['id'] or m.group(1)
                continue
            m = TAG_LINE.match(lines[k])
            if m:
                t = parse_tag(m.group(1))
                t['line'] = k
                b['tags'].append(t)
                continue
            b['froms'].append({'text': FROM_LINE.match(lines[k]).group(1), 'line': k})
        b['own'] = list(range(me, first_child))
    return out


def own_text(lines, b):
    return [lines[k] for k in b['own']]


_URL = re.compile(r'(?:https?|file)://\S+')
_MDLINK = re.compile(r'!?\[([^\]]*)\]\([^)]*\)')
_HTML = re.compile(r'<[^>]+>')


def auto_title(text_lines, limit=TITLE_MAX):
    """本文の冒頭から自動のタイトル（最大 limit 文字・URL は数えない・リンクは表示文字だけ）"""
    parts = []
    for l in text_lines:
        if BID_RE.match(l) or TAG_LINE.match(l) or FROM_LINE.match(l) or is_div(l):
            continue
        l = _MDLINK.sub(lambda m: m.group(1), l)
        l = _URL.sub('', l)
        l = _HTML.sub('', l)
        if l.lstrip().startswith('```'):
            continue
        l = re.sub(r'^\s*(?:#{1,6}\s+|[-*+]\s+(?:\[[ xX]\]\s+)?|>\s*)', '', l).strip()
        if l:
            parts.append(l)
        if sum(len(p) for p in parts) >= 10:
            break       # 冒頭の行（短すぎれば次の行も）
    return ' '.join(parts)[:limit].strip()


def has_text(lines, b):
    return any(lines[k].strip() and not BID_RE.match(lines[k]) for k in b['own'])


def unclassified(lines, b, skipped=False):
    """分類されていない（tag 無し・分類不要でない・本文がある）"""
    return not b['tags'] and not skipped and has_text(lines, b)


def block_at(blocks, k):
    """行 k が入っている一番内側のブロックの番号"""
    best = 0
    for n, b in enumerate(blocks):
        if b['start'] <= k < b['end'] and b['start'] >= blocks[best]['start']:
            best = n
    return best


def find_anchor(lines, aid):
    """ID のブロックの区切りの行（無ければ -1）"""
    for b in parse_blocks(lines):
        if b['id'] == aid:
            return b['start']
    return -1


def new_block_id(lines, seed=''):
    import random
    used = '\n'.join(lines)
    h = hashlib.sha256((seed + str(random.random())).encode()).hexdigest()
    for k in range(0, 50):
        bid = 'b-' + h[k:k + 6]
        if bid not in used:
            return bid
    return 'b-' + h[:10]


def ensure_id(lines, b, seed=''):
    """ブロックに ID が無ければ区切りのすぐ下に足す。(新しい行, ID)"""
    if b['id']:
        return lines, b['id']
    bid = new_block_id(lines, seed)
    at = b['meta'][0]
    return lines[:at] + [f'<a id="{bid}"></a>'] + lines[at:], bid


def block_titles(lines, b):
    """ブロックのタイトルの候補（tag のタイトル。同じ名前は1つに。無ければ []）"""
    out = []
    for t in b['tags']:
        if t.get('title') and t['title'] not in out:
            out.append(t['title'])
    return out


def add_tag(lines, b, path, title):
    """区切りの直下（ID・tag・from のかたまりの tag の最後）に tag を足す。完全に同じものがあれば足さない"""
    for t in b['tags']:
        if t.get('path') == path and t.get('title', '') == title:
            return lines, False
    at = b['tags'][-1]['line'] + 1 if b['tags'] else (
        b['meta'][0] + (1 if b['id'] else 0))
    return lines[:at] + [tag_text(path, title)] + lines[at:], True


def rename_tags(lines, b, picks, title):
    """b の tags のうち picks（番号）のタイトルを title に。完全に同じ tag ができてしまうものは変えずに番号を返す
    （黙って消したりまとめたりしない）"""
    new = list(lines)
    dup = []
    have = {(u.get('path'), u.get('title', '')) for j, u in enumerate(b['tags']) if j not in picks}
    for i in picks:
        t = b['tags'][i]
        if not t.get('path') or (t['path'], title) in have:
            dup.append(i)
            have.add((t.get('path'), t.get('title', '')))
            continue
        have.add((t['path'], title))
        new[t['line']] = tag_text(t['path'], title)
    return new, dup


# Vim から呼ぶ形（行の番号 k は 0 から。Vim から来る数は文字なので int に）
def block_info(lines, k):
    bl = parse_blocks(lines)
    return bl[block_at(bl, int(k))]


def titles_at(lines, k):
    return block_titles(lines, block_info(lines, k))


def auto_at(lines, k):
    return auto_title(own_text(lines, block_info(lines, k)))


def add_tag_at(lines, k, path, title, seed=''):
    new, added = add_tag(lines, block_info(lines, k), path, title)
    return tag_ids(new, seed), added


def rename_at(lines, k, picks, title):
    return rename_tags(lines, block_info(lines, k), [int(x) for x in picks], title)


def id_at(lines, k, seed=''):
    """行 k のブロックを指す #（ID。無ければ足す）。題の所なら ''。(新しい行, ID)"""
    b = block_info(lines, k)
    if b['kind'] == 'head':
        return lines, ''
    return ensure_id(lines, b, seed)


def add_from_at(lines, k, link):
    """行 k のブロックの区切りの直下（tag の下）に from: を足す。同じものがあれば足さない"""
    b = block_info(lines, k)
    text = 'from: ' + link
    if any(f['text'] == link for f in b['froms']):
        return lines
    if b['kind'] == 'head':
        return None
    at = b['meta'][1]
    return lines[:at] + [text] + lines[at:]


def land3(lines, me, sec, anchor, name=''):
    """リンクを開いたときに止まる行（0 から。-1 は先頭）。仕様 15:
    指す区切りがあればその中で自分への対応リンク → 無ければその区切り。指す所が無ければ、
    相手のページ全体で自分への対応リンク（本文に書いたものを先に）→ 名前（tag のタイトル）→ 先頭"""
    bl = parse_blocks(lines)
    pats = ([f'({me}.md#{sec})'] if sec else []) + [f'({me}.md)', f'({me}.md#'] if me else []
    r = head_range(lines)
    tail = tail_start(lines)

    def meta_of(k):
        if r and r[0] <= k <= r[1]:
            return next((t for t in range(r[0], -1, -1) if lines[t].startswith('# ')), r[0])
        for b in bl:
            if b['kind'] != 'head' and (b['start'] == k or b['meta'][0] <= k < b['meta'][1]):
                return b['start']
        return None

    def find(lo, hi):
        for body in (True, False):
            for p in pats:
                for k in range(lo, hi):
                    if p in lines[k]:
                        o = meta_of(k)
                        if body and (o is not None or k >= tail):
                            continue
                        return k if o is None else o
        return -1

    if anchor:
        at = find_anchor(lines, anchor)
        if at >= 0:
            b = bl[block_at(bl, at)]
            got = find(b['start'], b['end']) if pats else -1
            return got if got >= 0 else at
    if pats:
        got = find(yaml_len(lines), len(lines))
        if got >= 0:
            return got
    if name:
        for b in bl:
            if name in block_titles(lines, b):
                return b['start']
    return -1


def split_range(lines, a, b):
    """a..b 行（0 から）を - で区切った小ブロックにする。(新しい行, 小ブロックの区切りの行)。
    すぐ上がもう区切りなら上には入れない。下に同じブロックの文が続くなら、その前にも - を入れる"""
    a, b = int(a), int(b)
    lines = list(lines)
    while b > a and not lines[b].strip():
        b -= 1
    nxt = b + 1
    while nxt < len(lines) and not lines[nxt].strip():
        nxt += 1
    if nxt < len(lines) and not is_div(lines[nxt]):
        lines[b + 1:b + 1] = ['', '-', '']
    p = a - 1
    while p >= 0 and not lines[p].strip():
        p -= 1
    if p >= 0 and is_div(lines[p]):
        return lines, p
    lines[a:a] = ['-', '']
    if a > 0 and lines[a - 1].strip():
        lines[a:a] = ['']
        a += 1
    return lines, a


def block_label(lines, b):
    """ブロックの表示名: 最初の tag のタイトル、無ければ本文の冒頭（自動のタイトル）"""
    t = block_titles(lines, b)
    return t[0] if t else auto_title(own_text(lines, b))


def sec_links(lines, needle=None):
    """リンクごとに [行き先のノート, 行き先の #, 書いてある所]。書いてある所は題の所なら ''、
    ほかのブロックなら '@表示名'（バックリンクの名前になる）。ID・tag・from の行のリンクは数えない"""
    bl = parse_blocks(lines)
    out = []
    r = head_range(lines)
    tail = tail_start(lines)
    for n, b in enumerate(bl):
        inner = [m['start'] for m in bl[n + 1:] if b['start'] < m['start'] < b['end']]
        for k in range(b['meta'][1], min(b['end'], tail)):
            if (r and r[0] <= k <= r[1]) or k in inner or any(m['start'] <= k < m['end'] for m in bl[n + 1:] if m['start'] in inner):
                continue
            l = lines[k]
            if needle and needle not in l:
                continue
            for m in LINK.finditer(l):
                sec = '' if b['kind'] == 'head' else '@' + (block_label(lines, b) or '…')
                out.append([m.group(2), anchor_key(m.group(3)) if m.group(3) else '', sec])
    return out


def group_paths(notes):
    """グループの ID → パス（PKM/紙のPKM）。index は含めない"""
    groups = {i: n for i, n in notes.items() if n.is_group and i != 'index'}

    def path(i, seen):
        if i in seen:
            return None
        g = groups[i]
        if 'parent' in g.sections:
            parent = next((m.group(2) for m in g.sections['parent']), None)
        else:
            parent = next((j for j in g.parents if j in groups or j == 'index'), None)
        if parent not in groups:
            return g.title
        base = path(parent, seen | {i})
        return f'{base}/{g.title}' if base else None

    return {i: p for i in groups if (p := path(i, set()))}


def resolve_path(path, paths_rev):
    """パス → グループの ID。完全に同じものが無ければ、後ろが同じ（親が変わった）ものが1つだけならそれ"""
    if path in paths_rev:
        return paths_rev[path]
    last = path.rsplit('/', 1)[-1]
    hit = [i for p, i in paths_rev.items() if p.rsplit('/', 1)[-1] == last]
    return hit[0] if len(set(hit)) == 1 else ''


def resolve_tag(t, paths_rev):
    """tag → グループの ID（無ければ ''）。paths_rev: パス → ID"""
    if t.get('gid'):
        return t['gid']
    return resolve_path(t.get('path', ''), paths_rev)


def _note_section(lines, name):
    """グループの子の一覧の見出し name:（note: など）の (見出しの行, 終わり)。無ければ None"""
    b = _back_at(lines)
    d = _down_at(lines, b)
    if d is None:
        return None
    for k in range(d, b):
        if lines[k] == name + ':':
            e = k + 1
            while e < b and not TAIL.match(lines[e]) and lines[e].strip():
                e += 1
            return k, e
    return None


def block_entries(notes, paths_rev, write=True):
    """tag の付いたブロック → {グループ ID: [(タイトル, ノート ID, ブロック ID)]}。
    ID の無いブロックには ID を足して保存する（write）。知らないグループの tag は unknown に"""
    entries, unknown = {}, []
    for nid, n in notes.items():
        if n.is_group:
            continue
        lines = n.lines
        if write:
            lines = tag_ids(lines, nid)
        if lines is not n.lines and lines != n.lines:
            write_lines(n.path, lines)
            n.lines = lines
        for b in parse_blocks(lines):
            if b['kind'] == 'head' or not b['tags']:
                continue
            if not b['id']:
                continue
            auto = auto_title(own_text(lines, b))
            for t in b['tags']:
                gid = resolve_tag(t, paths_rev)
                if not gid or gid not in notes:
                    unknown.append((nid, t.get('path') or t.get('label', '')))
                    continue
                title = t.get('title') or t.get('label') if t.get('gid') else (t.get('title') or auto)
                entries.setdefault(gid, []).append((title or auto or notes[nid].title, nid, b['id']))
    return entries, unknown


def _paths_file(v):
    return os.path.join(v, '.the-note', 'group-paths.json')


def retag_plan(v, notes=None):
    """グループの名前や親が変わったとき: tag のパスを今のパスに書き換えた行 {ノート ID: 新しい行}。
    前のパスは .the-note/group-paths.json（ID → パス）に覚えておく（ここで今のものに直す）"""
    import json
    notes = notes or load(v)
    fwd = group_paths(notes)
    try:
        with open(_paths_file(v), encoding='utf-8') as f:
            old = json.load(f)
    except (OSError, ValueError):
        old = {}
    old_rev = {p: i for i, p in old.items()} if isinstance(old, dict) else {}
    rev = {p: i for i, p in fwd.items()}
    out = {}
    for nid, n in notes.items():
        if n.is_group:
            continue
        lines = list(n.lines)
        changed = False
        for k, l in enumerate(lines):
            m = TAG_LINE.match(l)
            if not m:
                continue
            t = parse_tag(m.group(1))
            if not t['path'] or t['path'] in rev:
                continue
            gid = old_rev.get(t['path'])
            if gid and gid in fwd and fwd[gid] != t['path']:
                lines[k] = tag_text(fwd[gid], t['title'])
                changed = True
        if changed:
            out[nid] = lines
    if fwd != old:
        os.makedirs(os.path.dirname(_paths_file(v)), exist_ok=True)
        with open(_paths_file(v), 'w', encoding='utf-8') as f:
            json.dump(fwd, f, ensure_ascii=False)
    return out


def tag_ids(lines, seed=''):
    """tag の付いたブロックに ID が無ければ足した行（ブロックへのリンクに要る）"""
    while True:
        need = next((b for b in parse_blocks(lines) if b['kind'] != 'head' and b['tags'] and not b['id']), None)
        if not need:
            return lines
        lines, _ = ensure_id(lines, need, seed)


def sync_groups(v, notes=None):
    """グループの note: の一覧を、ブロックの tag から作り直して書く。変えたグループの ID と知らないグループの tag"""
    notes = notes or load(v)
    plan, unknown = group_plan(v, notes, write_ids=True)
    for gid, lines in plan.items():
        write_lines(notes[gid].path, lines)
        notes[gid].lines = lines
    return list(plan), unknown


def group_plan(v, notes=None, write_ids=False):
    """グループの note: の一覧を、ブロックの tag から作り直す（正本は tag）。書かずに {グループ ID: 新しい行} を返す。
    ブロックへのリンク（#b- / #m-）で tag に無いものは消し、あるものは名前を合わせ、無いものは最後に足す。
    ほかの行（ノートへのリンク・手で書いた行）はそのまま"""
    notes = notes or load(v)
    paths = group_paths(notes)
    rev = {p: i for i, p in paths.items()}
    entries, unknown = block_entries(notes, rev, write_ids)
    blockids = {}
    for nid, n in notes.items():
        if not n.is_group:
            blockids[nid] = {b['id'] for b in parse_blocks(n.lines) if b['id']}
    changed = {}
    for gid, g in notes.items():
        if not g.is_group:
            continue
        want = {}
        for title, nid, bid in entries.get(gid, []):
            if title not in want.setdefault((nid, bid), []):
                want[(nid, bid)].append(title)
        lines = list(g.lines)
        sec = _note_section(lines, 'note')
        body = lines[sec[0] + 1:sec[1]] if sec else []
        # 今の行のうちブロックへのリンク: ブロックごとに、名前が合うものは残し、合わないものは残りの名前に付け替える
        rows = {}
        for k, l in enumerate(body):
            m = member_link(l)
            if m and m.group(3) and re.fullmatch(r'[bm]-[0-9a-z]+', m.group(3)) and m.group(2) in blockids:
                rows.setdefault((m.group(2), m.group(3)), []).append((k, m.group(1)))
        new_label, drop = {}, set()
        for key, have in rows.items():
            titles = list(want.get(key, []))
            rest = []
            for k, label in have:
                if label in titles:
                    titles.remove(label)
                    new_label[k] = label
                else:
                    rest.append(k)
            for k in rest:
                if titles:
                    new_label[k] = titles.pop(0)
                else:
                    drop.add(k)
            want[key] = titles          # まだ載っていない名前
        out = []
        for k, l in enumerate(body):
            if k in drop:
                continue
            if k in new_label:
                x = [m for m in LINK.finditer(l)][-1]
                out.append(l[:x.start()] + f'[{new_label[k]}]({x.group(2)}.md#{x.group(3)})' + l[x.end():])
            else:
                out.append(l)
        for title, nid, bid in entries.get(gid, []):
            if title in want.get((nid, bid), []):
                want[(nid, bid)].remove(title)
                out.append(f'[{title}]({nid}.md#{bid})')
        if out == body:
            continue
        if sec:
            lines[sec[0] + 1:sec[1]] = out
        elif out:
            at = tail_start(lines)
            while at > 0 and not lines[at - 1].strip():
                at -= 1
            lines[at:at] = ['', 'note:'] + out
        changed[gid] = lines
    return changed, unknown


# ---------------------------------------------------------------- 書く（AI 用）

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))


def link(notes, i):
    t = notes[i].title if i in notes else i
    return f'[{t}]({i}.md)'


def new_id(v):
    t = datetime.datetime.now()
    while True:
        i = t.strftime('%Y%m%d%H%M%S')
        if not os.path.exists(os.path.join(v, i + '.md')):
            return i
        t += datetime.timedelta(seconds=1)


def created_value(i):
    """YAML の created: の値（ID はその時刻）"""
    t = datetime.datetime.strptime(i, '%Y%m%d%H%M%S').astimezone()
    return '"' + t.isoformat() + '"'


def head_lines(notes, parents, anchors=None):
    anchors = anchors or {}
    hl = lambda p: f'[{anchors[p][0]}]({p}.md#{anchors[p][1]})' if p in anchors else link(notes, p)  # noqa: E731
    ctx = [p for p in parents if not (p in notes and notes[p].is_group)]
    grp = [p for p in parents if p in notes and notes[p].is_group]
    out = []
    if ctx:
        out += ['from:'] + [hl(p) for p in ctx]
    if grp:
        out += ['up:'] + [hl(p) for p in grp]
    return out


def write_lines(path, lines):
    v = os.path.dirname(path)
    fmt = vault_format(v) if path.endswith('.md') else 0
    if fmt >= 3:
        lines = to_file(lines, file_paths(v))
    elif fmt >= 2:
        lines = to_file(lines)
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    os.replace(tmp, path)


def create(v, notes, title, body, parents, yaml):
    if (yaml or {}).get('type') == 'group' and any(n.is_group and n.title.strip() == title.strip() for n in notes.values()):
        raise ValueError(f'同じ名前のグループが既にあります: {title}')
    i = new_id(v)
    yaml = {**(yaml or {}), 'created': created_value(i)}
    y = ['---'] + [f'{k}: {val}' for k, val in yaml.items()] + ['---']
    head = head_lines(notes, [p for p in parents if p in notes])
    lines = y + [f'# {title}'] + head + [''] + (body.rstrip('\n').split('\n') if body.strip() else []) + ['']
    while lines and not lines[-1].strip():
        lines.pop()
    write_lines(os.path.join(v, i + '.md'), lines + [''])
    return i


def set_parents(notes, n, parents, anchors=None):
    parents = [p for p in parents if p in notes and p != n.id]
    if n.is_group and 'parent' in n.sections:
        official = next((p for p in parents if notes[p].is_group), 'index')
        head = ['parent:', link(notes, official)]
    else:
        head = head_lines(notes, parents, n.anchors if anchors is None else anchors)
    for name in ('refparent', 'refgroup'):
        if name in n.sections:
            head += [f'{name}:', *(m.group() for m in n.sections[name])]
    lines = list(n.lines)
    if n.head != (0, 0):
        keep = lines[n.head[0] + n.back_at:n.head[1]] if n.back_at is not None else []
        lines[n.head[0]:n.head[1]] = head + keep
    else:
        t = next(k for k in range(n.ylen, len(lines)) if lines[k].startswith('#')) if any(
            l.startswith('#') for l in lines[n.ylen:]) else n.ylen - 1
        add = head + ([''] if t + 1 >= len(lines) or lines[t + 1].strip() else [])
        lines[t + 1:t + 1] = add
    write_lines(n.path, lines)


def insert_before_down(n, new_lines):
    """本文の最後（down: の前）に行を足す"""
    lines = list(n.lines)
    end = tail_start(lines)
    k = end
    while k > 0 and not lines[k - 1].strip():
        k -= 1
    lines[k:k] = [''] + new_lines if k > 0 and lines[k - 1].strip() and not lines[k - 1].startswith('関連 AI:') else new_lines
    write_lines(n.path, lines)


def rebuild(v):
    """the-note 本体で down をそろえ、無いリンクを消す"""
    import subprocess
    env = dict(os.environ, THE_NOTE_VAULT=v)
    subprocess.run(['vim', '-Nu', 'NONE', '-i', 'NONE', '-n', '-es', '--cmd', 'set rtp^=' + ROOT.replace(' ', '\\ '),
                    '--cmd', 'let g:the_note_dir=$THE_NOTE_VAULT', '-c', 'runtime plugin/the_note.vim',
                    '-c', 'TheNoteRebuild', '-c', 'qa!'], env=env, stdin=subprocess.DEVNULL,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120, check=True)


def migrate_group_heads(v):
    """1回だけ: 旧形のグループの親の見出し group: を up: に直す（新形では group: は子の一覧になるため）。
    旧形の down:（子の一覧）はそのまま。the-note の保存で group: / note: に書き換わる"""
    done = []
    for f in sorted(os.listdir(v)):
        if not re.fullmatch(r'(\d{14}|index)\.md', f):
            continue
        p = os.path.join(v, f)
        with open(p, encoding='utf-8') as fh:
            lines = fh.read().split('\n')
        if not is_group_lines(lines) or any(re.match(r'^(parent|note):\s*$', l) for l in lines):
            continue
        i = yaml_len(lines)
        while i < len(lines) and (lines[i].startswith('# ') or not lines[i].strip()):
            i += 1
        changed = False
        while i < len(lines) and lines[i].strip():
            if lines[i] == 'group:':
                lines[i] = 'up:'
                changed = True
            i += 1
        if changed:
            write_lines(p, lines)
            done.append(f)
    return done


def migrate_created(v, apply=False):
    """YAML に created: が無いノートに、ファイル名の時刻から created: を足す（根拠の無い index などは足さない）。
    apply=False なら何も書かずに一覧だけ返す。apply=True なら先に vault を .the-note-backups/created-日時 に写す"""
    add, skip = [], []
    for f in sorted(os.listdir(v)):
        if not f.endswith('.md'):
            continue
        p = os.path.join(v, f)
        with open(p, encoding='utf-8') as fh:
            lines = fh.read().split('\n')
        n = yaml_len(lines)
        if n and any(l.startswith('created:') for l in lines[1:n - 1]):
            continue
        i = f[:-3]
        if not re.fullmatch(r'\d{14}', i):
            skip.append(f)
            continue
        line = f'created: {created_value(i)}'
        add.append((p, [lines[0], line] + lines[1:] if n else ['---', line, '---'] + lines))
    if apply and add:
        import shutil
        bk = os.path.join(v, '.the-note-backups', 'created-' + datetime.datetime.now().strftime('%Y%m%d%H%M%S'))
        os.makedirs(bk)
        for p, _ in add:
            shutil.copy2(p, bk)
        for p, lines in add:
            write_lines(p, lines)
    return [os.path.basename(p) for p, _ in add], skip


if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'created':
    a, s = migrate_created(vault(), '--apply' in sys.argv)
    print(('足した' if '--apply' in sys.argv else '足す（まだ書いていない。--apply で書く）'), len(a), '個 / 根拠が無いので足さない:', ' '.join(s) or 'なし')

if __name__ == '__main__' and len(sys.argv) > 1 and sys.argv[1] == 'migrate':
    print(len(migrate_group_heads(vault())), '個のグループを直しました')
