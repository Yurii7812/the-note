" the-note 本体
"
" ノートの形:
"   # 題
"   context:
"   [親の題](20261201090000.md)
"
"   本文
"
"   down:
"   [子の題](20261210153012.md)
"
" context:（ふつうのノートの親）と group:（所属するグループ）は人が書く（相手がグループかで自動で振り分ける）。
" グループは先頭の YAML に type: group（ふだんは隠す。\\y で出す）。down: から下（ファイルの最後）はプログラムが書く。

" ノートの id は14桁のタイムスタンプ。index だけは index.md
let s:id_pat = '\(\d\{14}\|index\)'
" リンク [文字](ID.md) と、印へのリンク [文字](ID.md#印)
let s:link_pat = '\[\([^\]]*\)\](' . s:id_pat . '\.md\%(#\([^)]*\)\)\=)'

" ---------------------------------------------------------------- 場所

function! s:dir() abort
  return substitute(fnamemodify(expand(g:the_note_dir), ':p'), '/$', '', '')
endfunction

function! s:path(id) abort
  return s:dir() . '/' . a:id . '.md'
endfunction

function! s:is_note(path) abort
  return fnamemodify(a:path, ':p:h') ==# s:dir()
        \ && fnamemodify(a:path, ':t') =~# '^' . s:id_pat . '\.md$'
endfunction

function! s:all_ids() abort
  let l:ids = map(glob(s:dir() . '/*.md', 0, 1), 'fnamemodify(v:val, ":t:r")')
  return sort(filter(l:ids, {_, v -> v =~# '^' . s:id_pat . '$'}))
endfunction

" 開いているバッファがあればその中身、無ければファイル
function! s:read(id) abort
  let l:p = s:path(a:id)
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b)
    return s:full_lines(l:b)
  endif
  return filereadable(l:p) ? readfile(l:p) : []
endfunction

" ---------------------------------------------------------------- 読む

function! s:links_in(lines) abort
  let l:ids = []
  for l:line in a:lines
    let l:start = 0
    while 1
      let l:m = matchlist(l:line, s:link_pat, l:start)
      if empty(l:m) | break | endif
      call add(l:ids, l:m[2])
      let l:start = matchend(l:line, s:link_pat, l:start)
    endwhile
  endfor
  return l:ids
endfunction

function! s:title_in(lines, id) abort
  for l:line in a:lines
    if l:line =~# '^#\( \|$\)'
      let l:t = trim(l:line[1:])
      return l:t ==# '' ? a:id : l:t
    endif
  endfor
  return a:id
endfunction

function! s:title(id) abort
  let l:p = s:path(a:id)
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b)
    return s:title_in(getbufline(l:b, 1, 20), a:id)
  endif
  return filereadable(l:p) ? s:title_in(readfile(l:p, '', 20), a:id) : a:id
endfunction

" down: の行（最後のもの）。無ければ -1
let s:meta_pat = '^\(context\|group\|down\|backlinks\):\s*$'

" 印（### 語）のすぐ下の、関係の見出しのかたまり（context/group/down/backlinks とリンクの行）。
" i は印の行。かたまりの最後の行を返す（無ければ i）
function! s:meta_end(lines, i) abort
  let l:j = a:i + 1
  if l:j >= len(a:lines) || a:lines[l:j] !~# s:meta_pat | return a:i | endif
  while l:j + 1 < len(a:lines) && (a:lines[l:j + 1] =~# s:meta_pat || a:lines[l:j + 1] =~# '^\s*\[.*\](\(\d\{14}\|index\)\.md')
    let l:j += 1
  endwhile
  return l:j
endfunction

" k 行目が印の下のかたまりの中か（上へ空行なしでたどって ### に着くか）
function! s:in_meta(lines, k) abort
  let l:i = a:k - 1
  while l:i >= 0 && a:lines[l:i] !~# '^\s*$'
    if a:lines[l:i] =~# '^###\s\+\S' | return 1 | endif
    if a:lines[l:i] !~# s:meta_pat && a:lines[l:i] !~# '^\s*\[' | return 0 | endif
    let l:i -= 1
  endwhile
  return 0
endfunction

" 印の下のかたまりを除いた行（印の行は残す）
function! s:strip_meta(lines) abort
  let l:out = []
  let l:i = 0
  while l:i < len(a:lines)
    call add(l:out, a:lines[l:i])
    let l:i = (a:lines[l:i] =~# '^###\s\+\S' ? s:meta_end(a:lines, l:i) : l:i) + 1
  endwhile
  return l:out
endfunction

" ファイルの最後の、プログラムが書く所: down:（子）と backlinks:（バックリンク。一番うしろ）
function! s:back_start(lines) abort
  let l:i = len(a:lines) - 1
  while l:i >= 0
    if a:lines[l:i] =~# '^backlinks:\s*$' && !s:in_meta(a:lines, l:i) | return l:i | endif
    let l:i -= 1
  endwhile
  return -1
endfunction

" down: の行（backlinks: より前）。無ければ -1
function! s:down_at(lines) abort
  let l:b = s:back_start(a:lines)
  let l:i = (l:b < 0 ? len(a:lines) : l:b) - 1
  while l:i >= 0
    if a:lines[l:i] =~# '^down:\s*$' && !s:in_meta(a:lines, l:i) | return l:i | endif
    let l:i -= 1
  endwhile
  return -1
endfunction

" 本文の終わり（プログラムが書く所の始まり）。無ければ -1
function! s:down_start(lines) abort
  let l:d = s:down_at(a:lines)
  return l:d >= 0 ? l:d : s:back_start(a:lines)
endfunction

" down: の中身（backlinks: の手前まで）
function! s:down_list(lines) abort
  let l:d = s:down_at(a:lines)
  if l:d < 0 | return [] | endif
  let l:b = s:back_start(a:lines)
  return l:b < 0 ? a:lines[l:d + 1 :] : a:lines[l:d + 1 : l:b - 1]
endfunction

function! s:backs_in(lines) abort
  let l:b = s:back_start(a:lines)
  return l:b < 0 ? [] : s:links_in(a:lines[l:b + 1 :])
endfunction

" 本文（見出し・down・バックリンクを除く）にあるリンク先
function! s:body_links(lines) abort
  return uniq(sort(s:links_in(s:body_in(a:lines))))
endfunction

" id へのバックリンク（ほかのノートの本文から id か id の印へのリンク）。新しい順
function! s:backlinks_of(id) abort
  return reverse(sort(filter(s:grep('(' . a:id . '.md', 0),
        \ {_, c -> c !=# a:id && index(s:plain_links(s:body_in(s:read(c))), a:id) >= 0})))
endfunction

" 先頭の YAML（--- から --- まで）の行数。無ければ 0
function! s:yaml_len(lines) abort
  if empty(a:lines) || a:lines[0] !=# '---' | return 0 | endif
  let l:i = 1
  while l:i < len(a:lines) && l:i < 30
    if a:lines[l:i] ==# '---' | return l:i + 1 | endif
    let l:i += 1
  endwhile
  return 0
endfunction

" グループか（YAML に type: group）。index もグループとして扱う
function! s:is_group(id) abort
  if a:id ==# 'index' | return 1 | endif
  let l:lines = s:read_head(a:id)
  let l:n = s:yaml_len(l:lines)
  return l:n > 0 && index(map(l:lines[1 : l:n - 2], 'trim(v:val)'), 'type: group') >= 0
endfunction

function! s:read_head(id) abort
  let l:p = s:path(a:id)
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b)
    return s:full_lines(l:b)[: 29]
  endif
  return filereadable(l:p) ? readfile(l:p, '', 30) : []
endfunction

let s:head_pat = '^\(context\|group\|up\):\s*$'

" 親の見出しの範囲 [最初の見出しの行, 最後の行]（context: / group: / 旧 up: が続くかたまり）。
" 題（と YAML・空行）の後にだけ置ける。無ければ []
function! s:up_range(lines) abort
  let l:i = s:yaml_len(a:lines)
  while l:i < len(a:lines)
    let l:line = a:lines[l:i]
    if l:line =~# s:head_pat
      let l:j = l:i
      while l:j + 1 < len(a:lines) && a:lines[l:j + 1] !~# '^\s*$'
            \ && a:lines[l:j + 1] !~# '^down:\s*$'
        let l:j += 1
      endwhile
      return [l:i, l:j]
    endif
    if l:line !~# '^\s*$' && l:line !~# '^# '
      return []
    endif
    let l:i += 1
  endwhile
  return []
endfunction

" 親の見出しの行を作る: context:（ふつうのノート）→ group:（グループ）
" anchors: {親の ID: [印の文字, 印]}（印の子のとき、親の行は印を指す）
function! s:head_lines(ups, ...) abort
  let s:ha = a:0 ? a:1 : {}
  let l:ctx = filter(copy(a:ups), '!s:is_group(v:val)')
  let l:grp = filter(copy(a:ups), 's:is_group(v:val)')
  let l:out = []
  if !empty(l:ctx) | let l:out += ['context:'] + map(l:ctx, 's:head_link(v:val)') | endif
  if !empty(l:grp) | let l:out += ['group:'] + map(l:grp, 's:head_link(v:val)') | endif
  return l:out
endfunction

function! s:head_link(id) abort
  if has_key(s:ha, a:id)
    return '[' . s:ha[a:id][0] . '](' . a:id . '.md#' . s:ha[a:id][1] . ')'
  endif
  return s:link(a:id)
endfunction

" 親の見出しの中の、印を指すリンク
function! s:head_anchors(lines) abort
  let l:d = {}
  let l:r = s:up_range(a:lines)
  if empty(l:r) | return l:d | endif
  for l:line in a:lines[l:r[0] : l:r[1]]
    let l:m = matchlist(l:line, s:link_pat)
    if !empty(l:m) && l:m[3] !=# ''
      let l:d[l:m[2]] = [l:m[1], l:m[3]]
    endif
  endfor
  return l:d
endfunction

" 親を ups にした中身を返す（見出しを作り直す。無ければ題の下に作る）
function! s:with_ups(lines, ups) abort
  let l:lines = copy(a:lines)
  let l:head = s:head_lines(a:ups, s:head_anchors(a:lines))
  let l:r = s:up_range(l:lines)
  if !empty(l:r)
    call remove(l:lines, l:r[0], l:r[1])
    if empty(l:head)
      \" 見出しが無くなったら、続く空行も1つ外す
      if l:r[0] < len(l:lines) && l:lines[l:r[0]] =~# '^\s*$' | call remove(l:lines, l:r[0]) | endif
      return l:lines
    endif
    return extend(l:lines, l:head, l:r[0])
  endif
  if empty(l:head) | return l:lines | endif
  let l:t = match(l:lines[: 40], '^#\( \|$\)')
  let l:at = l:t < 0 ? s:yaml_len(l:lines) : l:t + 1
  if l:at >= len(l:lines) || l:lines[l:at] !~# '^\s*$'
    call add(l:head, '')
  endif
  return extend(l:lines, l:head, l:at)
endfunction

function! s:ups_in(lines) abort
  let l:r = s:up_range(a:lines)
  return empty(l:r) ? [] : s:links_in(a:lines[l:r[0] : l:r[1]])
endfunction

function! s:downs_in(lines) abort
  return s:links_in(filter(s:down_list(a:lines), '!s:is_mark_link(v:val)'))
endfunction

" 印へのリンクだけの行（[文字](ID.md#印)）
function! s:is_mark_link(line) abort
  let l:m = matchlist(a:line, s:link_pat)
  return !empty(l:m) && l:m[3] !=# ''
endfunction

" up: と down: を除いた本文
function! s:body_in(lines) abort
  let l:d = s:down_start(a:lines)
  let l:body = l:d < 0 ? copy(a:lines) : a:lines[: l:d - 1]
  let l:r = s:up_range(l:body)
  if !empty(l:r)
    call remove(l:body, l:r[0], l:r[1])
  endif
  let l:y = s:yaml_len(l:body)
  if l:y > 0 | call remove(l:body, 0, l:y - 1) | endif
  return s:strip_meta(l:body)
endfunction

" [[ID, 印の key], ...]（印を指すリンクだけ）
function! s:anchored(lines) abort
  let l:out = []
  for l:line in a:lines
    let l:start = 0
    while 1
      let l:m = matchlist(l:line, s:link_pat, l:start)
      if empty(l:m) | break | endif
      if l:m[3] !=# '' | call add(l:out, [l:m[2], s:anchor_key(l:m[3])]) | endif
      let l:start = matchend(l:line, s:link_pat, l:start)
    endwhile
  endfor
  return l:out
endfunction

" 印を指さないリンクだけ
function! s:plain_links(lines) abort
  let l:out = []
  for l:line in a:lines
    let l:start = 0
    while 1
      let l:m = matchlist(l:line, s:link_pat, l:start)
      if empty(l:m) | break | endif
      if l:m[3] ==# '' | call add(l:out, l:m[2]) | endif
      let l:start = matchend(l:line, s:link_pat, l:start)
    endwhile
  endfor
  return l:out
endfunction

" id の印ごとの関係 {印の key: {'context': [], 'group': [], 'down': [], 'backlinks': []}}
"   context/group … その印を down に載せているノート/グループ
"   down          … 親の見出しでその印を指す子
"   backlinks     … 本文でその印へリンクしているノート
function! s:mark_rel(id) abort
  let l:rel = {}
  for l:c in s:grep('(' . a:id . '.md#', 0)
    if l:c ==# a:id | continue | endif
    let l:cl = s:read(l:c)
    let l:r = s:up_range(l:cl)
    let l:parts = [['down', empty(l:r) ? [] : l:cl[l:r[0] : l:r[1]]],
          \ [s:is_group(l:c) ? 'group' : 'context', s:down_list(l:cl)],
          \ ['backlinks', s:body_in(l:cl)]]
    for [l:kind, l:lines] in l:parts
      for [l:t, l:k] in s:anchored(l:lines)
        if l:t !=# a:id | continue | endif
        let l:e = get(l:rel, l:k, {'context': [], 'group': [], 'down': [], 'backlinks': []})
        if index(l:e[l:kind], l:c) < 0 | call add(l:e[l:kind], l:c) | endif
        let l:rel[l:k] = l:e
      endfor
    endfor
  endfor
  return l:rel
endfunction

" 印の下のかたまりで、手で書いた context/group {印の key: [ID, ...]}
function! s:mark_heads(lines) abort
  let l:d = {}
  let l:end = s:down_start(a:lines)
  let l:i = 0
  while l:i < (l:end < 0 ? len(a:lines) : l:end)
    let l:t = s:mark_text(a:lines[l:i])
    if l:t !=# '' && !s:in_meta(a:lines, l:i)
      let l:e = s:meta_end(a:lines, l:i)
      let l:ids = []
      let l:on = 0
      for l:line in a:lines[l:i + 1 : l:e]
        if l:line =~# s:meta_pat
          let l:on = l:line =~# '^\(context\|group\):'
        elseif l:on
          let l:ids += s:links_in([l:line])
        endif
      endfor
      let l:d[s:anchor_key(l:t)] = [l:t, uniq(sort(l:ids))]
      let l:i = l:e
    endif
    let l:i += 1
  endwhile
  return l:d
endfunction

" 印の下に関係を書く（rel が無い印は、今あるまま）
function! s:put_mark_meta(lines, rel) abort
  let l:end = s:down_start(a:lines)
  let l:end = l:end < 0 ? len(a:lines) : l:end
  let l:out = []
  let l:i = 0
  while l:i < len(a:lines)
    let l:line = a:lines[l:i]
    let l:t = l:i < l:end ? s:mark_text(l:line) : ''
    if l:t ==# '' || s:in_meta(a:lines, l:i)
      call add(l:out, l:line)
      let l:i += 1
      continue
    endif
    let l:e = s:meta_end(a:lines, l:i)
    let l:r = get(a:rel, s:anchor_key(l:t), {})
    let l:block = []
    for l:kind in ['context', 'group', 'down', 'backlinks']
      let l:ids = filter(copy(get(l:r, l:kind, [])), 's:exists(v:val)')
      if !empty(l:ids)
        let l:block += [l:kind . ':'] + map(reverse(sort(l:ids)), 's:link(v:val)')
      endif
    endfor
    call add(l:out, l:line)
    let l:out += l:block
    if !empty(l:block) && l:e + 1 < len(a:lines) && a:lines[l:e + 1] !~# '^\s*$'
      call add(l:out, '')
    endif
    let l:i = l:e + 1
  endwhile
  return l:out
endfunction

" 印の下の context/group を手で足した・外したら、相手の down に印を載せる・外す
function! s:sync_mark_heads(id, old, new) abort
  for [l:k, l:v] in items(a:new)
    let l:was = get(a:old, l:k, [l:v[0], []])[1]
    for l:t in l:v[1]
      if index(l:was, l:t) < 0 && l:t !=# a:id && s:exists(l:t)
        call s:list_mark(l:t, a:id, l:v[0])
      endif
    endfor
  endfor
  for [l:k, l:v] in items(a:old)
    let l:now = get(a:new, l:k, [l:v[0], []])[1]
    for l:t in l:v[1]
      if index(l:now, l:t) < 0 && s:exists(l:t)
        call s:unlist_mark(l:t, a:id, l:k)
      endif
    endfor
  endfor
endfunction

function! s:unlist_mark(target, id, key) abort
  let l:lines = s:read(a:target)
  let l:new = filter(copy(l:lines), {i, l -> !(index(s:anchored([l]), [a:id, a:key]) >= 0 && l =~# '^\s*\[' && s:links_in([l]) ==# [a:id] && !s:in_meta(l:lines, i))})
  if l:new !=# l:lines | call s:store(a:target, l:new) | endif
endfunction

" ---------------------------------------------------------------- 探す

" 文字列を含むノートの id（rg が無ければ全部読む）
function! s:grep(text, whole_line) abort
  if executable('rg')
    let l:cmd = 'rg -l -F --no-messages -g "*.md" ' . (a:whole_line ? '-x ' : '')
          \ . '-- ' . shellescape(a:text) . ' ' . shellescape(s:dir())
    let l:ids = map(systemlist(l:cmd), 'fnamemodify(v:val, ":t:r")')
  else
    let l:ids = []
    for l:id in s:all_ids()
      for l:line in readfile(s:path(l:id))
        if a:whole_line ? l:line ==# a:text : stridx(l:line, a:text) >= 0
          call add(l:ids, l:id)
          break
        endif
      endfor
    endfor
  endif
  return sort(filter(l:ids, {_, v -> v =~# '^' . s:id_pat . '$'}))
endfunction

" up に id を書いているノート（作った順）
function! s:children(id) abort
  return reverse(filter(s:grep('(' . a:id . '.md', 0),
        \ {_, c -> c !=# a:id && s:plain_child(s:read(c), a:id)}))
endfunction

" 親の見出しで id そのもの（印でなく）を指しているか
function! s:plain_child(lines, id) abort
  let l:r = s:up_range(a:lines)
  return !empty(l:r) && index(s:plain_links(a:lines[l:r[0] : l:r[1]]), a:id) >= 0
endfunction

function! s:find_by_title(title) abort
  for l:id in s:grep('# ' . a:title, 1)
    if s:title(l:id) ==# a:title
      return l:id
    endif
  endfor
  return ''
endfunction

" ---------------------------------------------------------------- 書く

function! s:link(id) abort
  return '[' . s:title(a:id) . '](' . a:id . '.md)'
endfunction

function! s:exists(id) abort
  return a:id ==# 'index' || filereadable(s:path(a:id))
endfunction

" 無いノートへのリンクを消す（down: より上）。リンクだけの行は行ごと、文の中のリンクは文字だけ残す
function! s:drop_dead(lines) abort
  let l:d = s:down_start(a:lines)
  let l:end = l:d < 0 ? len(a:lines) : l:d
  let l:out = []
  for l:i in range(len(a:lines))
    let l:line = a:lines[l:i]
    if l:i < l:end && l:line =~# s:link_pat
      let l:dead = filter(s:links_in([l:line]), '!s:exists(v:val)')
      if !empty(l:dead)
        let l:rest = substitute(l:line, s:link_pat, '\=s:exists(submatch(2)) ? submatch(0) : ""', 'g')
        if l:rest =~# '^\s*\([-*+]\|\d\+\.\)\=\s*$' | continue | endif
        let l:line = substitute(l:line, s:link_pat, '\=s:exists(submatch(2)) ? submatch(0) : submatch(1)', 'g')
      endif
    endif
    call add(l:out, l:line)
  endfor
  return l:out
endfunction

function! s:has_dead(lines) abort
  return !empty(filter(s:links_in(a:lines), '!s:exists(v:val)'))
endfunction

" up のリンクの名前を親の今の題に合わせ、down: を作り直した中身を返す
" a:1 はバックリンク（省くと今のまま）、a:2 は印の関係（s:mark_rel。省くと今のまま）
function! s:render(lines, children, ...) abort
  let l:lines = s:has_dead(a:lines) ? s:drop_dead(a:lines) : copy(a:lines)
  let l:lines = s:rescue_tail(l:lines)
  let l:lines = s:convert_marks(l:lines)
  if a:0 > 1 | let l:lines = s:put_mark_meta(l:lines, a:2) | endif
  let l:backs = a:0 && type(a:1) == v:t_list ? a:1 : s:backs_in(l:lines)
  " 親や子として出ているノートは、バックリンクに重ねて出さない
  let l:rel = a:children + s:ups_in(l:lines)
  let l:backs = filter(copy(l:backs), 'index(l:rel, v:val) < 0')
  if !empty(s:up_range(l:lines))
    let l:ups = []
    for l:u in s:ups_in(l:lines)
      if index(l:ups, l:u) < 0 | call add(l:ups, l:u) | endif
    endfor
    let l:lines = s:with_ups(l:lines, l:ups)
  endif
  let l:d = s:down_start(l:lines)
  if l:d < 0 && empty(a:children) && empty(l:backs)
    return l:lines
  endif
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$'
    call remove(l:base, -1)
  endwhile
  let l:down = s:arrange_down(s:down_list(l:lines), a:children)
  let l:out = empty(l:down) ? l:base : l:base + ['', 'down:'] + l:down
  if !empty(l:backs)
    while !empty(l:out) && l:out[-1] =~# '^\s*$' | call remove(l:out, -1) | endwhile
    let l:out += ['', 'backlinks:'] + map(copy(l:backs), 's:link(v:val)')
  endif
  return l:out
endfunction

" backlinks: の下に書いた文字（リンクでない行）は消さず、本文の最後（down: の前）へ移す
function! s:rescue_tail(lines) abort
  let l:b = s:back_start(a:lines)
  if l:b < 0 | return a:lines | endif
  let l:text = filter(a:lines[l:b + 1 :], 'v:val !~# "^\\s*$" && empty(s:links_in([v:val]))')
  if empty(l:text) | return a:lines | endif
  let l:rest = a:lines[: l:b] + filter(a:lines[l:b + 1 :], 'index(l:text, v:val) < 0')
  let l:d = s:down_start(l:rest)
  let l:base = l:rest[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  return l:base + [''] + l:text + [''] + l:rest[l:d :]
endfunction

" 印: 「語*」の行は「### 語」に。印の上と下は空行で区切る。印へのリンクの空白は %20 に
function! s:convert_marks(lines) abort
  let l:d = s:down_start(a:lines)
  let l:end = l:d < 0 ? len(a:lines) : l:d
  let l:r = s:up_range(a:lines)
  let l:t = match(a:lines, '^# ')
  let l:out = []
  let l:code = 0
  for l:i in range(len(a:lines))
    let l:line = a:lines[l:i]
    if l:line =~# '^\s*```' | let l:code = !l:code | endif
    let l:body = l:i < l:end && l:i >= s:yaml_len(a:lines) && l:i != l:t && !l:code
          \ && (empty(l:r) || l:i < l:r[0] || l:i > l:r[1])
    if l:body && l:line =~# '\S\*\s*$' && l:line !~# '\*\*\s*$' && l:line !~# '^\s*\([-+*>|#]\|\d\+\.\)'
      let l:line = '### ' . trim(substitute(l:line, '\*\s*$', '', ''))
    endif
    if l:line =~# s:link_pat
      let l:line = substitute(l:line, s:link_pat, '\=submatch(3) =~# " " ? "[" . submatch(1) . "](" . submatch(2) . ".md#" . substitute(submatch(3), " ", "%20", "g") . ")" : submatch(0)', 'g')
    endif
    let l:mark = l:body && l:line =~# '^###\s\+\S'
    if l:mark && !empty(l:out) && l:out[-1] !~# '^\s*$' && l:out[-1] !~# '^\(context\|group\|up\):$' && l:out[-1] !~# '^# '
      call add(l:out, '')
    endif
    call add(l:out, l:line)
    if l:mark && l:i + 1 < len(a:lines) && a:lines[l:i + 1] !~# '^\s*$' && a:lines[l:i + 1] !~# s:meta_pat
      call add(l:out, '')
    endif
  endfor
  return l:out
endfunction

" 新しい子を down のどこに入れるか（空行で区切ったかたまりで考える）:
"   グループ → グループだけのかたまり（「まとめ一覧」「日記」だけのかたまりは除く）の先頭。
"             無ければ、ノートのかたまりの上に新しいかたまりを作る
"   ノート   → ノートのあるかたまり（最後のもの）の先頭。無ければ一番下に新しいかたまり
function! s:place_new(tidy, id, ...) abort
  let l:link = a:0 ? a:1 : s:link(a:id)
  let l:blocks = []
  let l:i = 0
  while l:i < len(a:tidy)
    if a:tidy[l:i] =~# '^\s*$' | let l:i += 1 | continue | endif
    let l:j = l:i
    while l:j + 1 < len(a:tidy) && a:tidy[l:j + 1] !~# '^\s*$' | let l:j += 1 | endwhile
    let l:ids = s:links_in(a:tidy[l:i : l:j])
    call add(l:blocks, {'start': l:i, 'ids': l:ids,
          \ 'special': !empty(l:ids) && empty(filter(copy(l:ids), '!s:is_special(v:val)')),
          \ 'notes': !empty(filter(copy(l:ids), '!s:is_group(v:val) && !s:is_special(v:val)'))})
    let l:i = l:j + 1
  endwhile
  let l:notes = filter(copy(l:blocks), 'v:val.notes')
  if !a:0 && s:is_group(a:id)
    " グループを含むかたまり（まとめ一覧・日記だけのものは除く）の先頭。index ではマニュアルと同じかたまりでよい
    let l:gb = filter(copy(l:blocks), '!v:val.special && len(filter(copy(v:val.ids), "s:is_group(v:val)")) > 0')
    if !empty(l:gb)
      call insert(a:tidy, l:link, l:gb[0].start)
    elseif !empty(l:notes)
      call extend(a:tidy, [l:link, ''], l:notes[-1].start)
    else
      call extend(a:tidy, (empty(a:tidy) ? [] : ['']) + [l:link])
    endif
  else
    if !empty(l:notes)
      let l:at = l:notes[-1].start
      while l:at < len(a:tidy) && s:is_diary_line(a:tidy[l:at]) | let l:at += 1 | endwhile
      call insert(a:tidy, l:link, l:at)
    else
      call extend(a:tidy, (empty(a:tidy) ? [] : ['']) + [l:link])
    endif
  endif
endfunction

" 「まとめ一覧」と「日記」は、かたまりを決めるときに特別扱い
function! s:is_special(id) abort
  let l:t = s:title(a:id)
  return l:t ==# '日記'
endfunction

function! s:is_diary_line(line) abort
  let l:ids = s:links_in([a:line])
  return !empty(l:ids) && s:title(l:ids[0]) ==# '日記'
endfunction

" down: の中身。並びは人が決める（勝手に並べ替えない）:
"   ・今ある行と空行はそのまま。名前だけ相手の題に合わせる
"   ・子でなくなったノートの行だけ消す
"   ・新しい子は、一番下のかたまり（空行で区切った最後のかたまり）の先頭に入れる
"   ・リンクの無い行（見出しなど）も残す
function! s:arrange_down(old, children) abort
  let l:kept = []
  let l:have = []
  let l:marks = {}
  for l:line in a:old
    let l:ids = s:links_in([l:line])
    if empty(l:ids)
      call add(l:kept, l:line)
    elseif s:is_mark_link(l:line)
      " グループに載せた印は、そのまま残す（同じものは1つに・元のノートが無ければ消す）
      if s:exists(l:ids[0]) && !has_key(l:marks, l:line)
        call add(l:kept, l:line)
        let l:marks[l:line] = 1
      endif
    elseif index(a:children, l:ids[0]) >= 0 && index(l:have, l:ids[0]) < 0
      call add(l:kept, substitute(l:line, s:link_pat, '\=s:link(submatch(2))', 'g'))
      call add(l:have, l:ids[0])
    endif
  endfor
  " 空行を整える（先頭と最後の空行を外し、続く空行は1つに）
  let l:tidy = []
  for l:line in l:kept
    if l:line =~# '^\s*$' && (empty(l:tidy) || l:tidy[-1] =~# '^\s*$')
      continue
    endif
    call add(l:tidy, l:line)
  endfor
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$'
    call remove(l:tidy, -1)
  endwhile
  " 古いものから順に入れる（どれも、かたまりの先頭に入るので、新しいものが上になる）
  for l:c in reverse(filter(copy(a:children), 'index(l:have, v:val) < 0'))
    call s:place_new(l:tidy, l:c)
  endfor
  " リンクが1つも無ければ down: ごと外す
  return empty(filter(copy(l:tidy), '!empty(s:links_in([v:val]))')) ? [] : l:tidy
endfunction

" バッファの中身を、違う所だけ置き換える
function! s:set_buffer(buf, new) abort
  let l:new = a:new
  let l:y = s:yaml_len(l:new)
  if l:y > 0 && !getbufvar(a:buf, 'the_note_show_yaml', 0)
    call setbufvar(a:buf, 'the_note_yaml', l:new[: l:y - 1])
    let l:new = l:new[l:y :]
  endif
  call s:set_buffer_lines(a:buf, l:new)
endfunction

function! s:set_buffer_lines(buf, new) abort
  let l:old = getbufline(a:buf, 1, '$')
  let l:i = 0
  while l:i < len(l:old) && l:i < len(a:new) && l:old[l:i] ==# a:new[l:i]
    let l:i += 1
  endwhile
  if l:i < len(l:old)
    silent call deletebufline(a:buf, l:i + 1, '$')
  endif
  if l:i < len(a:new)
    if l:i == 0
      call setbufline(a:buf, 1, a:new)
    else
      call appendbufline(a:buf, l:i, a:new[l:i :])
    endif
  endif
endfunction

" 別のノートの down: を作り直す
function! s:update(id) abort
  let l:p = s:path(a:id)
  if !filereadable(l:p) | return | endif
  let l:old = s:read(a:id)
  let l:new = s:render(l:old, s:children(a:id), s:backlinks_of(a:id), s:mark_rel(a:id))
  if l:new ==# l:old | return | endif
  call s:store(a:id, l:new)
endfunction

function! s:store(id, new) abort
  let l:p = s:path(a:id)
  let l:new = a:new
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b) && getbufvar(l:b, '&modified')
    " 書きかけのバッファはバッファだけ直す（保存は利用者がする）
    call s:set_buffer(l:b, l:new)
  else
    call writefile(l:new, l:p)
    if l:b > 0 && bufloaded(l:b)
      " Vim の中の中身もそろえる（隠れているノートは、すぐには読み直されないため）
      call s:set_buffer(l:b, l:new)
      call setbufvar(l:b, '&modified', 0)
      call setbufvar(l:b, 'the_note_ups', s:ups_in(l:new))
      call setbufvar(l:b, 'the_note_downs', s:downs_in(l:new))
      " 書いたファイルを Vim に読み直させる。しないと次の保存で
      " 「読み込んだあとにファイルが変わりました。上書きしますか (y/n)?」と聞かれる
      call setbufvar(l:b, '&autoread', 1)
      silent execute 'checktime' l:b
    endif
  endif
endfunction

" ---------------------------------------------------------------- 保存のとき

function! the_note#setup() abort
  let l:p = expand('<afile>:p')
  if !s:is_note(l:p) | return | endif
  let b:the_note_ups = s:ups_in(getline(1, '$'))
  let b:the_note_downs = s:downs_in(getline(1, '$'))
  let b:the_note_links = s:body_links(getline(1, '$'))
  let b:the_note_mark_heads = s:mark_heads(getline(1, '$'))
  let b:the_note_title = s:title_in(getline(1, 20), expand('<afile>:t:r'))
  nnoremap <buffer><silent> <Leader>n :call the_note#new_note()<CR>
  nnoremap <buffer><silent> <Leader>l :call the_note#insert_link()<CR>
  xnoremap <buffer><silent> <Leader>l :<C-u>call the_note#link_selection()<CR>
  nnoremap <buffer><silent> <Leader>k :call the_note#link_here()<CR>
  xnoremap <buffer><silent> <Leader>k :<C-u>call the_note#link_selection(1)<CR>
  nnoremap <buffer><silent> <Leader>f :call the_note#find()<CR>
  nnoremap <buffer><silent> <Leader>t :call the_note#panel_toggle()<CR>
  nnoremap <buffer><silent> nt        :call the_note#retitle(0)<CR>
  nnoremap <buffer><silent> <Leader>p :call the_note#paste_links()<CR>
  nnoremap <buffer><silent> yn        :call the_note#yank_link()<CR>
  nnoremap <buffer><silent> nT        :call the_note#retitle(1)<CR>
  nnoremap <buffer><silent> <Tab>     :call the_note#jump_link(1)<CR>
  nnoremap <buffer><silent> <S-Tab>   :call the_note#jump_link(0)<CR>
  nnoremap <buffer><silent> <BS>      :call the_note#go_back()<CR>
  nnoremap <buffer><silent> <Leader>. :call the_note#go_forward()<CR>
  nnoremap <buffer><silent> _         :call the_note#go_previous()<CR>
  nnoremap <buffer><silent> <CR>      :call the_note#follow()<CR>
  nnoremap <buffer><silent> <Leader>? :call the_note#help()<CR>
  nnoremap <buffer><silent> <Leader>a :call the_note#orphans()<CR>
  nnoremap <buffer><silent> <Leader>g :call the_note#new_group()<CR>
  nnoremap <buffer><silent> <Leader>y :call the_note#toggle_yaml()<CR>
  nnoremap <buffer><silent> gs        :call the_note#browse_open()<CR>
  nnoremap <buffer><silent> <Leader>m :call the_note#browse_marks()<CR>
  nnoremap <buffer><silent> <Leader>j :call the_note#journal()<CR>
  nnoremap <buffer><silent> <C-t>     a<C-r>=strftime('%H:%M ')<CR>
  inoremap <buffer>         <C-t>     <C-r>=strftime('%H:%M ')<CR>
  inoremap <buffer>         <C-d>     <C-r>=strftime('%Y-%m-%d')<CR>
  nnoremap <buffer><silent> <Leader>D a<C-r>=strftime('%Y-%m-%d')<CR><Esc>
  nnoremap <buffer><silent> zw        :call the_note#write_at_end()<CR>
  nnoremap <buffer><silent> mx        :call the_note#toggle_check()<CR>
  nnoremap <buffer><silent> mg        :call the_note#mark_to_group()<CR>
  nnoremap <buffer><silent> rg        :call the_note#grep_body()<CR>
  xnoremap <buffer><silent> mx        :call the_note#toggle_check()<CR>
  inoremap <buffer><expr>   <CR>      the_note#insert_cr()
  nnoremap <buffer><silent> <Leader>v :call the_note#paste_clipboard('p')<CR>
  nnoremap <buffer><silent> <Leader>V :call the_note#paste_clipboard('P')<CR>
  " ノート操作は g で統一。旧 Leader キーは互換のため残す（\d だけ廃止）。
  nnoremap <buffer><silent> gn :call the_note#new_note()<CR>
  nnoremap <buffer><silent> gl :call the_note#insert_link()<CR>
  xnoremap <buffer><silent> gl :<C-u>call the_note#link_selection()<CR>
  nnoremap <buffer><silent> gk :call the_note#link_here()<CR>
  xnoremap <buffer><silent> gk :<C-u>call the_note#link_selection(1)<CR>
  nnoremap <buffer><silent> gm :call the_note#browse_marks()<CR>
  nnoremap <buffer><silent> gc :call the_note#mark_to_group()<CR>
  nnoremap <buffer><silent> gr :call the_note#grep_body()<CR>
  nnoremap <buffer><silent> gt :call the_note#new_group()<CR>
  nnoremap <buffer><silent> gp :call the_note#paste_links()<CR>
  nnoremap <buffer><silent> gy :call the_note#toggle_yaml()<CR>
  nnoremap <buffer><silent> g. :call the_note#go_forward()<CR>
  nnoremap <buffer><silent> gY :call the_note#yank_link()<CR>
  nnoremap <buffer><silent> gP :call the_note#panel_toggle()<CR>
  nnoremap <buffer><silent> gx :call the_note#open#current()<CR>
  nnoremap <buffer><silent> zl        :call the_note#rename_link(0)<CR>
  nnoremap <buffer><silent> zL        :call the_note#rename_link(1)<CR>
  " スワップは作らず、こまめに自動で保存する。外（AI など）で書き換えられたら黙って読み直す
  setlocal noswapfile autoread
  augroup the_note_buffer
    autocmd! * <buffer>
    autocmd BufWritePre  <buffer> call s:before_write() | call s:yaml_put_back()
    autocmd BufWritePost <buffer> call s:yaml_take_out() | call s:after_write()
    " nested: 自動保存でも BufWritePre/Post（YAML と関係の同期）を必ず通す
    autocmd TextChanged,TextChangedI,TextChangedP <buffer> call s:schedule_autosave()
    autocmd InsertLeave,BufLeave,WinLeave,FocusLost <buffer> nested call s:autosave()
    autocmd BufUnload <buffer> call s:cancel_autosave(str2nr(expand('<abuf>')))
    autocmd FocusGained,BufEnter,CursorHold <buffer> silent! checktime
    autocmd FileChangedShellPost,BufEnter <buffer> call s:hide_yaml()
  augroup END
  call the_note#syntax()
  call s:hide_yaml()
  " 無いノートへのリンクは、開いたときに消す（あとで自動で保存される）
  if s:has_dead(getline(1, '$'))
    let l:new = s:render(s:full_lines(bufnr('%')), s:children(expand('<afile>:t:r')), s:backlinks_of(expand('<afile>:t:r')), s:mark_rel(expand('<afile>:t:r')))
    call writefile(l:new, expand('<afile>:p'))
    call s:set_buffer(bufnr('%'), l:new)
    setlocal nomodified
  endif
endfunction

" \?  ショートカットの一覧（README の表から作る）
let s:root = expand('<sfile>:p:h:h')
function! the_note#help() abort
  let l:lines = []
  for l:l in readfile(s:root . '/README.md')
    if l:l =~# '^## '
      call add(l:lines, '') | call add(l:lines, l:l[3:])
    elseif l:l =~# '^| `'
      let l:c = map(split(l:l, '\s*|\s*'), 'v:val')
      if len(l:c) >= 2
        call add(l:lines, printf('  %-18s %s', substitute(l:c[0], '`', '', 'g'), substitute(l:c[1], '`', '', 'g')))
      endif
    endif
  endfor
  " 表の無い見出しは除く
  let l:out = []
  for l:i in range(len(l:lines))
    if l:lines[l:i] !~# '^  ' && l:lines[l:i] !=# ''
      if l:i + 1 < len(l:lines) && l:lines[l:i + 1] =~# '^  '
        call extend(l:out, ['', l:lines[l:i]])
      endif
    elseif l:lines[l:i] =~# '^  '
      call add(l:out, l:lines[l:i])
    endif
  endfor
  call popup_create(l:out[1:], {'title': ' ショートカット（j/k で動く・ほかのキーで閉じる） ',
        \ 'border': [], 'padding': [0, 1, 0, 1], 'maxheight': &lines - 4, 'minwidth': 50,
        \ 'scrollbar': 1, 'mapping': 0, 'filter': function('s:help_filter')})
endfunction

function! s:help_filter(win, key) abort
  if a:key ==# 'j' || a:key ==# "\<Down>"
    call win_execute(a:win, "normal! \<C-e>")
  elseif a:key ==# 'k' || a:key ==# "\<Up>"
    call win_execute(a:win, "normal! \<C-y>")
  else
    call popup_close(a:win)
  endif
  return 1
endfunction

function! s:before_write() abort
  let l:id = expand('<afile>:t:r')
  let l:old = getline(1, '$')
  " down に手で書き足したリンクは、相手の up に自分を書いて本当の子にする
  let l:known = get(b:, 'the_note_downs', [])
  for l:c in s:downs_in(l:old)
    if index(l:known, l:c) < 0 && l:c !=# l:id && filereadable(s:path(l:c))
      let l:cl = s:read(l:c)
      let l:cn = s:add_ups(l:cl, [l:id])
      if l:cn !=# l:cl | call s:store(l:c, l:cn) | endif
    endif
  endfor
  " 印の下の context/group を手で変えたら、相手に載せる・外す
  let l:heads = s:mark_heads(l:old)
  call s:sync_mark_heads(l:id, get(b:, 'the_note_mark_heads', l:heads), l:heads)
  let b:the_note_mark_heads = l:heads
  let l:new = s:render(l:old, s:children(l:id), s:backlinks_of(l:id), s:mark_rel(l:id))
  if l:new !=# l:old
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
  endif
endfunction

function! s:after_write() abort
  let l:id = expand('<afile>:t:r')
  let l:new_ups = s:ups_in(getline(1, '$'))
  let l:old_ups = get(b:, 'the_note_ups', [])
  " 外した親・足した親・題が変わったかもしれない親を全部作り直す
  for l:p in uniq(sort(l:old_ups + l:new_ups))
    if l:p !=# l:id
      call s:update(l:p)
    endif
  endfor
  let l:new_links = s:body_links(getline(1, '$'))
  let l:old_links = get(b:, 'the_note_links', l:new_links)
  for l:t in uniq(sort(filter(copy(l:old_links), 'index(l:new_links, v:val) < 0') + filter(copy(l:new_links), 'index(l:old_links, v:val) < 0')))
    if l:t !=# l:id | call s:update(l:t) | endif
  endfor
  let b:the_note_links = l:new_links
  let b:the_note_ups = l:new_ups
  let b:the_note_downs = s:downs_in(getline(1, '$'))
  let l:title = s:title_in(getline(1, 20), l:id)
  let l:old_title = get(b:, 'the_note_title', l:title)
  if l:title !=# l:old_title
    call s:retitle_links(l:id, l:old_title, l:title)
  endif
  let b:the_note_title = l:title
  call the_note#panel_refresh()
endfunction

" 題が変わったとき: ほかのノートの [古い題](id.md) を [新しい題](id.md) に。
" 自分で別の名前を付けたリンクはそのまま。up と down は名前ごと作り直す
function! s:retitle_links(id, old, new) abort
  let l:from = '\V[' . escape(a:old, '\') . '](' . a:id . '.md)'
  let l:to = escape('[' . a:new . '](' . a:id . '.md)', '\&~')
  for l:c in s:grep('(' . a:id . '.md)', 0)
    if l:c ==# a:id | continue | endif
    let l:old = s:read(l:c)
    let l:new = map(copy(l:old), {_, v -> v =~# '^###\s\+' . s:link_pat . '
    let l:new = s:render(l:new, s:downs_in(l:new))
    if l:new !=# l:old
      call s:store(l:c, l:new)
    endif
  endfor
endfunction

" nt: 空から題を入れる / nT: 今の題を残して直す
function! the_note#retitle(keep) abort
  let l:id = expand('%:t:r')
  let l:cur = s:title_in(getline(1, 20), l:id)
  let l:t = trim(input('題: ', a:keep && l:cur !=# l:id ? l:cur : ''))
  redraw
  if l:t ==# '' || l:t ==# l:cur | return | endif
  call the_note#set_title(l:t)
endfunction

function! the_note#set_title(title) abort
  let l:lnum = 0
  for l:i in range(1, min([line('$'), 20]))
    if getline(l:i) =~# '^#\( \|$\)'
      let l:lnum = l:i
      break
    endif
  endfor
  if l:lnum
    call setline(l:lnum, '# ' . a:title)
  else
    call append(0, '# ' . a:title)
  endif
  silent write
endfunction

" ---------------------------------------------------------------- 作る・開く

function! s:new_id() abort
  let l:t = localtime()
  while filereadable(s:path(strftime('%Y%m%d%H%M%S', l:t)))
    let l:t += 1
  endwhile
  return strftime('%Y%m%d%H%M%S', l:t)
endfunction

function! s:create(title, parent, ...) abort
  if !isdirectory(s:dir())
    call mkdir(s:dir(), 'p')
  endif
  let l:id = s:new_id()
  let l:lines = (a:0 && a:1 ? ['---', 'type: group', '---'] : []) + ['# ' . a:title]
  if a:parent !=# ''
    " a:2 は印の文字（印の子）
    let l:lines += s:head_lines([a:parent], a:0 > 1 && a:2 !=# ''
          \ ? {a:parent: [substitute(a:2, '[][]', '', 'g'), s:anchor(a:2)]} : {})
  endif
  call writefile(l:lines + ['', ''], s:path(l:id))
  if a:parent !=# ''
    call s:update(a:parent)
  endif
  return l:id
endfunction

" 開く。今のノートを「戻る」の履歴に積む（how='back'/'forward' は履歴を辿るとき）
function! s:open(id, ...) abort
  let l:how = a:0 ? a:1 : ''
  if &modified && expand('%:p') !=# ''
    silent update
  endif
  let l:cur = s:is_note(expand('%:p')) ? expand('%:t:r') : ''
  execute 'edit' fnameescape(s:path(a:id))
  if l:cur ==# '' || l:cur ==# a:id | return | endif
  let w:the_note_back = get(w:, 'the_note_back', [])
  let w:the_note_fwd = get(w:, 'the_note_fwd', [])
  if l:how ==# 'back'
    call add(w:the_note_fwd, l:cur)
  else
    call add(w:the_note_back, l:cur)
    if l:how ==# '' | let w:the_note_fwd = [] | endif
  endif
endfunction

" ⌫ 戻る / \. 戻るを戻す
function! the_note#go_back() abort
  call s:walk('the_note_back', 'back')
endfunction

function! the_note#go_forward() abort
  call s:walk('the_note_fwd', 'forward')
endfunction

function! s:walk(var, how) abort
  let l:list = get(w:, a:var, [])
  while !empty(l:list) && !filereadable(s:path(l:list[-1]))
    call remove(l:list, -1)
  endwhile
  if empty(l:list)
    echo a:how ==# 'back' ? 'これより前はありません' : 'これより先はありません'
    return
  endif
  call s:open(remove(l:list, -1), a:how)
endfunction

" _ 直前のノートと往復
function! the_note#go_previous() abort
  let l:list = get(w:, 'the_note_back', [])
  if empty(l:list)
    echo '直前のノートはありません'
    return
  endif
  call s:open(l:list[-1])
endfunction

" Tab / Shift+Tab 次の / 前のリンクへ
function! the_note#jump_link(forward) abort
  if search(s:link_pat, a:forward ? 'w' : 'bw') == 0
    echo 'リンクがありません'
  endif
endfunction

" with_link = 1 なら、カーソル行の直下にリンクも入れる（\h）
" 題は聞かない（あとで nt / nT で付ける）。題を渡せばそれを使う（試験用）
" \g  今のノートの下にグループ（本文を書かないノート）を作る
function! the_note#new_group() abort
  let l:self = expand('%:t:r')
  let l:parent = s:is_group(l:self) && l:self !=# 'index' && s:title(l:self) !=# '日記' ? l:self : s:topic_root()
  let l:id = s:create('', l:parent, 1)
  call s:open(l:id)
  call s:goto_body_end()
  echo 'グループを作りました。題は nt で'
endfunction

" :TheNoteGroup  今のノートをグループにする / やめる
function! the_note#toggle_group() abort
  let l:id = expand('%:t:r')
  let l:lines = s:full_lines(bufnr('%'))
  let l:n = s:yaml_len(l:lines)
  if s:is_group(l:id) && l:id !=# 'index'
    let l:yaml = filter(l:lines[1 : l:n - 2], 'trim(v:val) !=# "type: group"')
    let l:new = (empty(l:yaml) ? [] : ['---'] + l:yaml + ['---']) + l:lines[l:n :]
    let l:msg = 'グループをやめました'
  elseif l:n > 0
    let l:new = l:lines[: l:n - 2] + ['type: group'] + l:lines[l:n - 1 :]
    let l:msg = 'グループにしました'
  else
    let l:new = ['---', 'type: group', '---'] + l:lines
    let l:msg = 'グループにしました'
  endif
  if !get(b:, 'the_note_show_yaml', 0)
    let b:the_note_yaml = []
  endif
  call s:set_buffer(bufnr('%'), l:new)
  silent write
  " 子の context: / group: を振り分け直す
  for l:c in s:children(l:id)
    call s:update(l:c)
  endfor
  echo l:msg
endfunction

" 先頭の YAML は画面から外して b:the_note_yaml に覚える（一切表示しない）。保存のときだけファイルに戻す。\y で出す・隠す
function! s:full_lines(buf) abort
  let l:lines = getbufline(a:buf, 1, '$')
  " 読み直したばかりで YAML がバッファにあるときは、覚えている方を足さない
  if s:yaml_len(l:lines[: 30]) > 0 | return l:lines | endif
  return getbufvar(a:buf, 'the_note_yaml', []) + l:lines
endfunction

" 履歴に残さず、変更の印も変えずに、バッファの行を書き換える
function! s:quiet(cmd) abort
  let l:mod = &l:modified
  let l:ul = &l:undolevels
  setlocal undolevels=-1
  execute a:cmd
  let &l:undolevels = l:ul
  let &l:modified = l:mod
endfunction

function! s:hide_yaml() abort
  if get(b:, 'the_note_show_yaml', 0) | return | endif
  let l:n = s:yaml_len(getline(1, 30))
  if l:n == 0 | return | endif
  let b:the_note_yaml = getline(1, l:n)
  call s:quiet('silent 1,' . l:n . 'delete _')
endfunction

function! s:yaml_put_back() abort
  let l:y = get(b:, 'the_note_yaml', [])
  if empty(l:y) || get(b:, 'the_note_show_yaml', 0) || s:yaml_len(getline(1, 30)) > 0 | return | endif
  let b:the_note_view = winsaveview()
  silent! undojoin
  call append(0, l:y)
endfunction

function! s:yaml_take_out() abort
  if !exists('b:the_note_view') | return | endif
  let l:n = len(get(b:, 'the_note_yaml', []))
  if l:n > 0 && s:yaml_len(getline(1, 30)) == l:n
    silent! undojoin
    silent execute '1,' . l:n . 'delete _'
  endif
  setlocal nomodified
  call winrestview(b:the_note_view)
  unlet b:the_note_view
endfunction

function! the_note#toggle_yaml() abort
  if get(b:, 'the_note_show_yaml', 0)
    let b:the_note_show_yaml = 0
    call s:hide_yaml()
    echo 'YAML を隠す'
  else
    let b:the_note_show_yaml = 1
    let l:y = get(b:, 'the_note_yaml', [])
    let b:the_note_yaml = []
    let s:tmp = l:y
    if !empty(l:y) | call s:quiet('call append(0, s:tmp)') | endif
    echo empty(l:y) ? 'YAML はありません' : 'YAML を表示'
  endif
endfunction

" \o  どこにも所属しないノートを作る（あとで \a から、または AI がつなぐ）
function! the_note#new_orphan() abort
  let l:id = s:create('', '')
  call s:open(l:id)
  call the_note#write_at_end()
endfunction

" \h は関係も聞く（d: 子 / u: 親 / o: 本文のリンクだけ。Enter は d）。a:2 で関係を渡せば聞かない
" \n  何を作るか聞く: Enter 子 / m 印の子 / h 子＋この下にリンク / u 親 / o 本文のリンクだけ
function! the_note#new_note() abort
  echo '作る  Enter: 子  m: 印の子  h: 子＋この下にリンク  u: 親  o: 本文のリンクだけ  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\r" || l:c ==# "\<CR>" || l:c ==# 'd'
    call the_note#new_child(0, '', 'd')
  elseif l:c ==# 'h'
    call the_note#new_child(1, '', 'd')
  elseif l:c ==# 'u' || l:c ==# 'o'
    call the_note#new_child(1, '', l:c)
  elseif l:c ==# 'm'
    call s:pick_mark()
  else
    echo 'やめました'
  endif
endfunction

" このノートの印から選ぶ（カーソルより上で一番近い印が先頭）
function! s:pick_mark() abort
  let l:marks = []
  let l:near = -1
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(1, l:d < 0 ? line('$') : l:d)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# ''
      call add(l:marks, [string(l:n), '・' . l:t])
      if l:n <= line('.') | let l:near = len(l:marks) - 1 | endif
    endif
  endfor
  if empty(l:marks)
    echo 'このノートに印がありません（行の最後に * で印）'
    return
  endif
  let l:items = reverse(copy(l:marks))
  if l:near >= 0
    call filter(l:items, 'v:val[0] !=# l:marks[l:near][0]')
    call insert(l:items, l:marks[l:near])
  endif
  call s:pick('どの印の子: ', {n -> the_note#new_mark_child(str2nr(n))}, l:items)
endfunction

" lnum の印の子を作る（親の行は [印](ID.md#印)）
function! the_note#new_mark_child(lnum, ...) abort
  let l:t = s:mark_text(getline(a:lnum))
  if l:t ==# '' | return | endif
  let l:id = s:create(a:0 ? a:1 : '', expand('%:t:r'), 0, l:t)
  call s:open(l:id)
  call the_note#write_at_end()
endfunction

function! the_note#new_child(with_link, ...) abort
  let l:self = expand('%:t:r')
  let l:rel = a:0 >= 2 ? a:2 : (a:with_link && !a:0 ? s:ask_rel('d') : 'd')
  if l:rel ==# '' | return | endif
  let l:id = s:create(a:0 ? a:1 : '', l:rel ==# 'd' ? l:self : '')
  if a:with_link
    call append(s:link_anchor(), s:link(l:id))
  endif
  if l:rel ==# 'u'
    call s:relate(l:id, 'u')
  endif
  call s:open(l:id)
  " down の中に書かないよう、本文の終わりから書き始める
  call the_note#write_at_end()
endfunction

function! s:ensure_index() abort
  if !filereadable(s:path('index'))
    if !isdirectory(s:dir()) | call mkdir(s:dir(), 'p') | endif
    call writefile(['# index', '', ''], s:path('index'))
  endif
endfunction

" \i  index を開く（無ければ作る）
function! the_note#index() abort
  call s:ensure_index()
  call s:open('index')
endfunction

" 「日記」のノートに親が無ければ index の下に置く（index ができる前に作った日記のため）
function! s:diary_under_index(group) abort
  let l:lines = s:read(a:group)
  if !empty(s:ups_in(l:lines)) | return | endif
  call s:ensure_index()
  call s:store(a:group, s:add_ups(l:lines, ['index']))
  call s:update('index')
endfunction

function! the_note#diary() abort
  let l:today = strftime('%Y-%m-%d')
  let l:id = s:find_by_title(l:today)
  let l:group = s:find_by_title('日記')
  if l:group !=# ''
    call s:diary_under_index(l:group)
  endif
  if l:id ==# ''
    let l:group = s:find_by_title('日記')
    if l:group ==# ''
      call s:ensure_index()
      let l:group = s:create('日記', 'index', 1)
    endif
    call s:diary_under_index(l:group)
    let l:id = s:create(l:today, l:group)
  endif
  call s:open(l:id)
  call s:goto_body_end()
endfunction

" 本文にリンクを入れる行（この行の下に入れる）。ふつうはカーソル行。
" カーソルが題・up・down の中なら、本文の終わり
function! s:link_anchor() abort
  let l:all = getline(1, '$')
  let l:i = line('.') - 1
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:in_head = !empty(l:r) ? l:i <= l:r[1] : l:all[l:i] =~# '^#\( \|$\)' && l:i == match(l:all, '^#\( \|$\)')
  if !l:in_head && (l:d < 0 || l:i < l:d)
    return line('.')
  endif
  let l:n = l:d < 0 ? len(l:all) : l:d
  while l:n > 1 && l:all[l:n - 1] =~# '^\s*$'
    let l:n -= 1
  endwhile
  " 本文が空なら、見出し（題・context/group）の下に空行を1つ入れて、その下に置く
  let l:t = match(l:all, '^#\( \|$\)')
  let l:head_end = !empty(l:r) ? l:r[1] + 1 : (l:t < 0 ? s:yaml_len(l:all) : l:t + 1)
  if l:n <= l:head_end
    call append(l:head_end, '')
    return l:head_end + 1
  endif
  return l:n
endfunction

" 本文の最後の行へ（down: より上）
function! s:goto_body_end() abort
  let l:d = s:down_start(getline(1, '$'))
  let l:n = l:d < 0 ? line('$') : l:d
  while l:n > 1 && getline(l:n) =~# '^\s*$'
    let l:n -= 1
  endwhile
  call cursor(l:n, 1)
endfunction

" カーソルの下のリンク（無ければその行の最初のリンク）を開く
function! the_note#follow() abort
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:first = ''
  let l:anchor = ''
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0 | break | endif
    let l:ml = matchlist(l:m[0], s:link_pat)
    if l:first ==# '' | let [l:first, l:anchor] = [l:ml[2], l:ml[3]] | endif
    if l:col >= l:m[1] && l:col < l:m[2]
      let [l:first, l:anchor] = [l:ml[2], l:ml[3]]
      break
    endif
    let l:start = l:m[2]
  endwhile
  if l:first ==# ''
    execute "normal! \<CR>"
  elseif filereadable(s:path(l:first))
    call s:open(l:first)
    if l:anchor !=# '' | call s:goto_mark(l:anchor) | endif
  else
    echohl WarningMsg | echo 'ノートがありません: ' . l:first | echohl None
  endif
endfunction

" ---------------------------------------------------------------- バックリンク

function! the_note#backlinks() abort
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:skip = s:ups_in(l:lines) + s:downs_in(l:lines) + [l:id]
  let l:items = []
  for l:c in s:grep('(' . l:id . '.md', 0)
    if index(l:skip, l:c) >= 0 | continue | endif
    let l:cl = s:read(l:c)
    if index(s:links_in(s:body_in(l:cl)), l:id) < 0 | continue | endif
    let l:lnum = match(l:cl, '\V(' . l:id . '.md)') + 1
    call add(l:items, {'filename': s:path(l:c), 'lnum': l:lnum,
          \ 'text': s:title_in(l:cl, l:c)})
  endfor
  if empty(l:items)
    echo 'バックリンクはありません'
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': 'バックリンク: ' . s:title_in(l:lines, l:id)})
  lopen
endfunction

" ---------------------------------------------------------------- 選ぶ（\l と :TheNoteFind）

" a:1 = 候補の id（v:none なら全部）・a:2 = {'query': 最初の文字, 'create': 1 なら「＋ 新しく作る」}
function! s:pick(prompt, callback, ...) abort
  let l:opts = a:0 >= 2 ? a:2 : {}
  let s:pk = {'all': [], 'shown': [], 'query': get(l:opts, 'query', ''), 'cur': 0,
        \ 'cb': a:callback, 'prompt': a:prompt, 'create': get(l:opts, 'create', 0)}
  for l:id in (a:0 && type(a:1) == v:t_list ? a:1 : reverse(s:all_ids()))
    call add(s:pk.all, type(l:id) == v:t_list ? l:id : [l:id, s:title(l:id)])
  endfor
  let s:pk.win = popup_create([], {
        \ 'minwidth': 50, 'maxwidth': 80, 'minheight': 1, 'maxheight': 15,
        \ 'border': [], 'padding': [0, 1, 0, 1], 'cursorline': 1,
        \ 'mapping': 0, 'filter': function('s:pick_filter')})
  call s:pick_draw()
endfunction

function! s:pick_draw() abort
  let l:words = split(tolower(s:pk.query))
  let s:pk.shown = filter(copy(s:pk.all),
        \ {_, v -> empty(filter(copy(l:words), {_, w -> stridx(tolower(v[1]), w) < 0}))})
  if s:pk.create && trim(s:pk.query) !=# ''
    call add(s:pk.shown, ['+', '＋ 新しく作る: ' . trim(s:pk.query)])
  endif
  let s:pk.cur = min([s:pk.cur, max([len(s:pk.shown) - 1, 0])])
  let l:text = empty(s:pk.shown) ? ['（なし）'] : map(copy(s:pk.shown), 'v:val[1]')
  call popup_settext(s:pk.win, l:text)
  call popup_setoptions(s:pk.win, {'title': ' ' . s:pk.prompt . s:pk.query . '▏ '})
  call win_execute(s:pk.win, 'call cursor(' . (s:pk.cur + 1) . ', 1)')
endfunction

function! s:pick_filter(win, key) abort
  if a:key ==# "\<Esc>" || a:key ==# "\<C-c>"
    call popup_close(a:win)
  elseif a:key ==# "\<CR>"
    call popup_close(a:win)
    if !empty(s:pk.shown)
      call s:pk.cb(s:pk.shown[s:pk.cur][0])
    endif
  elseif index(["\<Down>", "\<C-j>", "\<C-n>"], a:key) >= 0
    let s:pk.cur = min([s:pk.cur + 1, max([len(s:pk.shown) - 1, 0])])
    call s:pick_draw()
  elseif index(["\<Up>", "\<C-k>", "\<C-p>"], a:key) >= 0
    let s:pk.cur = max([s:pk.cur - 1, 0])
    call s:pick_draw()
  elseif a:key ==# "\<BS>" || a:key ==# "\<C-h>"
    let s:pk.query = strcharpart(s:pk.query, 0, strchars(s:pk.query) - 1)
    let s:pk.cur = 0
    call s:pick_draw()
  elseif a:key[0] !=# "\x80" && a:key !~# '^[\x00-\x1f]'
    let s:pk.query .= a:key
    let s:pk.cur = 0
    call s:pick_draw()
  endif
  return 1
endfunction

" ---------------------------------------------------------------- 印（行の最後の *）と gs / \l / \m の画面

" 印は「### 語」の行（#### などは印にしない）
function! s:mark_text(line) abort
  if a:line !~# '^###\s\+\S' | return '' | endif
  let l:t = trim(a:line[3:])
  let l:m = matchlist(l:t, '^' . s:link_pat . '
endfunction

" 印へのリンクの # のあと（[]()# は除き、空白は %20）
function! s:anchor(text) abort
  return substitute(substitute(a:text, '[][()#]', '', 'g'), ' ', '%20', 'g')
endfunction

" くらべるとき用（%20 と空白を同じに）
function! s:anchor_key(a) abort
  return substitute(substitute(a:a, '%20', ' ', 'g'), '[][()#]', '', 'g')
endfunction

function! s:goto_mark(anchor) abort
  for l:n in range(1, line('$'))
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' && s:anchor_key(l:t) ==# s:anchor_key(a:anchor)
      call cursor(l:n, 1)
      normal! zz
      return
    endif
  endfor
endfunction

" 最初の範囲: 今のノートが入っているグループ（無ければ親をたどる。見つからなければ index）
function! s:home_group(id) abort
  let l:seen = {}
  let l:todo = [a:id]
  while !empty(l:todo)
    let l:i = remove(l:todo, 0)
    if has_key(l:seen, l:i) | continue | endif
    let l:seen[l:i] = 1
    if s:is_group(l:i) | return l:i | endif
    let l:todo += s:ups_in(s:read(l:i))
  endwhile
  return s:exists('index') ? 'index' : '*'
endfunction

function! s:here() abort
  return s:is_note(expand('%:p')) ? expand('%:t:r') : 'index'
endfunction

" gs  探して開く
function! the_note#browse_open() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), '*', 2, 0, {'self': s:here()})
endfunction

" \m  今のノートの印の一覧
function! the_note#browse_marks() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), s:here(), 1, 0, {'only_marks': 1})
endfunction

" \l  探してリンクを入れる
function! the_note#insert_link() abort
  call s:autosave()
  call the_note#browse#start('link', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'lnum': line('.'), 'self': s:here()})
endfunction

" \k  このノートの印へのリンクを入れる（このノートの印だけの一覧）
function! the_note#link_here() abort
  silent! update
  call the_note#browse#start('link', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'lnum': line('.'), 'only_marks': 1})
endfunction

function! s:row_link(row, ...) abort
  let [l:kind, l:id, l:lnum] = a:row
  if l:kind ==# 'mark'
    let l:t = s:mark_text(get(s:read(l:id), l:lnum - 1, ''))
    if l:t !=# ''
      return '[' . (a:0 ? a:1 : substitute(l:t, '[][]', '', 'g')) . '](' . l:id . '.md#' . s:anchor(l:t) . ')'
    endif
  endif
  return a:0 ? '[' . a:1 . '](' . l:id . '.md)' : s:link(l:id)
endfunction

function! s:ask_create(q) abort
  echo '「' . a:q . '」を新しく作る？  y / Enter: 作る  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  return l:c ==# 'y' || l:c ==# "\r" || l:c ==# "\<CR>"
endfunction

" 画面で選んだあと（rows は [種類, ID, 行]）。試験からも呼べる
function! the_note#browse_done(ctx, query, rows, ...) abort
  let l:rows = a:rows
  let l:q = trim(a:query)
  if a:ctx.purpose ==# 'markpick'
    if empty(l:rows) || bufnr('%') != a:ctx.buf | return | endif
    let l:r = l:rows[0]
    let l:t = s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, ''))
    if l:t ==# '' | return | endif
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': bufnr('%'), 'mark_id': l:r[1], 'mark_text': l:t})
    return
  endif
  if a:ctx.purpose ==# 'groupadd'
    if bufnr('%') != a:ctx.buf | return | endif
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      let l:g = s:create(l:q, s:topic_root(), 1)
    else
      let l:g = l:rows[0][1]
    endif
    if s:is_group(l:g) && l:g !=# 'index' && the_note#add_mark_to_group(l:g, a:ctx.mark_id, a:ctx.mark_text)
      echo '「' . a:ctx.mark_text . '」を ' . s:title(l:g) . ' に載せました'
    endif
    return
  endif
  if a:ctx.purpose ==# 'open'
    if empty(l:rows) | return | endif
    let [l:kind, l:id, l:lnum] = l:rows[0]
    call s:open(l:id)
    if l:kind ==# 'mark' | call s:goto_mark(s:mark_text(get(s:read(l:id), str2nr(l:lnum) - 1, ''))) | endif
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  if a:ctx.purpose ==# 'visual'
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      call the_note#link_selection_apply('+', l:q, 'd')
    elseif l:rows[0][0] ==# 'mark'
      let l:line = getline(s:sel.lnum)
      call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . s:row_link(l:rows[0], s:sel.text) . strpart(l:line, s:sel.end))
      silent write
    else
      call the_note#link_selection_apply(l:rows[0][1], '', 'o')
    endif
    return
  endif
  call cursor(a:ctx.lnum, 1)
  if empty(l:rows)
    if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
    let l:rows = [['note', s:create(l:q, ''), 1]]
  endif
  let l:self = expand('%:t:r')
  if s:is_group(l:self) && l:self !=# 'index' && !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " グループで印を選んだら、そのグループに載せる
    silent! update
    for l:r in filter(copy(l:rows), 'v:val[0] ==# "mark"')
      call the_note#add_mark_to_group(l:self, l:r[1], s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, '')))
    endfor
    call filter(l:rows, 'v:val[0] !=# "mark"')
    if empty(l:rows) | return | endif
  endif
  if !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " 印へのリンクは本文のこの下に入れる
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:rows), 's:row_link(v:val)'))
    call cursor(l:at + len(l:rows), 1)
    return
  endif
  call s:place(map(copy(l:rows), 'v:val[1]'), a:0 > 1 ? a:2 : s:ask_where(len(l:rows)))
endfunction

" 印の行（無ければカーソルより上で一番近い印）。[行, 印の文字]
function! s:mark_here() abort
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(min([line('.'), l:d < 0 ? line('$') : l:d]), 1, -1)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' | return [l:n, l:t] | endif
  endfor
  return [0, '']
endfunction

" 印をグループに載せる（グループの down の、ノートのかたまりの先頭に [印](ID.md#印)）
function! the_note#add_mark_to_group(group, id, text) abort
  let l:r = s:list_mark(a:group, a:id, a:text)
  if l:r | call s:update(a:id) | endif
  return l:r
endfunction

function! s:list_mark(group, id, text) abort
  if trim(a:text) ==# '' | return 0 | endif
  let l:line = '[' . substitute(a:text, '[][]', '', 'g') . '](' . a:id . '.md#' . s:anchor(a:text) . ')'
  let l:lines = s:read(a:group)
  if index(map(copy(l:lines), 's:anchor_key(v:val)'), s:anchor_key(l:line)) >= 0 | return 0 | endif
  let l:tidy = s:down_list(l:lines)
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$' | call remove(l:tidy, -1) | endwhile
  call s:place_new(l:tidy, a:id, l:line)
  let l:d = s:down_start(l:lines)
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  let l:backs = s:backs_in(l:lines)
  call s:store(a:group, l:base + ['', 'down:'] + l:tidy
        \ + (empty(l:backs) ? [] : ['', 'backlinks:'] + map(l:backs, 's:link(v:val)')) + [''])
  return 1
endfunction

" mg: 自分の印を検索 → 全分類グループを検索 → 追加
function! the_note#mark_to_group() abort
  call s:autosave()
  call the_note#browse#start('markpick', s:dir(), s:here(), 1, 0, {'buf': bufnr('%')})
endfunction

function! s:topic_root() abort
  call s:ensure_index()
  return 'index'
endfunction

" \j は日付ノートそのものを開く。旧ジャーナルの統合は移行ツールで行う。
function! the_note#journal() abort
  call the_note#diary()
endfunction

" AI向けマニュアルは分類インデックスではなく、独立した管理ノート
function! the_note#manual() abort
  let l:id = s:find_by_title('AI向けマニュアル')
  if l:id ==# ''
    echo 'AI向けマニュアルがありません'
    return
  endif
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 置く（\l・\p）
"   h  本文のカーソル行の直下にリンクを入れる
"   u  今のノートの up: に足す
"   d  相手の up: に今のノートを足す（今のノートの down に出る）

" ---------------------------------------------------------------- 範囲選択して \l
" 選んだ文字で探す。既存のノートを選べばリンクに、「＋ 新しく作る」なら
" 選んだ文字を題にしたノートを作ってリンクに。そのあと関係を聞く

function! the_note#link_selection(...) abort
  let [l:l1, l:c1] = getpos("'<")[1:2]
  let [l:l2, l:c2] = getpos("'>")[1:2]
  if l:l1 != l:l2
    echohl WarningMsg | echo '1行の中だけ選んでください' | echohl None
    return
  endif
  let l:line = getline(l:l1)
  let l:end = l:c2 - 1 + len(matchstr(l:line[l:c2 - 1 :], '.'))
  let s:sel = {'buf': bufnr('%'), 'lnum': l:l1, 'start': l:c1 - 1, 'end': l:end,
        \ 'text': l:line[l:c1 - 1 : l:end - 1]}
  if trim(s:sel.text) ==# '' | return | endif
  if a:0 && a:1
    silent! update
    call the_note#browse#start('visual', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'query': '', 'only_marks': 1})
    return
  endif
  call the_note#browse#start('visual', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'query': trim(s:sel.text), 'self': s:here()})
endfunction

function! s:link_selection_done(id) abort
  if bufnr('%') != s:sel.buf | return | endif
  let l:new = a:id ==# '+'
  let l:rel = s:ask_rel(l:new ? 'd' : 'o')
  if l:rel ==# '' | return | endif
  call the_note#link_selection_apply(a:id, l:new ? trim(s:pk.query) : '', l:rel)
endfunction

" 試験からも呼べるように分けてある。id が '+' なら title で作る
function! the_note#link_selection_apply(id, title, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# '+'
    let l:id = s:create(a:title, a:rel ==# 'd' ? l:self : '')
  else
    let l:id = a:id
    if a:rel ==# 'd' | call s:relate(l:id, 'd') | endif
  endif
  let l:line = getline(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
  if a:rel ==# 'u' | call s:relate(l:id, 'u') | endif
  silent write
endfunction

" 関係を聞く: d = down（相手が子）/ u = up（相手が親）/ o = 本文のリンクだけ
function! s:ask_rel(default) abort
  let l:names = {'d': 'd', 'u': 'u', 'o': 'o'}
  echo '関係  d: down（子）  u: 親  o: 本文のリンクだけ  （Enter: ' . a:default . '  q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\<CR>" || l:c ==# "\r" | return a:default | endif
  if !has_key(l:names, l:c) | echo 'やめました' | endif
  return get(l:names, l:c, '')
endfunction

" 今のノートと相手の関係を書く（d: 相手の up に自分・u: 自分の up に相手）
function! s:relate(id, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# l:self | return | endif
  if a:rel ==# 'd'
    let l:old = s:read(a:id)
    let l:new = s:add_ups(l:old, [l:self])
    if l:new !=# l:old | call s:store(a:id, l:new) | endif
  elseif a:rel ==# 'u'
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), s:add_ups(getline(1, '$'), [a:id]))
    call winrestview(l:view)
  endif
endfunction

" \p  ヤンク（コピー）したリンクを全部、置き場所を選んで足す
" 置き場所を渡せば聞かない（試験用）
function! the_note#paste_links(...) abort
  let l:ids = []
  let l:text = getreg('"')
  let l:found = s:links_in(split(l:text, "\n"))
  call substitute(l:text, '\<' . s:id_pat . '\.md\>', '\=add(l:found, submatch(1))', 'g')
  for l:id in l:found
    if index(l:ids, l:id) < 0 && filereadable(s:path(l:id))
      call add(l:ids, l:id)
    endif
  endfor
  if empty(l:ids)
    echohl WarningMsg | echo 'ヤンクしたものにノートのリンクがありません（yn で今のノートのリンクをヤンクできます）' | echohl None
    return
  endif
  call s:place(l:ids, a:0 ? a:1 : s:ask_where(len(l:ids)))
endfunction

" yn  今のノートのリンクをヤンクする
function! the_note#yank_link() abort
  let l:link = s:link(expand('%:t:r'))
  call setreg('"', l:link . "\n", 'V')
  if executable('wl-copy')
    call system('wl-copy', l:link)
  endif
  echo 'ヤンク: ' . l:link
endfunction

function! s:ask_where(...) abort
  let l:n = a:0 ? '（' . a:1 . ' 件）' : ''
  echo '置き場所' . l:n . '  h: 本文のこの下  u: 親  d: down  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if index(['h', 'u', 'd'], l:c) < 0 | echo 'やめました' | return '' | endif
  return l:c
endfunction

function! s:place(ids, where) abort
  let l:self = expand('%:t:r')
  let l:ids = filter(copy(a:ids), 'v:val !=# l:self')
  if a:where ==# '' || empty(l:ids) | return | endif
  if a:where ==# 'h'
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:ids), 's:link(v:val)'))
    call cursor(l:at + len(l:ids), 1)
  elseif a:where ==# 'u'
    let l:new = s:add_ups(getline(1, '$'), l:ids)
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
    silent write
  else
    for l:t in l:ids
      let l:old = s:read(l:t)
      let l:new = s:add_ups(l:old, [l:self])
      if l:new !=# l:old
        call s:store(l:t, l:new)
      endif
    endfor
    silent write
  endif
  echo {'h': '本文に', 'u': 'up に', 'd': 'down に'}[a:where] . ' ' . len(l:ids) . ' 件足しました'
endfunction

" up: にリンクを足した中身を返す（すでにあるものは足さない。up: が無ければ題の下に作る）
function! s:add_ups(lines, ids) abort
  let l:have = s:ups_in(a:lines)
  let l:add = filter(copy(a:ids), 'index(l:have, v:val) < 0')
  if empty(l:add) | return copy(a:lines) | endif
  return s:with_ups(a:lines, l:have + l:add)
endfunction

function! the_note#find() abort
  call s:pick('開く: ', {id -> s:open(id)})
endfunction

" ---------------------------------------------------------------- up/down の窓（\t）

let s:panel_name = 'the-note-panel'

function! s:panel_win() abort
  return bufwinnr(bufnr(s:panel_name))
endfunction

function! the_note#panel_toggle() abort
  let l:w = s:panel_win()
  if l:w > 0
    execute l:w . 'close'
    return
  endif
  execute 'botright vertical 32new' s:panel_name
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nonumber norelativenumber nowrap winfixwidth nomodifiable
  setlocal cursorline signcolumn=no
  nnoremap <buffer><silent> <CR> :call <SID>panel_open()<CR>
  nnoremap <buffer><silent> q    :close<CR>
  wincmd p
  call the_note#panel_refresh()
endfunction

function! the_note#panel_refresh() abort
  let l:pb = bufnr(s:panel_name)
  if l:pb < 0 || s:panel_win() < 0 | return | endif
  if !s:is_note(expand('%:p')) | return | endif
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:text = []
  let l:ids = []
  for l:u in s:ups_in(l:lines)
    call add(l:text, (s:is_group(l:u) ? '▣ ' : '↑ ') . s:title(l:u)) | call add(l:ids, l:u)
  endfor
  call add(l:text, '◎ ' . s:title_in(l:lines, l:id)) | call add(l:ids, '')
  for l:d in s:downs_in(l:lines)
    call add(l:text, '↓ ' . s:title(l:d)) | call add(l:ids, l:d)
  endfor
  call setbufvar(l:pb, '&modifiable', 1)
  silent call deletebufline(l:pb, 1, '$')
  call setbufline(l:pb, 1, l:text)
  call setbufvar(l:pb, '&modifiable', 0)
  call setbufvar(l:pb, 'the_note_ids', l:ids)
endfunction

function! s:panel_open() abort
  let l:id = get(get(b:, 'the_note_ids', []), line('.') - 1, '')
  if l:id ==# '' | return | endif
  wincmd p
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 全部作り直す

function! the_note#rebuild() abort
  let l:children = {}
  let l:backs = {}
  let l:lines = {}
  for l:id in s:all_ids()
    let l:lines[l:id] = s:read(l:id)
    for l:p in s:ups_in(l:lines[l:id])
      let l:children[l:p] = add(get(l:children, l:p, []), l:id)
    endfor
    for l:t in uniq(sort(s:plain_links(s:body_in(l:lines[l:id]))))
      if l:t !=# l:id | let l:backs[l:t] = add(get(l:backs, l:t, []), l:id) | endif
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:kids = filter(reverse(sort(get(l:children, l:id, []))), 's:plain_child(l:lines[v:val], l:id)')
    let l:new = s:render(l:old, l:kids, reverse(sort(get(l:backs, l:id, []))), s:mark_rel(l:id))
    if l:new !=# l:old
      call s:store(l:id, l:new)
      let l:n += 1
    endif
  endfor
  echo '作り直したノート: ' . l:n
endfunction


" ---------------------------------------------------------------- 自動で保存

" Gnosis と同じく、最後の変更から少し待つ（挿入中も）＋離れるとき即保存。
let s:autosave_timers = {}
let s:autosave_busy = 0

function! s:cancel_autosave(buf) abort
  let l:key = string(a:buf)
  if has_key(s:autosave_timers, l:key)
    call timer_stop(remove(s:autosave_timers, l:key))
  endif
endfunction

function! s:schedule_autosave() abort
  if !has('timers') || s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  let l:buf = bufnr('%')
  call s:cancel_autosave(l:buf)
  let s:autosave_timers[string(l:buf)] = timer_start(
        \ max([100, get(g:, 'the_note_autosave_delay', 1500)]), function('s:autosave_now', [l:buf]))
endfunction

function! s:autosave_now(buf, timer) abort
  let l:key = string(a:buf)
  if get(s:autosave_timers, l:key, -1) != a:timer | return | endif
  call remove(s:autosave_timers, l:key)
  " 別バッファへの移動は BufLeave / WinLeave で保存する
  if bufnr('%') != a:buf || !&modified | return | endif
  " 選択中・コマンド入力中・オペレータ待ちは編集位置を壊さないように延期
  if mode(1) !~# '^\%(n$\|i\|R\)' || pumvisible()
    call s:schedule_autosave()
    return
  endif
  call s:autosave()
endfunction

function! s:autosave() abort
  if s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  call s:cancel_autosave(bufnr('%'))
  let s:autosave_busy = 1
  try
    " 強制上書きはしない。通常の保存フックを通す
    silent update
  catch
    echohl WarningMsg
    echomsg 'the-note: 自動保存できません: ' . v:exception
    echohl None
  finally
    let s:autosave_busy = 0
  endtry
endfunction

function! s:save_all_notes() abort
  " 終了時は隠れている変更済みノートも保存する。移動だけは autocmd を抑え、
  " 保存そのものには通常のフックを使う。
  for l:b in getbufinfo({'bufmodified': 1})
    if s:is_note(l:b.name)
      try
        execute 'noautocmd keepalt hide buffer' l:b.bufnr
        call s:autosave()
      catch
        echohl WarningMsg
        echomsg 'the-note: 終了時の保存に失敗: ' . v:exception
        echohl None
      endtry
    endif
  endfor
endfunction

augroup the_note_autosave
  autocmd!
  autocmd VimLeavePre * nested call s:save_all_notes()
augroup END

" ---------------------------------------------------------------- リンクの見た目

highlight default TheNoteLink ctermfg=75 guifg=#5fafff
highlight default TheNoteURL ctermfg=75 cterm=NONE guifg=#5fafff gui=NONE
highlight default TheNoteMark ctermfg=214 cterm=bold guifg=#ffaf00 gui=bold

" リンクは [題](ID.md) の「題」だけを青く見せる。インサートモードのときだけ、カーソルの行を全部見せる
function! the_note#syntax() abort
  if !s:is_note(expand('%:p')) | return | endif
  for l:g in ['TheNoteLink', 'TheNoteLinkOpen', 'TheNoteLinkTail', 'TheNoteURL']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  execute 'syntax match TheNoteLink /\[[^\]]*\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/'
        \ . ' contains=TheNoteLinkOpen,TheNoteLinkTail containedin=ALL'
  syntax match TheNoteLinkOpen /\[/ contained conceal
  execute 'syntax match TheNoteLinkTail /\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/ contained conceal'
  if hlexists('TheNoteMark') | silent! syntax clear TheNoteMark | endif
  syntax match TheNoteMark /^###\s\+\S.*$/ contains=TheNoteLink,TheNoteURL
  syntax match TheNoteURL /https\?:\/\/[^[:space:]<>()"']\+/ containedin=ALL contains=NONE
  setlocal conceallevel=2 concealcursor=nvc
endfunction

augroup the_note_syntax
  autocmd!
  autocmd FileType,Syntax * call the_note#syntax()
  autocmd BufWinEnter *.md if s:is_note(expand('%:p')) | setlocal conceallevel=2 concealcursor=nvc | endif
augroup END

" ---------------------------------------------------------------- \a 未所属（up の無いノート）

function! the_note#orphans() abort
  let l:ids = filter(reverse(s:all_ids()),
        \ {_, id -> id !=# 'index' && s:title(id) !=# 'AI向けマニュアル' && empty(s:ups_in(s:read(id)))})
  if empty(l:ids)
    echo '未所属のノートはありません'
    return
  endif
  let l:items = []
  for l:id in l:ids
    let l:lines = s:read(l:id)
    let l:body = filter(s:body_in(l:lines), 'v:val !~# "^\\s*$" && v:val !~# "^#\\( \\|$\\)"')
    let l:t = s:title_in(l:lines, l:id)
    call add(l:items, [l:id, (l:t ==# l:id ? '（題なし）' : l:t)
          \ . (empty(l:body) ? '' : '  ' . strcharpart(trim(l:body[0]), 0, 40))])
  endfor
  call s:pick('未所属（' . len(l:ids) . '）: ', {id -> s:open(id)}, l:items)
endfunction

" ---------------------------------------------------------------- gs 本文の全文検索

function! the_note#grep_body() abort
  call s:autosave()
  let l:q = trim(input('全文検索: '))
  redraw
  if l:q ==# '' | return | endif
  let l:items = []
  if executable('rg')
    let l:out = systemlist('rg --vimgrep -F -S --no-messages -g "*.md" -- '
          \ . shellescape(l:q) . ' ' . shellescape(s:dir()))
    for l:o in l:out
      let l:m = matchlist(l:o, '^\(.\{-}\):\(\d\+\):\(\d\+\):\(.*\)$')
      if empty(l:m) || !s:is_note(l:m[1]) | continue | endif
      call add(l:items, {'filename': l:m[1], 'lnum': str2nr(l:m[2]),
            \ 'col': str2nr(l:m[3]), 'text': s:title(fnamemodify(l:m[1], ':t:r')) . ' | ' . trim(l:m[4])})
    endfor
  else
    for l:id in s:all_ids()
      let l:n = 0
      for l:line in readfile(s:path(l:id))
        let l:n += 1
        if stridx(tolower(l:line), tolower(l:q)) >= 0
          call add(l:items, {'filename': s:path(l:id), 'lnum': l:n,
                \ 'text': s:title(l:id) . ' | ' . trim(l:line)})
        endif
      endfor
    endfor
  endif
  if empty(l:items)
    echo '見つかりません: ' . l:q
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': '全文検索: ' . l:q})
  lopen
endfunction

" ---------------------------------------------------------------- zw 本文の一番下から書く

function! the_note#write_at_end() abort
  let l:lines = getline(1, '$')
  let l:d = s:down_start(l:lines)
  let l:end = l:d < 0 ? len(l:lines) : l:d     " 本文の終わり（1 から数えた行。down: の前）
  let l:last = l:end
  while l:last > 1 && getline(l:last) =~# '^\s*$'
    let l:last -= 1
  endwhile
  if l:last < l:end
    silent execute (l:last + 1) . ',' . l:end . 'delete _'
  endif
  call append(l:last, l:d < 0 ? ['', ''] : ['', '', ''])
  call cursor(l:last + 2, 1)
  startinsert
endfunction

" ---------------------------------------------------------------- mx チェックボックス

function! the_note#toggle_check() range abort
  for l:n in range(a:firstline, a:lastline)
    let l:line = getline(l:n)
    if l:line =~# '^\s*[-*] \[ \]'
      let l:line = substitute(l:line, '\[ \]', '[x]', '')
    elseif l:line =~# '^\s*[-*] \[[xX]\]'
      let l:line = substitute(l:line, '\[[xX]\]', '[ ]', '')
    elseif l:line =~# '^\s*[-*] '
      let l:line = substitute(l:line, '^\(\s*[-*]\) ', '\1 [ ] ', '')
    else
      let l:line = substitute(l:line, '^\(\s*\)', '\1- [ ] ', '')
    endif
    call setline(l:n, l:line)
  endfor
endfunction

" 挿入モードの Enter: - [ ] の行なら次の行にも - [ ] 。空の項目なら消してやめる
function! the_note#insert_cr() abort
  let l:line = getline('.')
  let l:m = matchlist(l:line, '^\(\s*[-*] \)\[[ xX]\] \?\(.*\)$')
  " 行の途中で押したときは、ふつうの Enter
  if empty(l:m) || col('.') <= len(l:line)
    return "\<CR>"
  endif
  if trim(l:m[2]) ==# ''
    return "\<C-u>"
  endif
  return "\<CR>" . l:m[1] . '[ ] '
endfunction

" ---------------------------------------------------------------- \v \V PC のクリップボードを貼る

function! the_note#paste_clipboard(how) abort
  if executable('wl-paste')
    let l:text = system('wl-paste --no-newline 2>/dev/null')
  elseif executable('xclip')
    let l:text = system('xclip -selection clipboard -o 2>/dev/null')
  else
    let l:text = getreg('+')
  endif
  if l:text ==# ''
    echo 'クリップボードが空です'
    return
  endif
  let l:save = [getreg('z'), getregtype('z')]
  call setreg('z', l:text, l:text =~# '\n' ? 'V' : 'v')
  execute 'normal! "z' . a:how
  call setreg('z', l:save[0], l:save[1])
endfunction

" ---------------------------------------------------------------- zl / zL リンクの表示名を変える

function! the_note#rename_link(keep) abort
  let l:all = getline(1, '$')
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:i = line('.') - 1
  if (!empty(l:r) && l:i >= l:r[0] && l:i <= l:r[1]) || (l:d >= 0 && l:i >= l:d)
    echo 'up と down の名前は、相手の題で決まります（題は相手のノートで nt / nT）'
    return
  endif
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0
      echo 'カーソルの所にリンクがありません'
      return
    endif
    if l:col >= l:m[1] && l:col < l:m[2] | break | endif
    let l:start = l:m[2]
  endwhile
  let l:parts = matchlist(l:m[0], s:link_pat)
  let l:name = trim(input('表示名: ', a:keep ? l:parts[1] : ''))
  redraw
  if l:name ==# '' | return | endif
  call setline('.', strpart(l:line, 0, l:m[1]) . '[' . l:name . '](' . l:parts[2] . '.md)'
        \ . strpart(l:line, l:m[2]))
endfunction
)
  return empty(l:m) ? l:t : l:m[1]
endfunction

" 印へのリンクの # のあと（[]()# は除き、空白は %20）
function! s:anchor(text) abort
  return substitute(substitute(a:text, '[][()#]', '', 'g'), ' ', '%20', 'g')
endfunction

" くらべるとき用（%20 と空白を同じに）
function! s:anchor_key(a) abort
  return substitute(substitute(a:a, '%20', ' ', 'g'), '[][()#]', '', 'g')
endfunction

function! s:goto_mark(anchor) abort
  for l:n in range(1, line('$'))
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' && s:anchor_key(l:t) ==# s:anchor_key(a:anchor)
      call cursor(l:n, 1)
      normal! zz
      return
    endif
  endfor
endfunction

" 最初の範囲: 今のノートが入っているグループ（無ければ親をたどる。見つからなければ index）
function! s:home_group(id) abort
  let l:seen = {}
  let l:todo = [a:id]
  while !empty(l:todo)
    let l:i = remove(l:todo, 0)
    if has_key(l:seen, l:i) | continue | endif
    let l:seen[l:i] = 1
    if s:is_group(l:i) | return l:i | endif
    let l:todo += s:ups_in(s:read(l:i))
  endwhile
  return s:exists('index') ? 'index' : '*'
endfunction

function! s:here() abort
  return s:is_note(expand('%:p')) ? expand('%:t:r') : 'index'
endfunction

" gs  探して開く
function! the_note#browse_open() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), '*', 2, 0, {'self': s:here()})
endfunction

" \m  今のノートの印の一覧
function! the_note#browse_marks() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), s:here(), 1, 0, {'only_marks': 1})
endfunction

" \l  探してリンクを入れる
function! the_note#insert_link() abort
  call s:autosave()
  call the_note#browse#start('link', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'lnum': line('.'), 'self': s:here()})
endfunction

" \k  このノートの印へのリンクを入れる（このノートの印だけの一覧）
function! the_note#link_here() abort
  silent! update
  call the_note#browse#start('link', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'lnum': line('.'), 'only_marks': 1})
endfunction

function! s:row_link(row, ...) abort
  let [l:kind, l:id, l:lnum] = a:row
  if l:kind ==# 'mark'
    let l:t = s:mark_text(get(s:read(l:id), l:lnum - 1, ''))
    if l:t !=# ''
      return '[' . (a:0 ? a:1 : substitute(l:t, '[][]', '', 'g')) . '](' . l:id . '.md#' . s:anchor(l:t) . ')'
    endif
  endif
  return a:0 ? '[' . a:1 . '](' . l:id . '.md)' : s:link(l:id)
endfunction

function! s:ask_create(q) abort
  echo '「' . a:q . '」を新しく作る？  y / Enter: 作る  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  return l:c ==# 'y' || l:c ==# "\r" || l:c ==# "\<CR>"
endfunction

" 画面で選んだあと（rows は [種類, ID, 行]）。試験からも呼べる
function! the_note#browse_done(ctx, query, rows, ...) abort
  let l:rows = a:rows
  let l:q = trim(a:query)
  if a:ctx.purpose ==# 'markpick'
    if empty(l:rows) || bufnr('%') != a:ctx.buf | return | endif
    let l:r = l:rows[0]
    let l:t = s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, ''))
    if l:t ==# '' | return | endif
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': bufnr('%'), 'mark_id': l:r[1], 'mark_text': l:t})
    return
  endif
  if a:ctx.purpose ==# 'groupadd'
    if bufnr('%') != a:ctx.buf | return | endif
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      let l:g = s:create(l:q, s:topic_root(), 1)
    else
      let l:g = l:rows[0][1]
    endif
    if s:is_group(l:g) && l:g !=# 'index' && the_note#add_mark_to_group(l:g, a:ctx.mark_id, a:ctx.mark_text)
      echo '「' . a:ctx.mark_text . '」を ' . s:title(l:g) . ' に載せました'
    endif
    return
  endif
  if a:ctx.purpose ==# 'open'
    if empty(l:rows) | return | endif
    let [l:kind, l:id, l:lnum] = l:rows[0]
    call s:open(l:id)
    if l:kind ==# 'mark' | call s:goto_mark(s:mark_text(get(s:read(l:id), str2nr(l:lnum) - 1, ''))) | endif
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  if a:ctx.purpose ==# 'visual'
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      call the_note#link_selection_apply('+', l:q, 'd')
    elseif l:rows[0][0] ==# 'mark'
      let l:line = getline(s:sel.lnum)
      call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . s:row_link(l:rows[0], s:sel.text) . strpart(l:line, s:sel.end))
      silent write
    else
      call the_note#link_selection_apply(l:rows[0][1], '', 'o')
    endif
    return
  endif
  call cursor(a:ctx.lnum, 1)
  if empty(l:rows)
    if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
    let l:rows = [['note', s:create(l:q, ''), 1]]
  endif
  let l:self = expand('%:t:r')
  if s:is_group(l:self) && l:self !=# 'index' && !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " グループで印を選んだら、そのグループに載せる
    silent! update
    for l:r in filter(copy(l:rows), 'v:val[0] ==# "mark"')
      call the_note#add_mark_to_group(l:self, l:r[1], s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, '')))
    endfor
    call filter(l:rows, 'v:val[0] !=# "mark"')
    if empty(l:rows) | return | endif
  endif
  if !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " 印へのリンクは本文のこの下に入れる
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:rows), 's:row_link(v:val)'))
    call cursor(l:at + len(l:rows), 1)
    return
  endif
  call s:place(map(copy(l:rows), 'v:val[1]'), a:0 > 1 ? a:2 : s:ask_where(len(l:rows)))
endfunction

" 印の行（無ければカーソルより上で一番近い印）。[行, 印の文字]
function! s:mark_here() abort
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(min([line('.'), l:d < 0 ? line('$') : l:d]), 1, -1)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' | return [l:n, l:t] | endif
  endfor
  return [0, '']
endfunction

" 印をグループに載せる（グループの down の、ノートのかたまりの先頭に [印](ID.md#印)）
function! the_note#add_mark_to_group(group, id, text) abort
  let l:r = s:list_mark(a:group, a:id, a:text)
  if l:r | call s:update(a:id) | endif
  return l:r
endfunction

function! s:list_mark(group, id, text) abort
  if trim(a:text) ==# '' | return 0 | endif
  let l:line = '[' . substitute(a:text, '[][]', '', 'g') . '](' . a:id . '.md#' . s:anchor(a:text) . ')'
  let l:lines = s:read(a:group)
  if index(map(copy(l:lines), 's:anchor_key(v:val)'), s:anchor_key(l:line)) >= 0 | return 0 | endif
  let l:tidy = s:down_list(l:lines)
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$' | call remove(l:tidy, -1) | endwhile
  call s:place_new(l:tidy, a:id, l:line)
  let l:d = s:down_start(l:lines)
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  let l:backs = s:backs_in(l:lines)
  call s:store(a:group, l:base + ['', 'down:'] + l:tidy
        \ + (empty(l:backs) ? [] : ['', 'backlinks:'] + map(l:backs, 's:link(v:val)')) + [''])
  return 1
endfunction

" mg: 自分の印を検索 → 全分類グループを検索 → 追加
function! the_note#mark_to_group() abort
  call s:autosave()
  call the_note#browse#start('markpick', s:dir(), s:here(), 1, 0, {'buf': bufnr('%')})
endfunction

function! s:topic_root() abort
  call s:ensure_index()
  return 'index'
endfunction

" \j は日付ノートそのものを開く。旧ジャーナルの統合は移行ツールで行う。
function! the_note#journal() abort
  call the_note#diary()
endfunction

" AI向けマニュアルは分類インデックスではなく、独立した管理ノート
function! the_note#manual() abort
  let l:id = s:find_by_title('AI向けマニュアル')
  if l:id ==# ''
    echo 'AI向けマニュアルがありません'
    return
  endif
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 置く（\l・\p）
"   h  本文のカーソル行の直下にリンクを入れる
"   u  今のノートの up: に足す
"   d  相手の up: に今のノートを足す（今のノートの down に出る）

" ---------------------------------------------------------------- 範囲選択して \l
" 選んだ文字で探す。既存のノートを選べばリンクに、「＋ 新しく作る」なら
" 選んだ文字を題にしたノートを作ってリンクに。そのあと関係を聞く

function! the_note#link_selection(...) abort
  let [l:l1, l:c1] = getpos("'<")[1:2]
  let [l:l2, l:c2] = getpos("'>")[1:2]
  if l:l1 != l:l2
    echohl WarningMsg | echo '1行の中だけ選んでください' | echohl None
    return
  endif
  let l:line = getline(l:l1)
  let l:end = l:c2 - 1 + len(matchstr(l:line[l:c2 - 1 :], '.'))
  let s:sel = {'buf': bufnr('%'), 'lnum': l:l1, 'start': l:c1 - 1, 'end': l:end,
        \ 'text': l:line[l:c1 - 1 : l:end - 1]}
  if trim(s:sel.text) ==# '' | return | endif
  if a:0 && a:1
    silent! update
    call the_note#browse#start('visual', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'query': '', 'only_marks': 1})
    return
  endif
  call the_note#browse#start('visual', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'query': trim(s:sel.text), 'self': s:here()})
endfunction

function! s:link_selection_done(id) abort
  if bufnr('%') != s:sel.buf | return | endif
  let l:new = a:id ==# '+'
  let l:rel = s:ask_rel(l:new ? 'd' : 'o')
  if l:rel ==# '' | return | endif
  call the_note#link_selection_apply(a:id, l:new ? trim(s:pk.query) : '', l:rel)
endfunction

" 試験からも呼べるように分けてある。id が '+' なら title で作る
function! the_note#link_selection_apply(id, title, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# '+'
    let l:id = s:create(a:title, a:rel ==# 'd' ? l:self : '')
  else
    let l:id = a:id
    if a:rel ==# 'd' | call s:relate(l:id, 'd') | endif
  endif
  let l:line = getline(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
  if a:rel ==# 'u' | call s:relate(l:id, 'u') | endif
  silent write
endfunction

" 関係を聞く: d = down（相手が子）/ u = up（相手が親）/ o = 本文のリンクだけ
function! s:ask_rel(default) abort
  let l:names = {'d': 'd', 'u': 'u', 'o': 'o'}
  echo '関係  d: down（子）  u: 親  o: 本文のリンクだけ  （Enter: ' . a:default . '  q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\<CR>" || l:c ==# "\r" | return a:default | endif
  if !has_key(l:names, l:c) | echo 'やめました' | endif
  return get(l:names, l:c, '')
endfunction

" 今のノートと相手の関係を書く（d: 相手の up に自分・u: 自分の up に相手）
function! s:relate(id, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# l:self | return | endif
  if a:rel ==# 'd'
    let l:old = s:read(a:id)
    let l:new = s:add_ups(l:old, [l:self])
    if l:new !=# l:old | call s:store(a:id, l:new) | endif
  elseif a:rel ==# 'u'
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), s:add_ups(getline(1, '$'), [a:id]))
    call winrestview(l:view)
  endif
endfunction

" \p  ヤンク（コピー）したリンクを全部、置き場所を選んで足す
" 置き場所を渡せば聞かない（試験用）
function! the_note#paste_links(...) abort
  let l:ids = []
  let l:text = getreg('"')
  let l:found = s:links_in(split(l:text, "\n"))
  call substitute(l:text, '\<' . s:id_pat . '\.md\>', '\=add(l:found, submatch(1))', 'g')
  for l:id in l:found
    if index(l:ids, l:id) < 0 && filereadable(s:path(l:id))
      call add(l:ids, l:id)
    endif
  endfor
  if empty(l:ids)
    echohl WarningMsg | echo 'ヤンクしたものにノートのリンクがありません（yn で今のノートのリンクをヤンクできます）' | echohl None
    return
  endif
  call s:place(l:ids, a:0 ? a:1 : s:ask_where(len(l:ids)))
endfunction

" yn  今のノートのリンクをヤンクする
function! the_note#yank_link() abort
  let l:link = s:link(expand('%:t:r'))
  call setreg('"', l:link . "\n", 'V')
  if executable('wl-copy')
    call system('wl-copy', l:link)
  endif
  echo 'ヤンク: ' . l:link
endfunction

function! s:ask_where(...) abort
  let l:n = a:0 ? '（' . a:1 . ' 件）' : ''
  echo '置き場所' . l:n . '  h: 本文のこの下  u: 親  d: down  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if index(['h', 'u', 'd'], l:c) < 0 | echo 'やめました' | return '' | endif
  return l:c
endfunction

function! s:place(ids, where) abort
  let l:self = expand('%:t:r')
  let l:ids = filter(copy(a:ids), 'v:val !=# l:self')
  if a:where ==# '' || empty(l:ids) | return | endif
  if a:where ==# 'h'
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:ids), 's:link(v:val)'))
    call cursor(l:at + len(l:ids), 1)
  elseif a:where ==# 'u'
    let l:new = s:add_ups(getline(1, '$'), l:ids)
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
    silent write
  else
    for l:t in l:ids
      let l:old = s:read(l:t)
      let l:new = s:add_ups(l:old, [l:self])
      if l:new !=# l:old
        call s:store(l:t, l:new)
      endif
    endfor
    silent write
  endif
  echo {'h': '本文に', 'u': 'up に', 'd': 'down に'}[a:where] . ' ' . len(l:ids) . ' 件足しました'
endfunction

" up: にリンクを足した中身を返す（すでにあるものは足さない。up: が無ければ題の下に作る）
function! s:add_ups(lines, ids) abort
  let l:have = s:ups_in(a:lines)
  let l:add = filter(copy(a:ids), 'index(l:have, v:val) < 0')
  if empty(l:add) | return copy(a:lines) | endif
  return s:with_ups(a:lines, l:have + l:add)
endfunction

function! the_note#find() abort
  call s:pick('開く: ', {id -> s:open(id)})
endfunction

" ---------------------------------------------------------------- up/down の窓（\t）

let s:panel_name = 'the-note-panel'

function! s:panel_win() abort
  return bufwinnr(bufnr(s:panel_name))
endfunction

function! the_note#panel_toggle() abort
  let l:w = s:panel_win()
  if l:w > 0
    execute l:w . 'close'
    return
  endif
  execute 'botright vertical 32new' s:panel_name
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nonumber norelativenumber nowrap winfixwidth nomodifiable
  setlocal cursorline signcolumn=no
  nnoremap <buffer><silent> <CR> :call <SID>panel_open()<CR>
  nnoremap <buffer><silent> q    :close<CR>
  wincmd p
  call the_note#panel_refresh()
endfunction

function! the_note#panel_refresh() abort
  let l:pb = bufnr(s:panel_name)
  if l:pb < 0 || s:panel_win() < 0 | return | endif
  if !s:is_note(expand('%:p')) | return | endif
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:text = []
  let l:ids = []
  for l:u in s:ups_in(l:lines)
    call add(l:text, (s:is_group(l:u) ? '▣ ' : '↑ ') . s:title(l:u)) | call add(l:ids, l:u)
  endfor
  call add(l:text, '◎ ' . s:title_in(l:lines, l:id)) | call add(l:ids, '')
  for l:d in s:downs_in(l:lines)
    call add(l:text, '↓ ' . s:title(l:d)) | call add(l:ids, l:d)
  endfor
  call setbufvar(l:pb, '&modifiable', 1)
  silent call deletebufline(l:pb, 1, '$')
  call setbufline(l:pb, 1, l:text)
  call setbufvar(l:pb, '&modifiable', 0)
  call setbufvar(l:pb, 'the_note_ids', l:ids)
endfunction

function! s:panel_open() abort
  let l:id = get(get(b:, 'the_note_ids', []), line('.') - 1, '')
  if l:id ==# '' | return | endif
  wincmd p
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 全部作り直す

function! the_note#rebuild() abort
  let l:children = {}
  let l:backs = {}
  let l:lines = {}
  for l:id in s:all_ids()
    let l:lines[l:id] = s:read(l:id)
    for l:p in s:ups_in(l:lines[l:id])
      let l:children[l:p] = add(get(l:children, l:p, []), l:id)
    endfor
    for l:t in uniq(sort(s:plain_links(s:body_in(l:lines[l:id]))))
      if l:t !=# l:id | let l:backs[l:t] = add(get(l:backs, l:t, []), l:id) | endif
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:kids = filter(reverse(sort(get(l:children, l:id, []))), 's:plain_child(l:lines[v:val], l:id)')
    let l:new = s:render(l:old, l:kids, reverse(sort(get(l:backs, l:id, []))), s:mark_rel(l:id))
    if l:new !=# l:old
      call s:store(l:id, l:new)
      let l:n += 1
    endif
  endfor
  echo '作り直したノート: ' . l:n
endfunction


" ---------------------------------------------------------------- 自動で保存

" Gnosis と同じく、最後の変更から少し待つ（挿入中も）＋離れるとき即保存。
let s:autosave_timers = {}
let s:autosave_busy = 0

function! s:cancel_autosave(buf) abort
  let l:key = string(a:buf)
  if has_key(s:autosave_timers, l:key)
    call timer_stop(remove(s:autosave_timers, l:key))
  endif
endfunction

function! s:schedule_autosave() abort
  if !has('timers') || s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  let l:buf = bufnr('%')
  call s:cancel_autosave(l:buf)
  let s:autosave_timers[string(l:buf)] = timer_start(
        \ max([100, get(g:, 'the_note_autosave_delay', 1500)]), function('s:autosave_now', [l:buf]))
endfunction

function! s:autosave_now(buf, timer) abort
  let l:key = string(a:buf)
  if get(s:autosave_timers, l:key, -1) != a:timer | return | endif
  call remove(s:autosave_timers, l:key)
  " 別バッファへの移動は BufLeave / WinLeave で保存する
  if bufnr('%') != a:buf || !&modified | return | endif
  " 選択中・コマンド入力中・オペレータ待ちは編集位置を壊さないように延期
  if mode(1) !~# '^\%(n$\|i\|R\)' || pumvisible()
    call s:schedule_autosave()
    return
  endif
  call s:autosave()
endfunction

function! s:autosave() abort
  if s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  call s:cancel_autosave(bufnr('%'))
  let s:autosave_busy = 1
  try
    " 強制上書きはしない。通常の保存フックを通す
    silent update
  catch
    echohl WarningMsg
    echomsg 'the-note: 自動保存できません: ' . v:exception
    echohl None
  finally
    let s:autosave_busy = 0
  endtry
endfunction

function! s:save_all_notes() abort
  " 終了時は隠れている変更済みノートも保存する。移動だけは autocmd を抑え、
  " 保存そのものには通常のフックを使う。
  for l:b in getbufinfo({'bufmodified': 1})
    if s:is_note(l:b.name)
      try
        execute 'noautocmd keepalt hide buffer' l:b.bufnr
        call s:autosave()
      catch
        echohl WarningMsg
        echomsg 'the-note: 終了時の保存に失敗: ' . v:exception
        echohl None
      endtry
    endif
  endfor
endfunction

augroup the_note_autosave
  autocmd!
  autocmd VimLeavePre * nested call s:save_all_notes()
augroup END

" ---------------------------------------------------------------- リンクの見た目

highlight default TheNoteLink ctermfg=75 guifg=#5fafff
highlight default TheNoteMark ctermfg=214 cterm=bold guifg=#ffaf00 gui=bold

" リンクは [題](ID.md) の「題」だけを青く見せる。インサートモードのときだけ、カーソルの行を全部見せる
function! the_note#syntax() abort
  if !s:is_note(expand('%:p')) | return | endif
  for l:g in ['TheNoteLink', 'TheNoteLinkOpen', 'TheNoteLinkTail']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  execute 'syntax match TheNoteLink /\[[^\]]*\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/'
        \ . ' contains=TheNoteLinkOpen,TheNoteLinkTail containedin=ALL'
  syntax match TheNoteLinkOpen /\[/ contained conceal
  execute 'syntax match TheNoteLinkTail /\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/ contained conceal'
  if hlexists('TheNoteMark') | silent! syntax clear TheNoteMark | endif
  syntax match TheNoteMark /^###\s\+\S.*$/ contains=TheNoteLink
  setlocal conceallevel=2 concealcursor=nvc
endfunction

augroup the_note_syntax
  autocmd!
  autocmd FileType,Syntax * call the_note#syntax()
  autocmd BufWinEnter *.md if s:is_note(expand('%:p')) | setlocal conceallevel=2 concealcursor=nvc | endif
augroup END

" ---------------------------------------------------------------- \a 未所属（up の無いノート）

function! the_note#orphans() abort
  let l:ids = filter(reverse(s:all_ids()),
        \ {_, id -> id !=# 'index' && s:title(id) !=# 'AI向けマニュアル' && empty(s:ups_in(s:read(id)))})
  if empty(l:ids)
    echo '未所属のノートはありません'
    return
  endif
  let l:items = []
  for l:id in l:ids
    let l:lines = s:read(l:id)
    let l:body = filter(s:body_in(l:lines), 'v:val !~# "^\\s*$" && v:val !~# "^#\\( \\|$\\)"')
    let l:t = s:title_in(l:lines, l:id)
    call add(l:items, [l:id, (l:t ==# l:id ? '（題なし）' : l:t)
          \ . (empty(l:body) ? '' : '  ' . strcharpart(trim(l:body[0]), 0, 40))])
  endfor
  call s:pick('未所属（' . len(l:ids) . '）: ', {id -> s:open(id)}, l:items)
endfunction

" ---------------------------------------------------------------- gs 本文の全文検索

function! the_note#grep_body() abort
  call s:autosave()
  let l:q = trim(input('全文検索: '))
  redraw
  if l:q ==# '' | return | endif
  let l:items = []
  if executable('rg')
    let l:out = systemlist('rg --vimgrep -F -S --no-messages -g "*.md" -- '
          \ . shellescape(l:q) . ' ' . shellescape(s:dir()))
    for l:o in l:out
      let l:m = matchlist(l:o, '^\(.\{-}\):\(\d\+\):\(\d\+\):\(.*\)$')
      if empty(l:m) || !s:is_note(l:m[1]) | continue | endif
      call add(l:items, {'filename': l:m[1], 'lnum': str2nr(l:m[2]),
            \ 'col': str2nr(l:m[3]), 'text': s:title(fnamemodify(l:m[1], ':t:r')) . ' | ' . trim(l:m[4])})
    endfor
  else
    for l:id in s:all_ids()
      let l:n = 0
      for l:line in readfile(s:path(l:id))
        let l:n += 1
        if stridx(tolower(l:line), tolower(l:q)) >= 0
          call add(l:items, {'filename': s:path(l:id), 'lnum': l:n,
                \ 'text': s:title(l:id) . ' | ' . trim(l:line)})
        endif
      endfor
    endfor
  endif
  if empty(l:items)
    echo '見つかりません: ' . l:q
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': '全文検索: ' . l:q})
  lopen
endfunction

" ---------------------------------------------------------------- zw 本文の一番下から書く

function! the_note#write_at_end() abort
  let l:lines = getline(1, '$')
  let l:d = s:down_start(l:lines)
  let l:end = l:d < 0 ? len(l:lines) : l:d     " 本文の終わり（1 から数えた行。down: の前）
  let l:last = l:end
  while l:last > 1 && getline(l:last) =~# '^\s*$'
    let l:last -= 1
  endwhile
  if l:last < l:end
    silent execute (l:last + 1) . ',' . l:end . 'delete _'
  endif
  call append(l:last, l:d < 0 ? ['', ''] : ['', '', ''])
  call cursor(l:last + 2, 1)
  startinsert
endfunction

" ---------------------------------------------------------------- mx チェックボックス

function! the_note#toggle_check() range abort
  for l:n in range(a:firstline, a:lastline)
    let l:line = getline(l:n)
    if l:line =~# '^\s*[-*] \[ \]'
      let l:line = substitute(l:line, '\[ \]', '[x]', '')
    elseif l:line =~# '^\s*[-*] \[[xX]\]'
      let l:line = substitute(l:line, '\[[xX]\]', '[ ]', '')
    elseif l:line =~# '^\s*[-*] '
      let l:line = substitute(l:line, '^\(\s*[-*]\) ', '\1 [ ] ', '')
    else
      let l:line = substitute(l:line, '^\(\s*\)', '\1- [ ] ', '')
    endif
    call setline(l:n, l:line)
  endfor
endfunction

" 挿入モードの Enter: - [ ] の行なら次の行にも - [ ] 。空の項目なら消してやめる
function! the_note#insert_cr() abort
  let l:line = getline('.')
  let l:m = matchlist(l:line, '^\(\s*[-*] \)\[[ xX]\] \?\(.*\)$')
  " 行の途中で押したときは、ふつうの Enter
  if empty(l:m) || col('.') <= len(l:line)
    return "\<CR>"
  endif
  if trim(l:m[2]) ==# ''
    return "\<C-u>"
  endif
  return "\<CR>" . l:m[1] . '[ ] '
endfunction

" ---------------------------------------------------------------- \v \V PC のクリップボードを貼る

function! the_note#paste_clipboard(how) abort
  if executable('wl-paste')
    let l:text = system('wl-paste --no-newline 2>/dev/null')
  elseif executable('xclip')
    let l:text = system('xclip -selection clipboard -o 2>/dev/null')
  else
    let l:text = getreg('+')
  endif
  if l:text ==# ''
    echo 'クリップボードが空です'
    return
  endif
  let l:save = [getreg('z'), getregtype('z')]
  call setreg('z', l:text, l:text =~# '\n' ? 'V' : 'v')
  execute 'normal! "z' . a:how
  call setreg('z', l:save[0], l:save[1])
endfunction

" ---------------------------------------------------------------- zl / zL リンクの表示名を変える

function! the_note#rename_link(keep) abort
  let l:all = getline(1, '$')
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:i = line('.') - 1
  if (!empty(l:r) && l:i >= l:r[0] && l:i <= l:r[1]) || (l:d >= 0 && l:i >= l:d)
    echo 'up と down の名前は、相手の題で決まります（題は相手のノートで nt / nT）'
    return
  endif
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0
      echo 'カーソルの所にリンクがありません'
      return
    endif
    if l:col >= l:m[1] && l:col < l:m[2] | break | endif
    let l:start = l:m[2]
  endwhile
  let l:parts = matchlist(l:m[0], s:link_pat)
  let l:name = trim(input('表示名: ', a:keep ? l:parts[1] : ''))
  redraw
  if l:name ==# '' | return | endif
  call setline('.', strpart(l:line, 0, l:m[1]) . '[' . l:name . '](' . l:parts[2] . '.md)'
        \ . strpart(l:line, l:m[2]))
endfunction
 ? v : substitute(v, l:from, l:to, 'g')})
    let l:new = s:render(l:new, s:downs_in(l:new))
    if l:new !=# l:old
      call s:store(l:c, l:new)
    endif
  endfor
endfunction

" nt: 空から題を入れる / nT: 今の題を残して直す
function! the_note#retitle(keep) abort
  let l:id = expand('%:t:r')
  let l:cur = s:title_in(getline(1, 20), l:id)
  let l:t = trim(input('題: ', a:keep && l:cur !=# l:id ? l:cur : ''))
  redraw
  if l:t ==# '' || l:t ==# l:cur | return | endif
  call the_note#set_title(l:t)
endfunction

function! the_note#set_title(title) abort
  let l:lnum = 0
  for l:i in range(1, min([line('$'), 20]))
    if getline(l:i) =~# '^#\( \|$\)'
      let l:lnum = l:i
      break
    endif
  endfor
  if l:lnum
    call setline(l:lnum, '# ' . a:title)
  else
    call append(0, '# ' . a:title)
  endif
  silent write
endfunction

" ---------------------------------------------------------------- 作る・開く

function! s:new_id() abort
  let l:t = localtime()
  while filereadable(s:path(strftime('%Y%m%d%H%M%S', l:t)))
    let l:t += 1
  endwhile
  return strftime('%Y%m%d%H%M%S', l:t)
endfunction

function! s:create(title, parent, ...) abort
  if !isdirectory(s:dir())
    call mkdir(s:dir(), 'p')
  endif
  let l:id = s:new_id()
  let l:lines = (a:0 && a:1 ? ['---', 'type: group', '---'] : []) + ['# ' . a:title]
  if a:parent !=# ''
    " a:2 は印の文字（印の子）
    let l:lines += s:head_lines([a:parent], a:0 > 1 && a:2 !=# ''
          \ ? {a:parent: [substitute(a:2, '[][]', '', 'g'), s:anchor(a:2)]} : {})
  endif
  call writefile(l:lines + ['', ''], s:path(l:id))
  if a:parent !=# ''
    call s:update(a:parent)
  endif
  return l:id
endfunction

" 開く。今のノートを「戻る」の履歴に積む（how='back'/'forward' は履歴を辿るとき）
function! s:open(id, ...) abort
  let l:how = a:0 ? a:1 : ''
  if &modified && expand('%:p') !=# ''
    silent update
  endif
  let l:cur = s:is_note(expand('%:p')) ? expand('%:t:r') : ''
  execute 'edit' fnameescape(s:path(a:id))
  if l:cur ==# '' || l:cur ==# a:id | return | endif
  let w:the_note_back = get(w:, 'the_note_back', [])
  let w:the_note_fwd = get(w:, 'the_note_fwd', [])
  if l:how ==# 'back'
    call add(w:the_note_fwd, l:cur)
  else
    call add(w:the_note_back, l:cur)
    if l:how ==# '' | let w:the_note_fwd = [] | endif
  endif
endfunction

" ⌫ 戻る / \. 戻るを戻す
function! the_note#go_back() abort
  call s:walk('the_note_back', 'back')
endfunction

function! the_note#go_forward() abort
  call s:walk('the_note_fwd', 'forward')
endfunction

function! s:walk(var, how) abort
  let l:list = get(w:, a:var, [])
  while !empty(l:list) && !filereadable(s:path(l:list[-1]))
    call remove(l:list, -1)
  endwhile
  if empty(l:list)
    echo a:how ==# 'back' ? 'これより前はありません' : 'これより先はありません'
    return
  endif
  call s:open(remove(l:list, -1), a:how)
endfunction

" _ 直前のノートと往復
function! the_note#go_previous() abort
  let l:list = get(w:, 'the_note_back', [])
  if empty(l:list)
    echo '直前のノートはありません'
    return
  endif
  call s:open(l:list[-1])
endfunction

" Tab / Shift+Tab 次の / 前のリンクへ
function! the_note#jump_link(forward) abort
  if search(s:link_pat, a:forward ? 'w' : 'bw') == 0
    echo 'リンクがありません'
  endif
endfunction

" with_link = 1 なら、カーソル行の直下にリンクも入れる（\h）
" 題は聞かない（あとで nt / nT で付ける）。題を渡せばそれを使う（試験用）
" \g  今のノートの下にグループ（本文を書かないノート）を作る
function! the_note#new_group() abort
  let l:self = expand('%:t:r')
  let l:parent = s:is_group(l:self) && l:self !=# 'index' && s:title(l:self) !=# '日記' ? l:self : s:topic_root()
  let l:id = s:create('', l:parent, 1)
  call s:open(l:id)
  call s:goto_body_end()
  echo 'グループを作りました。題は nt で'
endfunction

" :TheNoteGroup  今のノートをグループにする / やめる
function! the_note#toggle_group() abort
  let l:id = expand('%:t:r')
  let l:lines = s:full_lines(bufnr('%'))
  let l:n = s:yaml_len(l:lines)
  if s:is_group(l:id) && l:id !=# 'index'
    let l:yaml = filter(l:lines[1 : l:n - 2], 'trim(v:val) !=# "type: group"')
    let l:new = (empty(l:yaml) ? [] : ['---'] + l:yaml + ['---']) + l:lines[l:n :]
    let l:msg = 'グループをやめました'
  elseif l:n > 0
    let l:new = l:lines[: l:n - 2] + ['type: group'] + l:lines[l:n - 1 :]
    let l:msg = 'グループにしました'
  else
    let l:new = ['---', 'type: group', '---'] + l:lines
    let l:msg = 'グループにしました'
  endif
  if !get(b:, 'the_note_show_yaml', 0)
    let b:the_note_yaml = []
  endif
  call s:set_buffer(bufnr('%'), l:new)
  silent write
  " 子の context: / group: を振り分け直す
  for l:c in s:children(l:id)
    call s:update(l:c)
  endfor
  echo l:msg
endfunction

" 先頭の YAML は画面から外して b:the_note_yaml に覚える（一切表示しない）。保存のときだけファイルに戻す。\y で出す・隠す
function! s:full_lines(buf) abort
  let l:lines = getbufline(a:buf, 1, '$')
  " 読み直したばかりで YAML がバッファにあるときは、覚えている方を足さない
  if s:yaml_len(l:lines[: 30]) > 0 | return l:lines | endif
  return getbufvar(a:buf, 'the_note_yaml', []) + l:lines
endfunction

" 履歴に残さず、変更の印も変えずに、バッファの行を書き換える
function! s:quiet(cmd) abort
  let l:mod = &l:modified
  let l:ul = &l:undolevels
  setlocal undolevels=-1
  execute a:cmd
  let &l:undolevels = l:ul
  let &l:modified = l:mod
endfunction

function! s:hide_yaml() abort
  if get(b:, 'the_note_show_yaml', 0) | return | endif
  let l:n = s:yaml_len(getline(1, 30))
  if l:n == 0 | return | endif
  let b:the_note_yaml = getline(1, l:n)
  call s:quiet('silent 1,' . l:n . 'delete _')
endfunction

function! s:yaml_put_back() abort
  let l:y = get(b:, 'the_note_yaml', [])
  if empty(l:y) || get(b:, 'the_note_show_yaml', 0) || s:yaml_len(getline(1, 30)) > 0 | return | endif
  let b:the_note_view = winsaveview()
  silent! undojoin
  call append(0, l:y)
endfunction

function! s:yaml_take_out() abort
  if !exists('b:the_note_view') | return | endif
  let l:n = len(get(b:, 'the_note_yaml', []))
  if l:n > 0 && s:yaml_len(getline(1, 30)) == l:n
    silent! undojoin
    silent execute '1,' . l:n . 'delete _'
  endif
  setlocal nomodified
  call winrestview(b:the_note_view)
  unlet b:the_note_view
endfunction

function! the_note#toggle_yaml() abort
  if get(b:, 'the_note_show_yaml', 0)
    let b:the_note_show_yaml = 0
    call s:hide_yaml()
    echo 'YAML を隠す'
  else
    let b:the_note_show_yaml = 1
    let l:y = get(b:, 'the_note_yaml', [])
    let b:the_note_yaml = []
    let s:tmp = l:y
    if !empty(l:y) | call s:quiet('call append(0, s:tmp)') | endif
    echo empty(l:y) ? 'YAML はありません' : 'YAML を表示'
  endif
endfunction

" \o  どこにも所属しないノートを作る（あとで \a から、または AI がつなぐ）
function! the_note#new_orphan() abort
  let l:id = s:create('', '')
  call s:open(l:id)
  call the_note#write_at_end()
endfunction

" \h は関係も聞く（d: 子 / u: 親 / o: 本文のリンクだけ。Enter は d）。a:2 で関係を渡せば聞かない
" \n  何を作るか聞く: Enter 子 / m 印の子 / h 子＋この下にリンク / u 親 / o 本文のリンクだけ
function! the_note#new_note() abort
  echo '作る  Enter: 子  m: 印の子  h: 子＋この下にリンク  u: 親  o: 本文のリンクだけ  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\r" || l:c ==# "\<CR>" || l:c ==# 'd'
    call the_note#new_child(0, '', 'd')
  elseif l:c ==# 'h'
    call the_note#new_child(1, '', 'd')
  elseif l:c ==# 'u' || l:c ==# 'o'
    call the_note#new_child(1, '', l:c)
  elseif l:c ==# 'm'
    call s:pick_mark()
  else
    echo 'やめました'
  endif
endfunction

" このノートの印から選ぶ（カーソルより上で一番近い印が先頭）
function! s:pick_mark() abort
  let l:marks = []
  let l:near = -1
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(1, l:d < 0 ? line('$') : l:d)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# ''
      call add(l:marks, [string(l:n), '・' . l:t])
      if l:n <= line('.') | let l:near = len(l:marks) - 1 | endif
    endif
  endfor
  if empty(l:marks)
    echo 'このノートに印がありません（行の最後に * で印）'
    return
  endif
  let l:items = reverse(copy(l:marks))
  if l:near >= 0
    call filter(l:items, 'v:val[0] !=# l:marks[l:near][0]')
    call insert(l:items, l:marks[l:near])
  endif
  call s:pick('どの印の子: ', {n -> the_note#new_mark_child(str2nr(n))}, l:items)
endfunction

" lnum の印の子を作る（親の行は [印](ID.md#印)）
function! the_note#new_mark_child(lnum, ...) abort
  let l:t = s:mark_text(getline(a:lnum))
  if l:t ==# '' | return | endif
  let l:id = s:create(a:0 ? a:1 : '', expand('%:t:r'), 0, l:t)
  call s:open(l:id)
  call the_note#write_at_end()
endfunction

function! the_note#new_child(with_link, ...) abort
  let l:self = expand('%:t:r')
  let l:rel = a:0 >= 2 ? a:2 : (a:with_link && !a:0 ? s:ask_rel('d') : 'd')
  if l:rel ==# '' | return | endif
  let l:id = s:create(a:0 ? a:1 : '', l:rel ==# 'd' ? l:self : '')
  if a:with_link
    call append(s:link_anchor(), s:link(l:id))
  endif
  if l:rel ==# 'u'
    call s:relate(l:id, 'u')
  endif
  call s:open(l:id)
  " down の中に書かないよう、本文の終わりから書き始める
  call the_note#write_at_end()
endfunction

function! s:ensure_index() abort
  if !filereadable(s:path('index'))
    if !isdirectory(s:dir()) | call mkdir(s:dir(), 'p') | endif
    call writefile(['# index', '', ''], s:path('index'))
  endif
endfunction

" \i  index を開く（無ければ作る）
function! the_note#index() abort
  call s:ensure_index()
  call s:open('index')
endfunction

" 「日記」のノートに親が無ければ index の下に置く（index ができる前に作った日記のため）
function! s:diary_under_index(group) abort
  let l:lines = s:read(a:group)
  if !empty(s:ups_in(l:lines)) | return | endif
  call s:ensure_index()
  call s:store(a:group, s:add_ups(l:lines, ['index']))
  call s:update('index')
endfunction

function! the_note#diary() abort
  let l:today = strftime('%Y-%m-%d')
  let l:id = s:find_by_title(l:today)
  let l:group = s:find_by_title('日記')
  if l:group !=# ''
    call s:diary_under_index(l:group)
  endif
  if l:id ==# ''
    let l:group = s:find_by_title('日記')
    if l:group ==# ''
      call s:ensure_index()
      let l:group = s:create('日記', 'index', 1)
    endif
    call s:diary_under_index(l:group)
    let l:id = s:create(l:today, l:group)
  endif
  call s:open(l:id)
  call s:goto_body_end()
endfunction

" 本文にリンクを入れる行（この行の下に入れる）。ふつうはカーソル行。
" カーソルが題・up・down の中なら、本文の終わり
function! s:link_anchor() abort
  let l:all = getline(1, '$')
  let l:i = line('.') - 1
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:in_head = !empty(l:r) ? l:i <= l:r[1] : l:all[l:i] =~# '^#\( \|$\)' && l:i == match(l:all, '^#\( \|$\)')
  if !l:in_head && (l:d < 0 || l:i < l:d)
    return line('.')
  endif
  let l:n = l:d < 0 ? len(l:all) : l:d
  while l:n > 1 && l:all[l:n - 1] =~# '^\s*$'
    let l:n -= 1
  endwhile
  " 本文が空なら、見出し（題・context/group）の下に空行を1つ入れて、その下に置く
  let l:t = match(l:all, '^#\( \|$\)')
  let l:head_end = !empty(l:r) ? l:r[1] + 1 : (l:t < 0 ? s:yaml_len(l:all) : l:t + 1)
  if l:n <= l:head_end
    call append(l:head_end, '')
    return l:head_end + 1
  endif
  return l:n
endfunction

" 本文の最後の行へ（down: より上）
function! s:goto_body_end() abort
  let l:d = s:down_start(getline(1, '$'))
  let l:n = l:d < 0 ? line('$') : l:d
  while l:n > 1 && getline(l:n) =~# '^\s*$'
    let l:n -= 1
  endwhile
  call cursor(l:n, 1)
endfunction

" カーソルの下のリンク（無ければその行の最初のリンク）を開く
function! the_note#follow() abort
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:first = ''
  let l:anchor = ''
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0 | break | endif
    let l:ml = matchlist(l:m[0], s:link_pat)
    if l:first ==# '' | let [l:first, l:anchor] = [l:ml[2], l:ml[3]] | endif
    if l:col >= l:m[1] && l:col < l:m[2]
      let [l:first, l:anchor] = [l:ml[2], l:ml[3]]
      break
    endif
    let l:start = l:m[2]
  endwhile
  if l:first ==# ''
    execute "normal! \<CR>"
  elseif filereadable(s:path(l:first))
    call s:open(l:first)
    if l:anchor !=# '' | call s:goto_mark(l:anchor) | endif
  else
    echohl WarningMsg | echo 'ノートがありません: ' . l:first | echohl None
  endif
endfunction

" ---------------------------------------------------------------- バックリンク

function! the_note#backlinks() abort
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:skip = s:ups_in(l:lines) + s:downs_in(l:lines) + [l:id]
  let l:items = []
  for l:c in s:grep('(' . l:id . '.md', 0)
    if index(l:skip, l:c) >= 0 | continue | endif
    let l:cl = s:read(l:c)
    if index(s:links_in(s:body_in(l:cl)), l:id) < 0 | continue | endif
    let l:lnum = match(l:cl, '\V(' . l:id . '.md)') + 1
    call add(l:items, {'filename': s:path(l:c), 'lnum': l:lnum,
          \ 'text': s:title_in(l:cl, l:c)})
  endfor
  if empty(l:items)
    echo 'バックリンクはありません'
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': 'バックリンク: ' . s:title_in(l:lines, l:id)})
  lopen
endfunction

" ---------------------------------------------------------------- 選ぶ（\l と :TheNoteFind）

" a:1 = 候補の id（v:none なら全部）・a:2 = {'query': 最初の文字, 'create': 1 なら「＋ 新しく作る」}
function! s:pick(prompt, callback, ...) abort
  let l:opts = a:0 >= 2 ? a:2 : {}
  let s:pk = {'all': [], 'shown': [], 'query': get(l:opts, 'query', ''), 'cur': 0,
        \ 'cb': a:callback, 'prompt': a:prompt, 'create': get(l:opts, 'create', 0)}
  for l:id in (a:0 && type(a:1) == v:t_list ? a:1 : reverse(s:all_ids()))
    call add(s:pk.all, type(l:id) == v:t_list ? l:id : [l:id, s:title(l:id)])
  endfor
  let s:pk.win = popup_create([], {
        \ 'minwidth': 50, 'maxwidth': 80, 'minheight': 1, 'maxheight': 15,
        \ 'border': [], 'padding': [0, 1, 0, 1], 'cursorline': 1,
        \ 'mapping': 0, 'filter': function('s:pick_filter')})
  call s:pick_draw()
endfunction

function! s:pick_draw() abort
  let l:words = split(tolower(s:pk.query))
  let s:pk.shown = filter(copy(s:pk.all),
        \ {_, v -> empty(filter(copy(l:words), {_, w -> stridx(tolower(v[1]), w) < 0}))})
  if s:pk.create && trim(s:pk.query) !=# ''
    call add(s:pk.shown, ['+', '＋ 新しく作る: ' . trim(s:pk.query)])
  endif
  let s:pk.cur = min([s:pk.cur, max([len(s:pk.shown) - 1, 0])])
  let l:text = empty(s:pk.shown) ? ['（なし）'] : map(copy(s:pk.shown), 'v:val[1]')
  call popup_settext(s:pk.win, l:text)
  call popup_setoptions(s:pk.win, {'title': ' ' . s:pk.prompt . s:pk.query . '▏ '})
  call win_execute(s:pk.win, 'call cursor(' . (s:pk.cur + 1) . ', 1)')
endfunction

function! s:pick_filter(win, key) abort
  if a:key ==# "\<Esc>" || a:key ==# "\<C-c>"
    call popup_close(a:win)
  elseif a:key ==# "\<CR>"
    call popup_close(a:win)
    if !empty(s:pk.shown)
      call s:pk.cb(s:pk.shown[s:pk.cur][0])
    endif
  elseif index(["\<Down>", "\<C-j>", "\<C-n>"], a:key) >= 0
    let s:pk.cur = min([s:pk.cur + 1, max([len(s:pk.shown) - 1, 0])])
    call s:pick_draw()
  elseif index(["\<Up>", "\<C-k>", "\<C-p>"], a:key) >= 0
    let s:pk.cur = max([s:pk.cur - 1, 0])
    call s:pick_draw()
  elseif a:key ==# "\<BS>" || a:key ==# "\<C-h>"
    let s:pk.query = strcharpart(s:pk.query, 0, strchars(s:pk.query) - 1)
    let s:pk.cur = 0
    call s:pick_draw()
  elseif a:key[0] !=# "\x80" && a:key !~# '^[\x00-\x1f]'
    let s:pk.query .= a:key
    let s:pk.cur = 0
    call s:pick_draw()
  endif
  return 1
endfunction

" ---------------------------------------------------------------- 印（行の最後の *）と gs / \l / \m の画面

" 印は「### 語」の行（#### などは印にしない）
function! s:mark_text(line) abort
  if a:line !~# '^###\s\+\S' | return '' | endif
  let l:t = trim(a:line[3:])
  let l:m = matchlist(l:t, '^' . s:link_pat . '
endfunction

" 印へのリンクの # のあと（[]()# は除き、空白は %20）
function! s:anchor(text) abort
  return substitute(substitute(a:text, '[][()#]', '', 'g'), ' ', '%20', 'g')
endfunction

" くらべるとき用（%20 と空白を同じに）
function! s:anchor_key(a) abort
  return substitute(substitute(a:a, '%20', ' ', 'g'), '[][()#]', '', 'g')
endfunction

function! s:goto_mark(anchor) abort
  for l:n in range(1, line('$'))
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' && s:anchor_key(l:t) ==# s:anchor_key(a:anchor)
      call cursor(l:n, 1)
      normal! zz
      return
    endif
  endfor
endfunction

" 最初の範囲: 今のノートが入っているグループ（無ければ親をたどる。見つからなければ index）
function! s:home_group(id) abort
  let l:seen = {}
  let l:todo = [a:id]
  while !empty(l:todo)
    let l:i = remove(l:todo, 0)
    if has_key(l:seen, l:i) | continue | endif
    let l:seen[l:i] = 1
    if s:is_group(l:i) | return l:i | endif
    let l:todo += s:ups_in(s:read(l:i))
  endwhile
  return s:exists('index') ? 'index' : '*'
endfunction

function! s:here() abort
  return s:is_note(expand('%:p')) ? expand('%:t:r') : 'index'
endfunction

" gs  探して開く
function! the_note#browse_open() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), '*', 2, 0, {'self': s:here()})
endfunction

" \m  今のノートの印の一覧
function! the_note#browse_marks() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), s:here(), 1, 0, {'only_marks': 1})
endfunction

" \l  探してリンクを入れる
function! the_note#insert_link() abort
  call s:autosave()
  call the_note#browse#start('link', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'lnum': line('.'), 'self': s:here()})
endfunction

" \k  このノートの印へのリンクを入れる（このノートの印だけの一覧）
function! the_note#link_here() abort
  silent! update
  call the_note#browse#start('link', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'lnum': line('.'), 'only_marks': 1})
endfunction

function! s:row_link(row, ...) abort
  let [l:kind, l:id, l:lnum] = a:row
  if l:kind ==# 'mark'
    let l:t = s:mark_text(get(s:read(l:id), l:lnum - 1, ''))
    if l:t !=# ''
      return '[' . (a:0 ? a:1 : substitute(l:t, '[][]', '', 'g')) . '](' . l:id . '.md#' . s:anchor(l:t) . ')'
    endif
  endif
  return a:0 ? '[' . a:1 . '](' . l:id . '.md)' : s:link(l:id)
endfunction

function! s:ask_create(q) abort
  echo '「' . a:q . '」を新しく作る？  y / Enter: 作る  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  return l:c ==# 'y' || l:c ==# "\r" || l:c ==# "\<CR>"
endfunction

" 画面で選んだあと（rows は [種類, ID, 行]）。試験からも呼べる
function! the_note#browse_done(ctx, query, rows, ...) abort
  let l:rows = a:rows
  let l:q = trim(a:query)
  if a:ctx.purpose ==# 'markpick'
    if empty(l:rows) || bufnr('%') != a:ctx.buf | return | endif
    let l:r = l:rows[0]
    let l:t = s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, ''))
    if l:t ==# '' | return | endif
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': bufnr('%'), 'mark_id': l:r[1], 'mark_text': l:t})
    return
  endif
  if a:ctx.purpose ==# 'groupadd'
    if bufnr('%') != a:ctx.buf | return | endif
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      let l:g = s:create(l:q, s:topic_root(), 1)
    else
      let l:g = l:rows[0][1]
    endif
    if s:is_group(l:g) && l:g !=# 'index' && the_note#add_mark_to_group(l:g, a:ctx.mark_id, a:ctx.mark_text)
      echo '「' . a:ctx.mark_text . '」を ' . s:title(l:g) . ' に載せました'
    endif
    return
  endif
  if a:ctx.purpose ==# 'open'
    if empty(l:rows) | return | endif
    let [l:kind, l:id, l:lnum] = l:rows[0]
    call s:open(l:id)
    if l:kind ==# 'mark' | call s:goto_mark(s:mark_text(get(s:read(l:id), str2nr(l:lnum) - 1, ''))) | endif
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  if a:ctx.purpose ==# 'visual'
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      call the_note#link_selection_apply('+', l:q, 'd')
    elseif l:rows[0][0] ==# 'mark'
      let l:line = getline(s:sel.lnum)
      call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . s:row_link(l:rows[0], s:sel.text) . strpart(l:line, s:sel.end))
      silent write
    else
      call the_note#link_selection_apply(l:rows[0][1], '', 'o')
    endif
    return
  endif
  call cursor(a:ctx.lnum, 1)
  if empty(l:rows)
    if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
    let l:rows = [['note', s:create(l:q, ''), 1]]
  endif
  let l:self = expand('%:t:r')
  if s:is_group(l:self) && l:self !=# 'index' && !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " グループで印を選んだら、そのグループに載せる
    silent! update
    for l:r in filter(copy(l:rows), 'v:val[0] ==# "mark"')
      call the_note#add_mark_to_group(l:self, l:r[1], s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, '')))
    endfor
    call filter(l:rows, 'v:val[0] !=# "mark"')
    if empty(l:rows) | return | endif
  endif
  if !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " 印へのリンクは本文のこの下に入れる
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:rows), 's:row_link(v:val)'))
    call cursor(l:at + len(l:rows), 1)
    return
  endif
  call s:place(map(copy(l:rows), 'v:val[1]'), a:0 > 1 ? a:2 : s:ask_where(len(l:rows)))
endfunction

" 印の行（無ければカーソルより上で一番近い印）。[行, 印の文字]
function! s:mark_here() abort
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(min([line('.'), l:d < 0 ? line('$') : l:d]), 1, -1)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' | return [l:n, l:t] | endif
  endfor
  return [0, '']
endfunction

" 印をグループに載せる（グループの down の、ノートのかたまりの先頭に [印](ID.md#印)）
function! the_note#add_mark_to_group(group, id, text) abort
  let l:r = s:list_mark(a:group, a:id, a:text)
  if l:r | call s:update(a:id) | endif
  return l:r
endfunction

function! s:list_mark(group, id, text) abort
  if trim(a:text) ==# '' | return 0 | endif
  let l:line = '[' . substitute(a:text, '[][]', '', 'g') . '](' . a:id . '.md#' . s:anchor(a:text) . ')'
  let l:lines = s:read(a:group)
  if index(map(copy(l:lines), 's:anchor_key(v:val)'), s:anchor_key(l:line)) >= 0 | return 0 | endif
  let l:tidy = s:down_list(l:lines)
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$' | call remove(l:tidy, -1) | endwhile
  call s:place_new(l:tidy, a:id, l:line)
  let l:d = s:down_start(l:lines)
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  let l:backs = s:backs_in(l:lines)
  call s:store(a:group, l:base + ['', 'down:'] + l:tidy
        \ + (empty(l:backs) ? [] : ['', 'backlinks:'] + map(l:backs, 's:link(v:val)')) + [''])
  return 1
endfunction

" mg: 自分の印を検索 → 全分類グループを検索 → 追加
function! the_note#mark_to_group() abort
  call s:autosave()
  call the_note#browse#start('markpick', s:dir(), s:here(), 1, 0, {'buf': bufnr('%')})
endfunction

function! s:topic_root() abort
  call s:ensure_index()
  return 'index'
endfunction

" \j は日付ノートそのものを開く。旧ジャーナルの統合は移行ツールで行う。
function! the_note#journal() abort
  call the_note#diary()
endfunction

" AI向けマニュアルは分類インデックスではなく、独立した管理ノート
function! the_note#manual() abort
  let l:id = s:find_by_title('AI向けマニュアル')
  if l:id ==# ''
    echo 'AI向けマニュアルがありません'
    return
  endif
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 置く（\l・\p）
"   h  本文のカーソル行の直下にリンクを入れる
"   u  今のノートの up: に足す
"   d  相手の up: に今のノートを足す（今のノートの down に出る）

" ---------------------------------------------------------------- 範囲選択して \l
" 選んだ文字で探す。既存のノートを選べばリンクに、「＋ 新しく作る」なら
" 選んだ文字を題にしたノートを作ってリンクに。そのあと関係を聞く

function! the_note#link_selection(...) abort
  let [l:l1, l:c1] = getpos("'<")[1:2]
  let [l:l2, l:c2] = getpos("'>")[1:2]
  if l:l1 != l:l2
    echohl WarningMsg | echo '1行の中だけ選んでください' | echohl None
    return
  endif
  let l:line = getline(l:l1)
  let l:end = l:c2 - 1 + len(matchstr(l:line[l:c2 - 1 :], '.'))
  let s:sel = {'buf': bufnr('%'), 'lnum': l:l1, 'start': l:c1 - 1, 'end': l:end,
        \ 'text': l:line[l:c1 - 1 : l:end - 1]}
  if trim(s:sel.text) ==# '' | return | endif
  if a:0 && a:1
    silent! update
    call the_note#browse#start('visual', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'query': '', 'only_marks': 1})
    return
  endif
  call the_note#browse#start('visual', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'query': trim(s:sel.text), 'self': s:here()})
endfunction

function! s:link_selection_done(id) abort
  if bufnr('%') != s:sel.buf | return | endif
  let l:new = a:id ==# '+'
  let l:rel = s:ask_rel(l:new ? 'd' : 'o')
  if l:rel ==# '' | return | endif
  call the_note#link_selection_apply(a:id, l:new ? trim(s:pk.query) : '', l:rel)
endfunction

" 試験からも呼べるように分けてある。id が '+' なら title で作る
function! the_note#link_selection_apply(id, title, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# '+'
    let l:id = s:create(a:title, a:rel ==# 'd' ? l:self : '')
  else
    let l:id = a:id
    if a:rel ==# 'd' | call s:relate(l:id, 'd') | endif
  endif
  let l:line = getline(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
  if a:rel ==# 'u' | call s:relate(l:id, 'u') | endif
  silent write
endfunction

" 関係を聞く: d = down（相手が子）/ u = up（相手が親）/ o = 本文のリンクだけ
function! s:ask_rel(default) abort
  let l:names = {'d': 'd', 'u': 'u', 'o': 'o'}
  echo '関係  d: down（子）  u: 親  o: 本文のリンクだけ  （Enter: ' . a:default . '  q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\<CR>" || l:c ==# "\r" | return a:default | endif
  if !has_key(l:names, l:c) | echo 'やめました' | endif
  return get(l:names, l:c, '')
endfunction

" 今のノートと相手の関係を書く（d: 相手の up に自分・u: 自分の up に相手）
function! s:relate(id, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# l:self | return | endif
  if a:rel ==# 'd'
    let l:old = s:read(a:id)
    let l:new = s:add_ups(l:old, [l:self])
    if l:new !=# l:old | call s:store(a:id, l:new) | endif
  elseif a:rel ==# 'u'
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), s:add_ups(getline(1, '$'), [a:id]))
    call winrestview(l:view)
  endif
endfunction

" \p  ヤンク（コピー）したリンクを全部、置き場所を選んで足す
" 置き場所を渡せば聞かない（試験用）
function! the_note#paste_links(...) abort
  let l:ids = []
  let l:text = getreg('"')
  let l:found = s:links_in(split(l:text, "\n"))
  call substitute(l:text, '\<' . s:id_pat . '\.md\>', '\=add(l:found, submatch(1))', 'g')
  for l:id in l:found
    if index(l:ids, l:id) < 0 && filereadable(s:path(l:id))
      call add(l:ids, l:id)
    endif
  endfor
  if empty(l:ids)
    echohl WarningMsg | echo 'ヤンクしたものにノートのリンクがありません（yn で今のノートのリンクをヤンクできます）' | echohl None
    return
  endif
  call s:place(l:ids, a:0 ? a:1 : s:ask_where(len(l:ids)))
endfunction

" yn  今のノートのリンクをヤンクする
function! the_note#yank_link() abort
  let l:link = s:link(expand('%:t:r'))
  call setreg('"', l:link . "\n", 'V')
  if executable('wl-copy')
    call system('wl-copy', l:link)
  endif
  echo 'ヤンク: ' . l:link
endfunction

function! s:ask_where(...) abort
  let l:n = a:0 ? '（' . a:1 . ' 件）' : ''
  echo '置き場所' . l:n . '  h: 本文のこの下  u: 親  d: down  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if index(['h', 'u', 'd'], l:c) < 0 | echo 'やめました' | return '' | endif
  return l:c
endfunction

function! s:place(ids, where) abort
  let l:self = expand('%:t:r')
  let l:ids = filter(copy(a:ids), 'v:val !=# l:self')
  if a:where ==# '' || empty(l:ids) | return | endif
  if a:where ==# 'h'
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:ids), 's:link(v:val)'))
    call cursor(l:at + len(l:ids), 1)
  elseif a:where ==# 'u'
    let l:new = s:add_ups(getline(1, '$'), l:ids)
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
    silent write
  else
    for l:t in l:ids
      let l:old = s:read(l:t)
      let l:new = s:add_ups(l:old, [l:self])
      if l:new !=# l:old
        call s:store(l:t, l:new)
      endif
    endfor
    silent write
  endif
  echo {'h': '本文に', 'u': 'up に', 'd': 'down に'}[a:where] . ' ' . len(l:ids) . ' 件足しました'
endfunction

" up: にリンクを足した中身を返す（すでにあるものは足さない。up: が無ければ題の下に作る）
function! s:add_ups(lines, ids) abort
  let l:have = s:ups_in(a:lines)
  let l:add = filter(copy(a:ids), 'index(l:have, v:val) < 0')
  if empty(l:add) | return copy(a:lines) | endif
  return s:with_ups(a:lines, l:have + l:add)
endfunction

function! the_note#find() abort
  call s:pick('開く: ', {id -> s:open(id)})
endfunction

" ---------------------------------------------------------------- up/down の窓（\t）

let s:panel_name = 'the-note-panel'

function! s:panel_win() abort
  return bufwinnr(bufnr(s:panel_name))
endfunction

function! the_note#panel_toggle() abort
  let l:w = s:panel_win()
  if l:w > 0
    execute l:w . 'close'
    return
  endif
  execute 'botright vertical 32new' s:panel_name
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nonumber norelativenumber nowrap winfixwidth nomodifiable
  setlocal cursorline signcolumn=no
  nnoremap <buffer><silent> <CR> :call <SID>panel_open()<CR>
  nnoremap <buffer><silent> q    :close<CR>
  wincmd p
  call the_note#panel_refresh()
endfunction

function! the_note#panel_refresh() abort
  let l:pb = bufnr(s:panel_name)
  if l:pb < 0 || s:panel_win() < 0 | return | endif
  if !s:is_note(expand('%:p')) | return | endif
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:text = []
  let l:ids = []
  for l:u in s:ups_in(l:lines)
    call add(l:text, (s:is_group(l:u) ? '▣ ' : '↑ ') . s:title(l:u)) | call add(l:ids, l:u)
  endfor
  call add(l:text, '◎ ' . s:title_in(l:lines, l:id)) | call add(l:ids, '')
  for l:d in s:downs_in(l:lines)
    call add(l:text, '↓ ' . s:title(l:d)) | call add(l:ids, l:d)
  endfor
  call setbufvar(l:pb, '&modifiable', 1)
  silent call deletebufline(l:pb, 1, '$')
  call setbufline(l:pb, 1, l:text)
  call setbufvar(l:pb, '&modifiable', 0)
  call setbufvar(l:pb, 'the_note_ids', l:ids)
endfunction

function! s:panel_open() abort
  let l:id = get(get(b:, 'the_note_ids', []), line('.') - 1, '')
  if l:id ==# '' | return | endif
  wincmd p
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 全部作り直す

function! the_note#rebuild() abort
  let l:children = {}
  let l:backs = {}
  let l:lines = {}
  for l:id in s:all_ids()
    let l:lines[l:id] = s:read(l:id)
    for l:p in s:ups_in(l:lines[l:id])
      let l:children[l:p] = add(get(l:children, l:p, []), l:id)
    endfor
    for l:t in uniq(sort(s:plain_links(s:body_in(l:lines[l:id]))))
      if l:t !=# l:id | let l:backs[l:t] = add(get(l:backs, l:t, []), l:id) | endif
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:kids = filter(reverse(sort(get(l:children, l:id, []))), 's:plain_child(l:lines[v:val], l:id)')
    let l:new = s:render(l:old, l:kids, reverse(sort(get(l:backs, l:id, []))), s:mark_rel(l:id))
    if l:new !=# l:old
      call s:store(l:id, l:new)
      let l:n += 1
    endif
  endfor
  echo '作り直したノート: ' . l:n
endfunction


" ---------------------------------------------------------------- 自動で保存

" Gnosis と同じく、最後の変更から少し待つ（挿入中も）＋離れるとき即保存。
let s:autosave_timers = {}
let s:autosave_busy = 0

function! s:cancel_autosave(buf) abort
  let l:key = string(a:buf)
  if has_key(s:autosave_timers, l:key)
    call timer_stop(remove(s:autosave_timers, l:key))
  endif
endfunction

function! s:schedule_autosave() abort
  if !has('timers') || s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  let l:buf = bufnr('%')
  call s:cancel_autosave(l:buf)
  let s:autosave_timers[string(l:buf)] = timer_start(
        \ max([100, get(g:, 'the_note_autosave_delay', 1500)]), function('s:autosave_now', [l:buf]))
endfunction

function! s:autosave_now(buf, timer) abort
  let l:key = string(a:buf)
  if get(s:autosave_timers, l:key, -1) != a:timer | return | endif
  call remove(s:autosave_timers, l:key)
  " 別バッファへの移動は BufLeave / WinLeave で保存する
  if bufnr('%') != a:buf || !&modified | return | endif
  " 選択中・コマンド入力中・オペレータ待ちは編集位置を壊さないように延期
  if mode(1) !~# '^\%(n$\|i\|R\)' || pumvisible()
    call s:schedule_autosave()
    return
  endif
  call s:autosave()
endfunction

function! s:autosave() abort
  if s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  call s:cancel_autosave(bufnr('%'))
  let s:autosave_busy = 1
  try
    " 強制上書きはしない。通常の保存フックを通す
    silent update
  catch
    echohl WarningMsg
    echomsg 'the-note: 自動保存できません: ' . v:exception
    echohl None
  finally
    let s:autosave_busy = 0
  endtry
endfunction

function! s:save_all_notes() abort
  " 終了時は隠れている変更済みノートも保存する。移動だけは autocmd を抑え、
  " 保存そのものには通常のフックを使う。
  for l:b in getbufinfo({'bufmodified': 1})
    if s:is_note(l:b.name)
      try
        execute 'noautocmd keepalt hide buffer' l:b.bufnr
        call s:autosave()
      catch
        echohl WarningMsg
        echomsg 'the-note: 終了時の保存に失敗: ' . v:exception
        echohl None
      endtry
    endif
  endfor
endfunction

augroup the_note_autosave
  autocmd!
  autocmd VimLeavePre * nested call s:save_all_notes()
augroup END

" ---------------------------------------------------------------- リンクの見た目

highlight default TheNoteLink ctermfg=75 guifg=#5fafff
highlight default TheNoteURL ctermfg=75 cterm=NONE guifg=#5fafff gui=NONE
highlight default TheNoteMark ctermfg=214 cterm=bold guifg=#ffaf00 gui=bold

" リンクは [題](ID.md) の「題」だけを青く見せる。インサートモードのときだけ、カーソルの行を全部見せる
function! the_note#syntax() abort
  if !s:is_note(expand('%:p')) | return | endif
  for l:g in ['TheNoteLink', 'TheNoteLinkOpen', 'TheNoteLinkTail', 'TheNoteURL']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  execute 'syntax match TheNoteLink /\[[^\]]*\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/'
        \ . ' contains=TheNoteLinkOpen,TheNoteLinkTail containedin=ALL'
  syntax match TheNoteLinkOpen /\[/ contained conceal
  execute 'syntax match TheNoteLinkTail /\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/ contained conceal'
  if hlexists('TheNoteMark') | silent! syntax clear TheNoteMark | endif
  syntax match TheNoteMark /^###\s\+\S.*$/ contains=TheNoteLink,TheNoteURL
  syntax match TheNoteURL /https\?:\/\/[^[:space:]<>()"']\+/ containedin=ALL contains=NONE
  setlocal conceallevel=2 concealcursor=nvc
endfunction

augroup the_note_syntax
  autocmd!
  autocmd FileType,Syntax * call the_note#syntax()
  autocmd BufWinEnter *.md if s:is_note(expand('%:p')) | setlocal conceallevel=2 concealcursor=nvc | endif
augroup END

" ---------------------------------------------------------------- \a 未所属（up の無いノート）

function! the_note#orphans() abort
  let l:ids = filter(reverse(s:all_ids()),
        \ {_, id -> id !=# 'index' && s:title(id) !=# 'AI向けマニュアル' && empty(s:ups_in(s:read(id)))})
  if empty(l:ids)
    echo '未所属のノートはありません'
    return
  endif
  let l:items = []
  for l:id in l:ids
    let l:lines = s:read(l:id)
    let l:body = filter(s:body_in(l:lines), 'v:val !~# "^\\s*$" && v:val !~# "^#\\( \\|$\\)"')
    let l:t = s:title_in(l:lines, l:id)
    call add(l:items, [l:id, (l:t ==# l:id ? '（題なし）' : l:t)
          \ . (empty(l:body) ? '' : '  ' . strcharpart(trim(l:body[0]), 0, 40))])
  endfor
  call s:pick('未所属（' . len(l:ids) . '）: ', {id -> s:open(id)}, l:items)
endfunction

" ---------------------------------------------------------------- gs 本文の全文検索

function! the_note#grep_body() abort
  call s:autosave()
  let l:q = trim(input('全文検索: '))
  redraw
  if l:q ==# '' | return | endif
  let l:items = []
  if executable('rg')
    let l:out = systemlist('rg --vimgrep -F -S --no-messages -g "*.md" -- '
          \ . shellescape(l:q) . ' ' . shellescape(s:dir()))
    for l:o in l:out
      let l:m = matchlist(l:o, '^\(.\{-}\):\(\d\+\):\(\d\+\):\(.*\)$')
      if empty(l:m) || !s:is_note(l:m[1]) | continue | endif
      call add(l:items, {'filename': l:m[1], 'lnum': str2nr(l:m[2]),
            \ 'col': str2nr(l:m[3]), 'text': s:title(fnamemodify(l:m[1], ':t:r')) . ' | ' . trim(l:m[4])})
    endfor
  else
    for l:id in s:all_ids()
      let l:n = 0
      for l:line in readfile(s:path(l:id))
        let l:n += 1
        if stridx(tolower(l:line), tolower(l:q)) >= 0
          call add(l:items, {'filename': s:path(l:id), 'lnum': l:n,
                \ 'text': s:title(l:id) . ' | ' . trim(l:line)})
        endif
      endfor
    endfor
  endif
  if empty(l:items)
    echo '見つかりません: ' . l:q
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': '全文検索: ' . l:q})
  lopen
endfunction

" ---------------------------------------------------------------- zw 本文の一番下から書く

function! the_note#write_at_end() abort
  let l:lines = getline(1, '$')
  let l:d = s:down_start(l:lines)
  let l:end = l:d < 0 ? len(l:lines) : l:d     " 本文の終わり（1 から数えた行。down: の前）
  let l:last = l:end
  while l:last > 1 && getline(l:last) =~# '^\s*$'
    let l:last -= 1
  endwhile
  if l:last < l:end
    silent execute (l:last + 1) . ',' . l:end . 'delete _'
  endif
  call append(l:last, l:d < 0 ? ['', ''] : ['', '', ''])
  call cursor(l:last + 2, 1)
  startinsert
endfunction

" ---------------------------------------------------------------- mx チェックボックス

function! the_note#toggle_check() range abort
  for l:n in range(a:firstline, a:lastline)
    let l:line = getline(l:n)
    if l:line =~# '^\s*[-*] \[ \]'
      let l:line = substitute(l:line, '\[ \]', '[x]', '')
    elseif l:line =~# '^\s*[-*] \[[xX]\]'
      let l:line = substitute(l:line, '\[[xX]\]', '[ ]', '')
    elseif l:line =~# '^\s*[-*] '
      let l:line = substitute(l:line, '^\(\s*[-*]\) ', '\1 [ ] ', '')
    else
      let l:line = substitute(l:line, '^\(\s*\)', '\1- [ ] ', '')
    endif
    call setline(l:n, l:line)
  endfor
endfunction

" 挿入モードの Enter: - [ ] の行なら次の行にも - [ ] 。空の項目なら消してやめる
function! the_note#insert_cr() abort
  let l:line = getline('.')
  let l:m = matchlist(l:line, '^\(\s*[-*] \)\[[ xX]\] \?\(.*\)$')
  " 行の途中で押したときは、ふつうの Enter
  if empty(l:m) || col('.') <= len(l:line)
    return "\<CR>"
  endif
  if trim(l:m[2]) ==# ''
    return "\<C-u>"
  endif
  return "\<CR>" . l:m[1] . '[ ] '
endfunction

" ---------------------------------------------------------------- \v \V PC のクリップボードを貼る

function! the_note#paste_clipboard(how) abort
  if executable('wl-paste')
    let l:text = system('wl-paste --no-newline 2>/dev/null')
  elseif executable('xclip')
    let l:text = system('xclip -selection clipboard -o 2>/dev/null')
  else
    let l:text = getreg('+')
  endif
  if l:text ==# ''
    echo 'クリップボードが空です'
    return
  endif
  let l:save = [getreg('z'), getregtype('z')]
  call setreg('z', l:text, l:text =~# '\n' ? 'V' : 'v')
  execute 'normal! "z' . a:how
  call setreg('z', l:save[0], l:save[1])
endfunction

" ---------------------------------------------------------------- zl / zL リンクの表示名を変える

function! the_note#rename_link(keep) abort
  let l:all = getline(1, '$')
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:i = line('.') - 1
  if (!empty(l:r) && l:i >= l:r[0] && l:i <= l:r[1]) || (l:d >= 0 && l:i >= l:d)
    echo 'up と down の名前は、相手の題で決まります（題は相手のノートで nt / nT）'
    return
  endif
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0
      echo 'カーソルの所にリンクがありません'
      return
    endif
    if l:col >= l:m[1] && l:col < l:m[2] | break | endif
    let l:start = l:m[2]
  endwhile
  let l:parts = matchlist(l:m[0], s:link_pat)
  let l:name = trim(input('表示名: ', a:keep ? l:parts[1] : ''))
  redraw
  if l:name ==# '' | return | endif
  call setline('.', strpart(l:line, 0, l:m[1]) . '[' . l:name . '](' . l:parts[2] . '.md)'
        \ . strpart(l:line, l:m[2]))
endfunction
)
  return empty(l:m) ? l:t : l:m[1]
endfunction

" 印へのリンクの # のあと（[]()# は除き、空白は %20）
function! s:anchor(text) abort
  return substitute(substitute(a:text, '[][()#]', '', 'g'), ' ', '%20', 'g')
endfunction

" くらべるとき用（%20 と空白を同じに）
function! s:anchor_key(a) abort
  return substitute(substitute(a:a, '%20', ' ', 'g'), '[][()#]', '', 'g')
endfunction

function! s:goto_mark(anchor) abort
  for l:n in range(1, line('$'))
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' && s:anchor_key(l:t) ==# s:anchor_key(a:anchor)
      call cursor(l:n, 1)
      normal! zz
      return
    endif
  endfor
endfunction

" 最初の範囲: 今のノートが入っているグループ（無ければ親をたどる。見つからなければ index）
function! s:home_group(id) abort
  let l:seen = {}
  let l:todo = [a:id]
  while !empty(l:todo)
    let l:i = remove(l:todo, 0)
    if has_key(l:seen, l:i) | continue | endif
    let l:seen[l:i] = 1
    if s:is_group(l:i) | return l:i | endif
    let l:todo += s:ups_in(s:read(l:i))
  endwhile
  return s:exists('index') ? 'index' : '*'
endfunction

function! s:here() abort
  return s:is_note(expand('%:p')) ? expand('%:t:r') : 'index'
endfunction

" gs  探して開く
function! the_note#browse_open() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), '*', 2, 0, {'self': s:here()})
endfunction

" \m  今のノートの印の一覧
function! the_note#browse_marks() abort
  call s:autosave()
  call the_note#browse#start('open', s:dir(), s:here(), 1, 0, {'only_marks': 1})
endfunction

" \l  探してリンクを入れる
function! the_note#insert_link() abort
  call s:autosave()
  call the_note#browse#start('link', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'lnum': line('.'), 'self': s:here()})
endfunction

" \k  このノートの印へのリンクを入れる（このノートの印だけの一覧）
function! the_note#link_here() abort
  silent! update
  call the_note#browse#start('link', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'lnum': line('.'), 'only_marks': 1})
endfunction

function! s:row_link(row, ...) abort
  let [l:kind, l:id, l:lnum] = a:row
  if l:kind ==# 'mark'
    let l:t = s:mark_text(get(s:read(l:id), l:lnum - 1, ''))
    if l:t !=# ''
      return '[' . (a:0 ? a:1 : substitute(l:t, '[][]', '', 'g')) . '](' . l:id . '.md#' . s:anchor(l:t) . ')'
    endif
  endif
  return a:0 ? '[' . a:1 . '](' . l:id . '.md)' : s:link(l:id)
endfunction

function! s:ask_create(q) abort
  echo '「' . a:q . '」を新しく作る？  y / Enter: 作る  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  return l:c ==# 'y' || l:c ==# "\r" || l:c ==# "\<CR>"
endfunction

" 画面で選んだあと（rows は [種類, ID, 行]）。試験からも呼べる
function! the_note#browse_done(ctx, query, rows, ...) abort
  let l:rows = a:rows
  let l:q = trim(a:query)
  if a:ctx.purpose ==# 'markpick'
    if empty(l:rows) || bufnr('%') != a:ctx.buf | return | endif
    let l:r = l:rows[0]
    let l:t = s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, ''))
    if l:t ==# '' | return | endif
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': bufnr('%'), 'mark_id': l:r[1], 'mark_text': l:t})
    return
  endif
  if a:ctx.purpose ==# 'groupadd'
    if bufnr('%') != a:ctx.buf | return | endif
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      let l:g = s:create(l:q, s:topic_root(), 1)
    else
      let l:g = l:rows[0][1]
    endif
    if s:is_group(l:g) && l:g !=# 'index' && the_note#add_mark_to_group(l:g, a:ctx.mark_id, a:ctx.mark_text)
      echo '「' . a:ctx.mark_text . '」を ' . s:title(l:g) . ' に載せました'
    endif
    return
  endif
  if a:ctx.purpose ==# 'open'
    if empty(l:rows) | return | endif
    let [l:kind, l:id, l:lnum] = l:rows[0]
    call s:open(l:id)
    if l:kind ==# 'mark' | call s:goto_mark(s:mark_text(get(s:read(l:id), str2nr(l:lnum) - 1, ''))) | endif
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  if a:ctx.purpose ==# 'visual'
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      call the_note#link_selection_apply('+', l:q, 'd')
    elseif l:rows[0][0] ==# 'mark'
      let l:line = getline(s:sel.lnum)
      call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . s:row_link(l:rows[0], s:sel.text) . strpart(l:line, s:sel.end))
      silent write
    else
      call the_note#link_selection_apply(l:rows[0][1], '', 'o')
    endif
    return
  endif
  call cursor(a:ctx.lnum, 1)
  if empty(l:rows)
    if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
    let l:rows = [['note', s:create(l:q, ''), 1]]
  endif
  let l:self = expand('%:t:r')
  if s:is_group(l:self) && l:self !=# 'index' && !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " グループで印を選んだら、そのグループに載せる
    silent! update
    for l:r in filter(copy(l:rows), 'v:val[0] ==# "mark"')
      call the_note#add_mark_to_group(l:self, l:r[1], s:mark_text(get(s:read(l:r[1]), l:r[2] - 1, '')))
    endfor
    call filter(l:rows, 'v:val[0] !=# "mark"')
    if empty(l:rows) | return | endif
  endif
  if !empty(filter(copy(l:rows), 'v:val[0] ==# "mark"'))
    " 印へのリンクは本文のこの下に入れる
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:rows), 's:row_link(v:val)'))
    call cursor(l:at + len(l:rows), 1)
    return
  endif
  call s:place(map(copy(l:rows), 'v:val[1]'), a:0 > 1 ? a:2 : s:ask_where(len(l:rows)))
endfunction

" 印の行（無ければカーソルより上で一番近い印）。[行, 印の文字]
function! s:mark_here() abort
  let l:d = s:down_start(getline(1, '$'))
  for l:n in range(min([line('.'), l:d < 0 ? line('$') : l:d]), 1, -1)
    let l:t = s:mark_text(getline(l:n))
    if l:t !=# '' | return [l:n, l:t] | endif
  endfor
  return [0, '']
endfunction

" 印をグループに載せる（グループの down の、ノートのかたまりの先頭に [印](ID.md#印)）
function! the_note#add_mark_to_group(group, id, text) abort
  let l:r = s:list_mark(a:group, a:id, a:text)
  if l:r | call s:update(a:id) | endif
  return l:r
endfunction

function! s:list_mark(group, id, text) abort
  if trim(a:text) ==# '' | return 0 | endif
  let l:line = '[' . substitute(a:text, '[][]', '', 'g') . '](' . a:id . '.md#' . s:anchor(a:text) . ')'
  let l:lines = s:read(a:group)
  if index(map(copy(l:lines), 's:anchor_key(v:val)'), s:anchor_key(l:line)) >= 0 | return 0 | endif
  let l:tidy = s:down_list(l:lines)
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$' | call remove(l:tidy, -1) | endwhile
  call s:place_new(l:tidy, a:id, l:line)
  let l:d = s:down_start(l:lines)
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  let l:backs = s:backs_in(l:lines)
  call s:store(a:group, l:base + ['', 'down:'] + l:tidy
        \ + (empty(l:backs) ? [] : ['', 'backlinks:'] + map(l:backs, 's:link(v:val)')) + [''])
  return 1
endfunction

" mg: 自分の印を検索 → 全分類グループを検索 → 追加
function! the_note#mark_to_group() abort
  call s:autosave()
  call the_note#browse#start('markpick', s:dir(), s:here(), 1, 0, {'buf': bufnr('%')})
endfunction

function! s:topic_root() abort
  call s:ensure_index()
  return 'index'
endfunction

" \j は日付ノートそのものを開く。旧ジャーナルの統合は移行ツールで行う。
function! the_note#journal() abort
  call the_note#diary()
endfunction

" AI向けマニュアルは分類インデックスではなく、独立した管理ノート
function! the_note#manual() abort
  let l:id = s:find_by_title('AI向けマニュアル')
  if l:id ==# ''
    echo 'AI向けマニュアルがありません'
    return
  endif
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 置く（\l・\p）
"   h  本文のカーソル行の直下にリンクを入れる
"   u  今のノートの up: に足す
"   d  相手の up: に今のノートを足す（今のノートの down に出る）

" ---------------------------------------------------------------- 範囲選択して \l
" 選んだ文字で探す。既存のノートを選べばリンクに、「＋ 新しく作る」なら
" 選んだ文字を題にしたノートを作ってリンクに。そのあと関係を聞く

function! the_note#link_selection(...) abort
  let [l:l1, l:c1] = getpos("'<")[1:2]
  let [l:l2, l:c2] = getpos("'>")[1:2]
  if l:l1 != l:l2
    echohl WarningMsg | echo '1行の中だけ選んでください' | echohl None
    return
  endif
  let l:line = getline(l:l1)
  let l:end = l:c2 - 1 + len(matchstr(l:line[l:c2 - 1 :], '.'))
  let s:sel = {'buf': bufnr('%'), 'lnum': l:l1, 'start': l:c1 - 1, 'end': l:end,
        \ 'text': l:line[l:c1 - 1 : l:end - 1]}
  if trim(s:sel.text) ==# '' | return | endif
  if a:0 && a:1
    silent! update
    call the_note#browse#start('visual', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'query': '', 'only_marks': 1})
    return
  endif
  call the_note#browse#start('visual', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'query': trim(s:sel.text), 'self': s:here()})
endfunction

function! s:link_selection_done(id) abort
  if bufnr('%') != s:sel.buf | return | endif
  let l:new = a:id ==# '+'
  let l:rel = s:ask_rel(l:new ? 'd' : 'o')
  if l:rel ==# '' | return | endif
  call the_note#link_selection_apply(a:id, l:new ? trim(s:pk.query) : '', l:rel)
endfunction

" 試験からも呼べるように分けてある。id が '+' なら title で作る
function! the_note#link_selection_apply(id, title, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# '+'
    let l:id = s:create(a:title, a:rel ==# 'd' ? l:self : '')
  else
    let l:id = a:id
    if a:rel ==# 'd' | call s:relate(l:id, 'd') | endif
  endif
  let l:line = getline(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
  if a:rel ==# 'u' | call s:relate(l:id, 'u') | endif
  silent write
endfunction

" 関係を聞く: d = down（相手が子）/ u = up（相手が親）/ o = 本文のリンクだけ
function! s:ask_rel(default) abort
  let l:names = {'d': 'd', 'u': 'u', 'o': 'o'}
  echo '関係  d: down（子）  u: 親  o: 本文のリンクだけ  （Enter: ' . a:default . '  q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if l:c ==# "\<CR>" || l:c ==# "\r" | return a:default | endif
  if !has_key(l:names, l:c) | echo 'やめました' | endif
  return get(l:names, l:c, '')
endfunction

" 今のノートと相手の関係を書く（d: 相手の up に自分・u: 自分の up に相手）
function! s:relate(id, rel) abort
  let l:self = expand('%:t:r')
  if a:id ==# l:self | return | endif
  if a:rel ==# 'd'
    let l:old = s:read(a:id)
    let l:new = s:add_ups(l:old, [l:self])
    if l:new !=# l:old | call s:store(a:id, l:new) | endif
  elseif a:rel ==# 'u'
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), s:add_ups(getline(1, '$'), [a:id]))
    call winrestview(l:view)
  endif
endfunction

" \p  ヤンク（コピー）したリンクを全部、置き場所を選んで足す
" 置き場所を渡せば聞かない（試験用）
function! the_note#paste_links(...) abort
  let l:ids = []
  let l:text = getreg('"')
  let l:found = s:links_in(split(l:text, "\n"))
  call substitute(l:text, '\<' . s:id_pat . '\.md\>', '\=add(l:found, submatch(1))', 'g')
  for l:id in l:found
    if index(l:ids, l:id) < 0 && filereadable(s:path(l:id))
      call add(l:ids, l:id)
    endif
  endfor
  if empty(l:ids)
    echohl WarningMsg | echo 'ヤンクしたものにノートのリンクがありません（yn で今のノートのリンクをヤンクできます）' | echohl None
    return
  endif
  call s:place(l:ids, a:0 ? a:1 : s:ask_where(len(l:ids)))
endfunction

" yn  今のノートのリンクをヤンクする
function! the_note#yank_link() abort
  let l:link = s:link(expand('%:t:r'))
  call setreg('"', l:link . "\n", 'V')
  if executable('wl-copy')
    call system('wl-copy', l:link)
  endif
  echo 'ヤンク: ' . l:link
endfunction

function! s:ask_where(...) abort
  let l:n = a:0 ? '（' . a:1 . ' 件）' : ''
  echo '置き場所' . l:n . '  h: 本文のこの下  u: 親  d: down  （q / Esc: やめる）'
  let l:c = getcharstr()
  redraw
  if index(['h', 'u', 'd'], l:c) < 0 | echo 'やめました' | return '' | endif
  return l:c
endfunction

function! s:place(ids, where) abort
  let l:self = expand('%:t:r')
  let l:ids = filter(copy(a:ids), 'v:val !=# l:self')
  if a:where ==# '' || empty(l:ids) | return | endif
  if a:where ==# 'h'
    let l:at = s:link_anchor()
    call append(l:at, map(copy(l:ids), 's:link(v:val)'))
    call cursor(l:at + len(l:ids), 1)
  elseif a:where ==# 'u'
    let l:new = s:add_ups(getline(1, '$'), l:ids)
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
    silent write
  else
    for l:t in l:ids
      let l:old = s:read(l:t)
      let l:new = s:add_ups(l:old, [l:self])
      if l:new !=# l:old
        call s:store(l:t, l:new)
      endif
    endfor
    silent write
  endif
  echo {'h': '本文に', 'u': 'up に', 'd': 'down に'}[a:where] . ' ' . len(l:ids) . ' 件足しました'
endfunction

" up: にリンクを足した中身を返す（すでにあるものは足さない。up: が無ければ題の下に作る）
function! s:add_ups(lines, ids) abort
  let l:have = s:ups_in(a:lines)
  let l:add = filter(copy(a:ids), 'index(l:have, v:val) < 0')
  if empty(l:add) | return copy(a:lines) | endif
  return s:with_ups(a:lines, l:have + l:add)
endfunction

function! the_note#find() abort
  call s:pick('開く: ', {id -> s:open(id)})
endfunction

" ---------------------------------------------------------------- up/down の窓（\t）

let s:panel_name = 'the-note-panel'

function! s:panel_win() abort
  return bufwinnr(bufnr(s:panel_name))
endfunction

function! the_note#panel_toggle() abort
  let l:w = s:panel_win()
  if l:w > 0
    execute l:w . 'close'
    return
  endif
  execute 'botright vertical 32new' s:panel_name
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nonumber norelativenumber nowrap winfixwidth nomodifiable
  setlocal cursorline signcolumn=no
  nnoremap <buffer><silent> <CR> :call <SID>panel_open()<CR>
  nnoremap <buffer><silent> q    :close<CR>
  wincmd p
  call the_note#panel_refresh()
endfunction

function! the_note#panel_refresh() abort
  let l:pb = bufnr(s:panel_name)
  if l:pb < 0 || s:panel_win() < 0 | return | endif
  if !s:is_note(expand('%:p')) | return | endif
  let l:id = expand('%:t:r')
  let l:lines = getline(1, '$')
  let l:text = []
  let l:ids = []
  for l:u in s:ups_in(l:lines)
    call add(l:text, (s:is_group(l:u) ? '▣ ' : '↑ ') . s:title(l:u)) | call add(l:ids, l:u)
  endfor
  call add(l:text, '◎ ' . s:title_in(l:lines, l:id)) | call add(l:ids, '')
  for l:d in s:downs_in(l:lines)
    call add(l:text, '↓ ' . s:title(l:d)) | call add(l:ids, l:d)
  endfor
  call setbufvar(l:pb, '&modifiable', 1)
  silent call deletebufline(l:pb, 1, '$')
  call setbufline(l:pb, 1, l:text)
  call setbufvar(l:pb, '&modifiable', 0)
  call setbufvar(l:pb, 'the_note_ids', l:ids)
endfunction

function! s:panel_open() abort
  let l:id = get(get(b:, 'the_note_ids', []), line('.') - 1, '')
  if l:id ==# '' | return | endif
  wincmd p
  call s:open(l:id)
endfunction

" ---------------------------------------------------------------- 全部作り直す

function! the_note#rebuild() abort
  let l:children = {}
  let l:backs = {}
  let l:lines = {}
  for l:id in s:all_ids()
    let l:lines[l:id] = s:read(l:id)
    for l:p in s:ups_in(l:lines[l:id])
      let l:children[l:p] = add(get(l:children, l:p, []), l:id)
    endfor
    for l:t in uniq(sort(s:plain_links(s:body_in(l:lines[l:id]))))
      if l:t !=# l:id | let l:backs[l:t] = add(get(l:backs, l:t, []), l:id) | endif
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:kids = filter(reverse(sort(get(l:children, l:id, []))), 's:plain_child(l:lines[v:val], l:id)')
    let l:new = s:render(l:old, l:kids, reverse(sort(get(l:backs, l:id, []))), s:mark_rel(l:id))
    if l:new !=# l:old
      call s:store(l:id, l:new)
      let l:n += 1
    endif
  endfor
  echo '作り直したノート: ' . l:n
endfunction


" ---------------------------------------------------------------- 自動で保存

" Gnosis と同じく、最後の変更から少し待つ（挿入中も）＋離れるとき即保存。
let s:autosave_timers = {}
let s:autosave_busy = 0

function! s:cancel_autosave(buf) abort
  let l:key = string(a:buf)
  if has_key(s:autosave_timers, l:key)
    call timer_stop(remove(s:autosave_timers, l:key))
  endif
endfunction

function! s:schedule_autosave() abort
  if !has('timers') || s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  let l:buf = bufnr('%')
  call s:cancel_autosave(l:buf)
  let s:autosave_timers[string(l:buf)] = timer_start(
        \ max([100, get(g:, 'the_note_autosave_delay', 1500)]), function('s:autosave_now', [l:buf]))
endfunction

function! s:autosave_now(buf, timer) abort
  let l:key = string(a:buf)
  if get(s:autosave_timers, l:key, -1) != a:timer | return | endif
  call remove(s:autosave_timers, l:key)
  " 別バッファへの移動は BufLeave / WinLeave で保存する
  if bufnr('%') != a:buf || !&modified | return | endif
  " 選択中・コマンド入力中・オペレータ待ちは編集位置を壊さないように延期
  if mode(1) !~# '^\%(n$\|i\|R\)' || pumvisible()
    call s:schedule_autosave()
    return
  endif
  call s:autosave()
endfunction

function! s:autosave() abort
  if s:autosave_busy || !&modified || &readonly || &buftype !=# '' || !s:is_note(expand('%:p'))
    return
  endif
  call s:cancel_autosave(bufnr('%'))
  let s:autosave_busy = 1
  try
    " 強制上書きはしない。通常の保存フックを通す
    silent update
  catch
    echohl WarningMsg
    echomsg 'the-note: 自動保存できません: ' . v:exception
    echohl None
  finally
    let s:autosave_busy = 0
  endtry
endfunction

function! s:save_all_notes() abort
  " 終了時は隠れている変更済みノートも保存する。移動だけは autocmd を抑え、
  " 保存そのものには通常のフックを使う。
  for l:b in getbufinfo({'bufmodified': 1})
    if s:is_note(l:b.name)
      try
        execute 'noautocmd keepalt hide buffer' l:b.bufnr
        call s:autosave()
      catch
        echohl WarningMsg
        echomsg 'the-note: 終了時の保存に失敗: ' . v:exception
        echohl None
      endtry
    endif
  endfor
endfunction

augroup the_note_autosave
  autocmd!
  autocmd VimLeavePre * nested call s:save_all_notes()
augroup END

" ---------------------------------------------------------------- リンクの見た目

highlight default TheNoteLink ctermfg=75 guifg=#5fafff
highlight default TheNoteMark ctermfg=214 cterm=bold guifg=#ffaf00 gui=bold

" リンクは [題](ID.md) の「題」だけを青く見せる。インサートモードのときだけ、カーソルの行を全部見せる
function! the_note#syntax() abort
  if !s:is_note(expand('%:p')) | return | endif
  for l:g in ['TheNoteLink', 'TheNoteLinkOpen', 'TheNoteLinkTail']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  execute 'syntax match TheNoteLink /\[[^\]]*\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/'
        \ . ' contains=TheNoteLinkOpen,TheNoteLinkTail containedin=ALL'
  syntax match TheNoteLinkOpen /\[/ contained conceal
  execute 'syntax match TheNoteLinkTail /\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/ contained conceal'
  if hlexists('TheNoteMark') | silent! syntax clear TheNoteMark | endif
  syntax match TheNoteMark /^###\s\+\S.*$/ contains=TheNoteLink
  setlocal conceallevel=2 concealcursor=nvc
endfunction

augroup the_note_syntax
  autocmd!
  autocmd FileType,Syntax * call the_note#syntax()
  autocmd BufWinEnter *.md if s:is_note(expand('%:p')) | setlocal conceallevel=2 concealcursor=nvc | endif
augroup END

" ---------------------------------------------------------------- \a 未所属（up の無いノート）

function! the_note#orphans() abort
  let l:ids = filter(reverse(s:all_ids()),
        \ {_, id -> id !=# 'index' && s:title(id) !=# 'AI向けマニュアル' && empty(s:ups_in(s:read(id)))})
  if empty(l:ids)
    echo '未所属のノートはありません'
    return
  endif
  let l:items = []
  for l:id in l:ids
    let l:lines = s:read(l:id)
    let l:body = filter(s:body_in(l:lines), 'v:val !~# "^\\s*$" && v:val !~# "^#\\( \\|$\\)"')
    let l:t = s:title_in(l:lines, l:id)
    call add(l:items, [l:id, (l:t ==# l:id ? '（題なし）' : l:t)
          \ . (empty(l:body) ? '' : '  ' . strcharpart(trim(l:body[0]), 0, 40))])
  endfor
  call s:pick('未所属（' . len(l:ids) . '）: ', {id -> s:open(id)}, l:items)
endfunction

" ---------------------------------------------------------------- gs 本文の全文検索

function! the_note#grep_body() abort
  call s:autosave()
  let l:q = trim(input('全文検索: '))
  redraw
  if l:q ==# '' | return | endif
  let l:items = []
  if executable('rg')
    let l:out = systemlist('rg --vimgrep -F -S --no-messages -g "*.md" -- '
          \ . shellescape(l:q) . ' ' . shellescape(s:dir()))
    for l:o in l:out
      let l:m = matchlist(l:o, '^\(.\{-}\):\(\d\+\):\(\d\+\):\(.*\)$')
      if empty(l:m) || !s:is_note(l:m[1]) | continue | endif
      call add(l:items, {'filename': l:m[1], 'lnum': str2nr(l:m[2]),
            \ 'col': str2nr(l:m[3]), 'text': s:title(fnamemodify(l:m[1], ':t:r')) . ' | ' . trim(l:m[4])})
    endfor
  else
    for l:id in s:all_ids()
      let l:n = 0
      for l:line in readfile(s:path(l:id))
        let l:n += 1
        if stridx(tolower(l:line), tolower(l:q)) >= 0
          call add(l:items, {'filename': s:path(l:id), 'lnum': l:n,
                \ 'text': s:title(l:id) . ' | ' . trim(l:line)})
        endif
      endfor
    endfor
  endif
  if empty(l:items)
    echo '見つかりません: ' . l:q
    return
  endif
  call setloclist(0, l:items, 'r')
  call setloclist(0, [], 'a', {'title': '全文検索: ' . l:q})
  lopen
endfunction

" ---------------------------------------------------------------- zw 本文の一番下から書く

function! the_note#write_at_end() abort
  let l:lines = getline(1, '$')
  let l:d = s:down_start(l:lines)
  let l:end = l:d < 0 ? len(l:lines) : l:d     " 本文の終わり（1 から数えた行。down: の前）
  let l:last = l:end
  while l:last > 1 && getline(l:last) =~# '^\s*$'
    let l:last -= 1
  endwhile
  if l:last < l:end
    silent execute (l:last + 1) . ',' . l:end . 'delete _'
  endif
  call append(l:last, l:d < 0 ? ['', ''] : ['', '', ''])
  call cursor(l:last + 2, 1)
  startinsert
endfunction

" ---------------------------------------------------------------- mx チェックボックス

function! the_note#toggle_check() range abort
  for l:n in range(a:firstline, a:lastline)
    let l:line = getline(l:n)
    if l:line =~# '^\s*[-*] \[ \]'
      let l:line = substitute(l:line, '\[ \]', '[x]', '')
    elseif l:line =~# '^\s*[-*] \[[xX]\]'
      let l:line = substitute(l:line, '\[[xX]\]', '[ ]', '')
    elseif l:line =~# '^\s*[-*] '
      let l:line = substitute(l:line, '^\(\s*[-*]\) ', '\1 [ ] ', '')
    else
      let l:line = substitute(l:line, '^\(\s*\)', '\1- [ ] ', '')
    endif
    call setline(l:n, l:line)
  endfor
endfunction

" 挿入モードの Enter: - [ ] の行なら次の行にも - [ ] 。空の項目なら消してやめる
function! the_note#insert_cr() abort
  let l:line = getline('.')
  let l:m = matchlist(l:line, '^\(\s*[-*] \)\[[ xX]\] \?\(.*\)$')
  " 行の途中で押したときは、ふつうの Enter
  if empty(l:m) || col('.') <= len(l:line)
    return "\<CR>"
  endif
  if trim(l:m[2]) ==# ''
    return "\<C-u>"
  endif
  return "\<CR>" . l:m[1] . '[ ] '
endfunction

" ---------------------------------------------------------------- \v \V PC のクリップボードを貼る

function! the_note#paste_clipboard(how) abort
  if executable('wl-paste')
    let l:text = system('wl-paste --no-newline 2>/dev/null')
  elseif executable('xclip')
    let l:text = system('xclip -selection clipboard -o 2>/dev/null')
  else
    let l:text = getreg('+')
  endif
  if l:text ==# ''
    echo 'クリップボードが空です'
    return
  endif
  let l:save = [getreg('z'), getregtype('z')]
  call setreg('z', l:text, l:text =~# '\n' ? 'V' : 'v')
  execute 'normal! "z' . a:how
  call setreg('z', l:save[0], l:save[1])
endfunction

" ---------------------------------------------------------------- zl / zL リンクの表示名を変える

function! the_note#rename_link(keep) abort
  let l:all = getline(1, '$')
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:i = line('.') - 1
  if (!empty(l:r) && l:i >= l:r[0] && l:i <= l:r[1]) || (l:d >= 0 && l:i >= l:d)
    echo 'up と down の名前は、相手の題で決まります（題は相手のノートで nt / nT）'
    return
  endif
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0
      echo 'カーソルの所にリンクがありません'
      return
    endif
    if l:col >= l:m[1] && l:col < l:m[2] | break | endif
    let l:start = l:m[2]
  endwhile
  let l:parts = matchlist(l:m[0], s:link_pat)
  let l:name = trim(input('表示名: ', a:keep ? l:parts[1] : ''))
  redraw
  if l:name ==# '' | return | endif
  call setline('.', strpart(l:line, 0, l:m[1]) . '[' . l:name . '](' . l:parts[2] . '.md)'
        \ . strpart(l:line, l:m[2]))
endfunction
