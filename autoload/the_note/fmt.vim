vim9script
# 保存の形（2026-12-14）。bin/thenote.py の to_internal / to_file と同じ決まり（片方を変えたら、もう片方も）。
# 中（バッファ・処理）は今までの形（### 印・up: などの見出し）。ファイルだけ新しい形:
#   印:   ### m-8f392c            ⇔  <a id="m-8f392c"></a> / 空行 / 🔖
#   関係: up: と [G](g.md) の行  ⇔  🏷️ [G](g.md)（題のすぐ下と、🔖 のすぐ下だけ）
#   普通の見出し ### 語 は、中では ###<U+200B> 語（印と見分ける）
# vault の .the-note/format が 2 のときだけ変える（移行前の vault はそのまま）。

const ICON_OF = {refparent: '⏫🔗', refgroup: '📁🔗', parent: '⏫', group: '📁', up: '🏷️',
  backlinks: '↖', from: '↳', context: '↳'}
const NAME_OF = {'⏫🔗': 'refparent', '📁🔗': 'refgroup', '⏫': 'parent', '📁': 'group', '🏷️': 'up', '🏷': 'up',
  '↖': 'backlinks', '↳': 'from'}
const LINK_PAT = '\[[^\]]*\](\(\d\{14}\|index\)\.md\%(#[^)]*\)\=)'
const ANCHOR_PAT = '^<a id="\(m-[0-9a-z]\+\)"\( data-name="manual"\)\=></a>\s*$'
const BOOK_PAT = '^🔖\%([ \t]\+\(.\{-}\)\)\=\s*$'
const MARK_ID = '^###\s\+\(m-[0-9a-z]\+\)\(\*\=\)\%(\s\+\(.\{-}\)\)\=\s*$'
const ZW = "​"
const BOOKMARK = '🔖'
const HEAD = '^\(context\|from\|group\|up\|parent\|refparent\|refgroup\|backlinks\):\s*$'
const HEAD_G = '^\(context\|from\|up\|parent\|refparent\|refgroup\|backlinks\):\s*$'
const META = '^\(context\|from\|up\|parent\|refparent\|refgroup\|group\|down\|backlinks\):\s*$'

var cache: dict<list<number>> = {}

# 移行（bin/the-note-format2）で変わるので、ファイルの時刻が変わったら読み直す
export def Format(dir: string): number
  var f = dir .. '/.the-note/format'
  var t = getftime(f)
  if has_key(cache, dir) && cache[dir][0] == t
    return cache[dir][1]
  endif
  var n = t >= 0 ? str2nr(get(readfile(f, '', 1), 0, '1')) : 1
  cache[dir] = [t, n]
  return n
enddef

export def Forget()
  cache = {}
enddef

def YamlLen(lines: list<string>): number
  if empty(lines) || lines[0] !=# '---'
    return 0
  endif
  var i = 1
  while i < len(lines) && i < 30
    if lines[i] ==# '---'
      return i + 1
    endif
    i += 1
  endwhile
  return 0
enddef

def IsGroup(lines: list<string>): bool
  var n = YamlLen(lines)
  if n > 0 && index(map(copy(lines[1 : n - 2]), (_, v) => trim(v)), 'type: group') >= 0
    return true
  endif
  var t = match(lines, '^# ', n)
  if t < 0
    return false
  endif
  var nx = match(lines, '\S', t + 1)
  return lines[t] ==# '# index' || (nx >= 0 && lines[nx] =~# '^\(parent:\|⏫\)')
enddef

# アイコンの行なら [アイコン, 残り]。違えば []（絵文字の異体字セレクタは正規表現で扱いにくいので、先頭の文字でくらべる）
const ICONS = ['⏫🔗', '📁🔗', '🏷️', '⏫', '📁', '🏷', '↖', '↳']
def SplitIcon(l: string): list<string>
  for ic in ICONS
    if strpart(l, 0, len(ic)) ==# ic && strpart(l, len(ic), 1) =~# '[ \t]'
      return [ic, trim(strpart(l, len(ic)))]
    endif
  endfor
  return []
enddef

def IconBlock(lines: list<string>, start: number, out: list<string>): number
  var i = start
  var cur = ''
  while i < len(lines)
    var m = [''] + SplitIcon(lines[i])
    if len(m) < 3 || m[2] !~# LINK_PAT
      break
    endif
    var name = NAME_OF[m[1]]
    if name !=# cur
      add(out, name .. ':')
      cur = name
    endif
    add(out, m[2])
    i += 1
  endwhile
  return i
enddef

# ファイルの行 → 中の形
export def ToInternal(lines: list<string>): list<string>
  var y = YamlLen(lines)
  var out: list<string> = lines[: y - 1]
  if y == 0
    out = []
  endif
  var i = y
  var code = false
  var title = false
  var n = len(lines)
  while i < n
    var l = lines[i]
    if l =~# '^\s*```'
      code = !code
    endif
    if code
      add(out, l)
      i += 1
      continue
    endif
    if !title && l =~# '^# '
      title = true
      add(out, l)
      i = IconBlock(lines, i + 1, out)
      continue
    endif
    var m = matchlist(l, ANCHOR_PAT)
    if !empty(m)
      var j = i + 1
      if j < n && lines[j] !~# '\S'
        j += 1
      endif
      var b = j < n ? matchlist(lines[j], BOOK_PAT) : []
      if !empty(b)
        add(out, '### ' .. m[1] .. (m[2] !=# '' ? '*' : '') .. (b[1] !=# '' ? ' ' .. b[1] : ''))
        i = IconBlock(lines, j + 1, out)
        continue
      endif
    endif
    if l =~# '^###[ \t]'
      l = '###' .. ZW .. l[3 :]
    endif
    add(out, l)
    i += 1
  endwhile
  return out
enddef

def Flush(block: list<string>): list<string>
  var out: list<string> = []
  var cur = ''
  for l in block
    var m = matchlist(l, '^\(\w\+\):\s*$')
    if !empty(m)
      cur = m[1]
      if !has_key(ICON_OF, cur)
        add(out, l)
      endif
      continue
    endif
    add(out, has_key(ICON_OF, cur) ? ICON_OF[cur] .. ' ' .. trim(l) : l)
  endfor
  return out
enddef

def MetaEnd(lines: list<string>, start: number, pat: string): number
  var j = start
  if j >= len(lines) || lines[j] !~# pat
    return start
  endif
  while j < len(lines) && lines[j] =~# '\S' && (lines[j] =~# pat || lines[j] =~# LINK_PAT)
    j += 1
  endwhile
  return j
enddef

def Breaks(block: list<string>): list<string>
  var out: list<string> = []
  for k in range(len(block))
    add(out, k + 1 < len(block) ? block[k] .. '  ' : block[k])
  endfor
  return out
enddef

# 中の形 → ファイルの行
export def ToFile(lines: list<string>): list<string>
  var y = YamlLen(lines)
  var out: list<string> = y > 0 ? lines[: y - 1] : []
  var i = y
  var code = false
  var title = false
  var group = IsGroup(lines)
  var n = len(lines)
  while i < n
    var l = lines[i]
    if l =~# '^\s*```'
      code = !code
    endif
    if code
      add(out, l)
      i += 1
      continue
    endif
    if !title && l =~# '^# '
      title = true
      add(out, l)
      var j = MetaEnd(lines, i + 1, group ? HEAD_G : HEAD)
      extend(out, Breaks(Flush(lines[i + 1 : j - 1])))
      i = j
      continue
    endif
    var m = matchlist(l, MARK_ID)
    if !empty(m)
      var j = MetaEnd(lines, i + 1, META)
      extend(out, ['<a id="' .. m[1] .. '"' .. (m[2] !=# '' ? ' data-name="manual"' : '') .. '></a>', ''])
      extend(out, Breaks([BOOKMARK .. (m[3] !=# '' ? ' ' .. m[3] : '')] + Flush(lines[i + 1 : j - 1])))
      i = j
      continue
    endif
    add(out, l =~# '^###' .. ZW ? '###' .. strpart(l, 3 + len(ZW)) : l)
    i += 1
  endwhile
  return out
enddef

# 自動の名前（bin/the-note-browse の auto_name と同じ決まり）: 印の下の本文の先頭から 40 文字。
# 改行・空行・URL・リンク（表示文字も）・画像・管理の行・装飾は数えない。40 文字を超えるときは、
# 40 文字の中の最後の「。」まで（無いか短すぎれば最後の「、」まで。それも短すぎれば 40 文字）。リンクだけなら「→ 表示名」
export def AutoName(lines: list<string>, i: number): string
  var j = MetaEnd(lines, i + 1, META)
  var parts: list<string> = []
  var first_link = ''
  var code = false
  while j < len(lines)
    var l = lines[j]
    if l ==# '---' || l =~# '^###\s\+\S' || l =~# '^\(down\|group\|note\):\s*$'
      break
    endif
    if l =~# '^\s*```'
      code = !code
    endif
    if first_link ==# ''
      first_link = matchstr(l, '\%(^\|[^!]\)\[\zs[^\]]\+\ze\]([^)]*)')
    endif
    var t = substitute(l, '<!--.\{-}-->', '', 'g')
    t = substitute(t, '!\=\[[^\]]*\]([^)]*)', '', 'g')
    t = substitute(t, 'https\=://\S\+', '', 'g')
    t = substitute(t, '^\s*\%(#\+\%(\%u200b\)\=\s\+\|>\s*\|[-*+]\s\+\%(\[[ xX]\]\s\+\)\=\|\d\+[.)]\s\+\)', '', '')
    t = substitute(t, '\*\*\|__\|\~\~\|`', '', 'g')
    t = trim(substitute(t, '[][#|]', '', 'g'))
    if t !=# ''
      add(parts, t)
    endif
    j += 1
  endwhile
  var text = ''
  for t in parts
    if text !=# '' && t =~# '^[A-Za-z0-9]' && text =~# '[A-Za-z0-9.,!?]$'
      text ..= ' '
    endif
    text ..= t
  endfor
  if strchars(text) > 40
    var cut = strcharpart(text, 0, 40)
    var k = strchars(matchstr(cut, '^.*。'))
    if k < 13
      k = strchars(matchstr(cut, '^.*、'))
    endif
    text = k >= 13 ? strcharpart(cut, 0, k) : cut
  endif
  text = trim(substitute(text, '[、 ]\+$', '', ''))
  if text !=# ''
    return text
  endif
  return first_link !=# '' ? '→ ' .. trim(substitute(first_link, '[][#|]', '', 'g')) : ''
enddef

# 自動の名前の印（### m-… に * が無い）の名前を、今の本文に合わせる
export def RefreshNames(lines: list<string>): list<string>
  var out = copy(lines)
  var code = false
  for i in range(len(out))
    if out[i] =~# '^\s*```'
      code = !code
    endif
    if code
      continue
    endif
    var m = matchlist(out[i], MARK_ID)
    if !empty(m) && m[2] ==# ''
      var name = AutoName(out, i)
      var line = '### ' .. m[1] .. (name !=# '' ? ' ' .. name : '')
      if line !=# out[i]
        out[i] = line
      endif
    endif
  endfor
  return out
enddef

# 新しい印の ID（ノートの中で重ならない）
export def NewId(lines: list<string>, seed: string): string
  var used = join(lines, "\n")
  var h = sha256(seed .. reltimestr(reltime()) .. string(rand()))
  for k in range(0, 50)
    var id = 'm-' .. h[k : k + 5]
    if stridx(used, id) < 0
      return id
    endif
  endfor
  return 'm-' .. h[0 : 9]
enddef
