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
_ICON_RE = re.compile(r'^(⏫🔗|📁🔗|⏫|📁|🏷\ufe0f?|↖|↳)[ \t]+(.*?)\s*$')
_NAME_OF = {'⏫🔗': 'refparent', '📁🔗': 'refgroup', '⏫': 'parent', '📁': 'group', '🏷️': 'up', '🏷': 'up',
            '↖': 'backlinks', '↳': 'from'}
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


def to_internal(lines):
    """ファイルの行 → 中の形"""
    out, i, code = [], 0, False
    y = yaml_len(lines)
    out.extend(lines[:y])
    i = y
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
            i = _icon_block(lines, i + 1, out)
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


def to_file(lines):
    """中の形 → ファイルの行"""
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


def read_note(path, fmt=None):
    with open(path, encoding='utf-8') as f:
        lines = f.read().split('\n')
    if fmt is None:
        fmt = vault_format(os.path.dirname(path))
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
    def __init__(self, path):
        self.path = path
        self.id = os.path.basename(path)[:-3]
        self.lines = read_note(path)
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
    if path.endswith('.md') and vault_format(os.path.dirname(path)) >= 2:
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
