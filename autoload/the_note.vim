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
" グループは先頭の YAML に type: group（ふだんは隠す。gy で出す）。down: から下（ファイルの最後）はプログラムが書く。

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
" 保存の形（autoload/the_note/fmt.vim）。vault の .the-note/format が 2 なら、ファイルは新しい形（🔖・アイコン）
function! s:fmt2() abort
  return the_note#fmt#Format(s:dir()) >= 2
endfunction

" 形式 3（区切りと tag・2026-12-14）: 読み書きの変換もブロックの解析も bin/thenote.py の一つの処理で
function! s:fmt3() abort
  return the_note#fmt#Format(s:dir()) >= 3
endfunction

function! s:py3() abort
  if !exists('s:py3_ready')
    py3 import sys, vim
    py3 sys.path.insert(0, vim.eval("s:root()") + "/bin")
    py3 import thenote as _tn
    py3 _A = lambda i: vim.eval('a:%d' % i)
    let s:py3_ready = 1
  endif
endfunction

" Python の式を評価する。引数は式の中で _A(1)、_A(2) … で読む
function! the_note#py(expr, ...) abort
  call s:py3()
  return py3eval(a:expr)
endfunction

function! s:to_int(lines) abort
  if !s:fmt2() | return a:lines | endif
  if !s:fmt3() | return the_note#fmt#ToInternal(a:lines) | endif
  call s:py3()
  let l:v = s:dir()
  return py3eval('_tn.to_internal(vim.eval("a:lines"), _tn.file_paths(vim.eval("l:v")))')
endfunction

function! s:to_file(lines) abort
  if !s:fmt2() | return a:lines | endif
  if !s:fmt3() | return the_note#fmt#ToFile(a:lines) | endif
  call s:py3()
  let l:v = s:dir()
  return py3eval('_tn.to_file(vim.eval("a:lines"), _tn.file_paths(vim.eval("l:v")))')
endfunction

function! s:readnote(p, ...) abort
  let l:l = a:0 ? readfile(a:p, '', a:1) : readfile(a:p)
  return s:to_int(l:l)
endfunction

function! s:writenote(lines, p) abort
  return writefile(s:to_file(a:lines), a:p)
endfunction

" 開いたバッファ（ファイルの形）を中の形にする（取り消しの履歴に残さない・変更なしのまま）
function! s:buf_internal(buf) abort
  if !s:fmt2() | return | endif
  let l:raw = getbufline(a:buf, 1, '$')
  let l:int = s:to_int(l:raw)
  if l:int ==# l:raw | return | endif
  let l:mod = getbufvar(a:buf, '&modified')
  let l:ul = getbufvar(a:buf, '&undolevels')
  call setbufvar(a:buf, '&undolevels', -1)
  call setbufline(a:buf, 1, l:int)
  if len(l:raw) > len(l:int) | silent call deletebufline(a:buf, len(l:int) + 1, '$') | endif
  call setbufvar(a:buf, '&undolevels', l:ul)
  call setbufvar(a:buf, '&modified', l:mod)
endfunction

function! the_note#readnote(p) abort
  return s:readnote(a:p)
endfunction

function! s:read(id) abort
  let l:p = s:path(a:id)
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b)
    return s:full_lines(l:b)
  endif
  return filereadable(l:p) ? s:readnote(l:p) : []
endfunction

" ---------------------------------------------------------------- 読む

function! s:links_in(lines) abort
  let l:ids = []
  " リンクのある行だけ見る（長い日記で速く）
  for l:line in match(a:lines, '](') < 0 ? [] : filter(copy(a:lines), 'stridx(v:val, "](") >= 0')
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
let s:meta_pat = '^\(context\|from\|up\|parent\|refparent\|refgroup\|group\|down\|backlinks\):\s*$'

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
  " 印の行だけ match() で拾い、その間はまとめて写す（長い日記で速く）
  let l:out = []
  let l:i = 0
  for l:k in s:match_all(a:lines, '^###\s\+\S', 0)
    if l:k < l:i | continue | endif
    call extend(l:out, a:lines[l:i : l:k])
    let l:i = s:meta_end(a:lines, l:k) + 1
  endfor
  call extend(l:out, a:lines[l:i :])
  return l:out
endfunction

" ファイルの最後の、プログラムが書く所: down:（子）と backlinks:（バックリンク。一番うしろ）
function! s:back_start(lines) abort
  " 長いノートでも速いように、行ごとの比較ではなく match() で候補だけを拾う
  let l:r = s:up_range(a:lines)
  let l:lo = empty(l:r) ? 0 : l:r[1] + 1
  for l:i in reverse(s:match_all(a:lines, '^backlinks:\s*$', l:lo))
    if !s:in_meta(a:lines, l:i) | return l:i | endif
  endfor
  return -1
endfunction

" pat に合う行の番号（from から）。match() は Vim の中で速く回る
function! s:match_all(lines, pat, from, ...) abort
  let l:out = []
  let l:end = a:0 ? a:1 : len(a:lines)
  let l:i = match(a:lines, a:pat, a:from)
  while l:i >= 0 && l:i < l:end
    call add(l:out, l:i)
    let l:i = match(a:lines, a:pat, l:i + 1)
  endwhile
  return l:out
endfunction

" down: の行（backlinks: より前）。無ければ -1
function! s:down_at(lines) abort
  let l:b = s:back_start(a:lines)
  let l:end = (l:b < 0 ? len(a:lines) : l:b)
  let l:r = s:up_range(a:lines)
  let l:i = empty(l:r) ? s:yaml_len(a:lines) : l:r[1] + 1
  for l:j in s:match_all(a:lines, '^\(down\|group\|note\):\s*$', l:i, l:end)
    if !s:in_meta(a:lines, l:j) | return l:j | endif
  endfor
  return -1
endfunction

" タイトルの YAML に type: group があるか（index も）
" 保存中のノートは YAML を画面に出していないので、グループかどうかを保存の側から教える（-1 は行から判断）
let s:ctx_group = -1

function! s:lines_group(lines, ...) abort
  if !a:0 && s:ctx_group >= 0 | return s:ctx_group | endif
  let l:n = s:yaml_len(a:lines)
  if l:n > 0 && index(map(copy(a:lines[1 : l:n - 2]), 'trim(v:val)'), 'type: group') >= 0 | return 1 | endif
  let l:title = match(a:lines, '^# ', l:n)
  if l:title < 0 | return 0 | endif
  let l:next = match(a:lines, '\S', l:title + 1)
  return a:lines[l:title] ==# '# index' || (l:next >= 0 && a:lines[l:next] =~# '^parent:\s*$')
endfunction

" 子の一覧（グループの group: と note:）にする。グループは group:、それ以外（ノート・印）は note:
let s:task_box = '^\s*[-*+]\s\+\[[ xX]\]\s\+'

function! s:markdown_tasks(lines) abort
  let l:y = s:yaml_len(a:lines)
  return l:y > 0 && match(a:lines[: l:y - 1], '^check:\s*markdown\s*$') >= 0
endfunction

function! s:down_out(tidy, tasks) abort
  let l:g = []
  let l:n = []
  let l:cur = l:n
  for l:l in a:tidy
    let l:ids = s:links_in([l:l])
    if !empty(l:ids) && !s:is_mark_link(l:l) && s:is_group(l:ids[0])
      let l:cur = l:g
    elseif l:l =~# '\S'
      let l:cur = l:n
    endif
    " 空行は直前の行と同じ側に（かたまりの区切りを残す）
    if a:tasks && l:cur is l:n && !empty(l:ids) && l:l !~# s:task_box
          \ && l:l =~# '^\s*\%([-*+]\s\+\)\=' . s:link_pat . '\s*$'
      let l:l = substitute(l:l, '^\(\s*\)\%([-*+]\s\+\)\=', '\1- [ ] ', '')
    endif
    if l:l =~# '\S' || !empty(l:cur) | call add(l:cur, l:l) | endif
  endfor
  for l:x in [l:g, l:n]
    while !empty(l:x) && l:x[-1] =~# '^\s*$' | call remove(l:x, -1) | endwhile
  endfor
  let l:g = s:sort_chunks(l:g)
  let l:n = s:sort_chunks(l:n)
  return (empty(l:g) ? [] : ['group:'] + l:g) + (empty(l:g) || empty(l:n) ? [] : ['']) + (empty(l:n) ? [] : ['note:'] + l:n)
endfunction

" 子の一覧の並び（2026-12-13）: 空行で区切ったかたまりごとに、古いものが上。
"   グループ・ノートは作られた時刻（YAML の created:、無ければファイル名の時刻）。
"   日記（diary:）とその中の印は、日記の日付。同じ日・同じノートの中は、本文の位置の順。
"   分類した時刻・足した順は使わない。リンクでない行があるかたまりは並べ替えない
function! s:sort_chunks(list) abort
  let l:out = []
  let l:i = 0
  while l:i < len(a:list)
    if a:list[l:i] =~# '^\s*$'
      call add(l:out, a:list[l:i])
      let l:i += 1
      continue
    endif
    let l:j = l:i
    while l:j + 1 < len(a:list) && a:list[l:j + 1] !~# '^\s*$' | let l:j += 1 | endwhile
    let l:chunk = map(a:list[l:i : l:j], 's:fresh_label(v:val)')
    if empty(filter(copy(l:chunk), 'v:val !~# s:link_pat'))
      let l:keyed = map(copy(l:chunk), '[s:order_key(v:val), printf("%06d", v:key), v:val]')
      let l:chunk = map(sort(l:keyed), 'v:val[2]')
    endif
    call extend(l:out, l:chunk)
    let l:i = l:j + 1
  endwhile
  return l:out
endfunction

" 一覧の中の、新しい形の印へのリンク（#m-…）の表示名を、印の今の名前に合わせる
function! s:fresh_label(line) abort
  let l:m = matchlist(a:line, s:link_pat)
  if empty(l:m) || l:m[3] !~# '^m-[0-9a-z]\+$' | return a:line | endif
  for l:l in s:read(l:m[2])
    let l:n = matchlist(l:l, '^###\s\+\(m-[0-9a-z]\+\)\*\=\%(\s\+\(.\{-}\)\)\=\s*$')
    if !empty(l:n) && l:n[1] ==# l:m[3]
      let l:name = substitute(l:n[2] !=# '' ? l:n[2] : l:n[1], '[][]', '', 'g')
      return l:name ==# l:m[1] ? a:line : substitute(a:line, '\V[' . escape(l:m[1], '\') . '](', '[' . escape(l:name, '\&') . '](', '')
    endif
  endfor
  return a:line
endfunction

" 作られた時刻（14桁）。YAML の created: か、ファイル名の時刻。分からなければ ''
function! s:created_of(id, lines) abort
  let l:y = s:yaml_len(a:lines)
  let l:k = l:y > 0 ? match(a:lines[: l:y - 1], '^created:') : -1
  if l:k >= 0
    let l:v = matchstr(a:lines[l:k], '\d\{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d')
    if l:v !=# '' | return substitute(l:v, '\D', '', 'g') | endif
  endif
  return a:id =~# '^\d\{14}$' ? a:id : ''
endfunction

" 新しいノートの YAML の created: の行（ID はその時刻）
function! s:created_line(id) abort
  let l:z = strftime('%z')
  let l:i = a:id
  return printf('created: "%s-%s-%sT%s:%s:%s%s:%s"', l:i[0:3], l:i[4:5], l:i[6:7],
        \ l:i[8:9], l:i[10:11], l:i[12:13], l:z[0:2], l:z[3:4])
endfunction

function! s:order_key(line) abort
  let l:m = matchlist(a:line, s:link_pat)
  if empty(l:m) | return '' | endif
  let l:id = l:m[2]
  let l:lines = s:read(l:id)
  let l:y = s:yaml_len(l:lines)
  let l:day = l:y > 0 ? matchstr(join(l:lines[: l:y - 1], "\n"), '\%(^\|\n\)diary:\s*\zs\d\{4}-\d\d-\d\d') : ''
  let l:t = l:day !=# '' ? substitute(l:day, '-', '', 'g') . '000000' : s:created_of(l:id, l:lines)
  if l:t ==# '' | let l:t = repeat('0', 14) | endif
  let l:pos = 0
  if l:m[3] !=# ''
    let l:key = s:anchor_key(l:m[3])
    for l:k in s:match_all(l:lines, '^###\s\+\S', 0)
      if s:anchor(s:mark_text(l:lines[l:k])) ==# l:key | let l:pos = l:k + 1 | break | endif
    endfor
  endif
  return l:t . printf('%08d', l:pos) . l:id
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
  let l:tail = l:b < 0 ? a:lines[l:d :] : a:lines[l:d : l:b - 1]
  " 見出し（down: / group: / note:）は外す。グループ → ノートの順の2つのかたまりになる
  return filter(l:tail, 'v:val !~# "^\\(down\\|group\\|note\\):\\s*$"')
endfunction

" ノートの見出しの中の backlinks: の行（無ければ -1）
function! s:head_back(lines) abort
  let l:r = s:up_range(a:lines)
  if empty(l:r) | return -1 | endif
  for l:i in range(l:r[0], l:r[1])
    if a:lines[l:i] =~# '^backlinks:\s*$' | return l:i | endif
  endfor
  return -1
endfunction

function! s:backs_in(lines) abort
  let l:h = s:head_back(a:lines)
  if l:h >= 0 | return s:back_entries(a:lines[l:h + 1 : s:up_range(a:lines)[1]]) | endif
  let l:b = s:back_start(a:lines)
  return l:b < 0 ? [] : s:back_entries(a:lines[l:b + 1 :])
endfunction

" バックリンクの項目は「ID」か「ID#印のkey」（リンクのある場所の上の印に遡る）
function! s:back_entries(lines) abort
  let l:out = []
  for l:line in a:lines
    let l:start = 0
    while 1
      let l:m = matchlist(l:line, s:link_pat, l:start)
      if empty(l:m) | break | endif
      " 表示名が題と違う（印の名前・ブロックの代表の文）なら、その表示名を残す
      call add(l:out, l:m[2] . (l:m[3] !=# '' ? '#' . s:anchor_key(l:m[3])
            \ : l:m[1] !=# s:title(l:m[2]) && l:m[1] !=# '' ? '#@' . l:m[1] : ''))
      let l:start = matchend(l:line, s:link_pat, l:start)
    endwhile
  endfor
  return l:out
endfunction

function! s:bid(e) abort
  return matchstr(a:e, '^[^#]*')
endfunction

" バックリンクの1行: [印](ID.md)（印が見つからなければ [題](ID.md)）。
" 行き先に #印 を書かないのは、隠した文字も Vim の折り返しでは幅を取り、何もない段ができるから。
" Enter で開くと、表示の印の所へ飛ぶ（the_note#follow）
function! s:blink(e, ...) abort
  let l:id = s:bid(a:e)
  let l:key = strpart(a:e, len(l:id) + 1)
  if l:key ==# '' | return s:link(l:id) | endif
  " 名前の無いブロックからのリンク: そのブロックの代表の文を表示に
  if l:key[0] ==# '@' | return '[' . l:key[1:] . '](' . l:id . '.md)' | endif
  let l:lines = s:read(l:id)
  for l:i in s:match_all(l:lines, '^###\s\+\S', 0)
    let l:t = s:mark_text(l:lines[l:i])
    if l:t !=# '' && s:anchor_key(l:t) ==# l:key
      let l:name = s:mark_disp(l:t)
      return '[' . l:name . '](' . l:id . '.md)'
    endif
  endfor
  return s:link(l:id)
endfunction

" 本文のリンク [[行き先ID, 印のkey（無ければ ''）, リンクがある場所の上の印のkey（無ければ '']]
function! s:sec_links(lines, ...) abort
  if s:fmt3()
    return the_note#py('_tn.sec_links(_A(1), _A(2) or None)', a:lines, a:0 ? a:1 : '')
  endif
  let l:out = []
  let l:sec = ''
  " リンクも印も無い行は先に外す（長い日記で速く）。a:1 があれば、その文字を含むリンクの行だけ
  " ブロック（---）が変われば、上の名前は引き継がない。名前の無いブロックは「@代表の文」（リンクだけの行を飛ばした最初の文）
  let l:pat = a:0 ? '^###\|^---$\|' . escape(a:1, '\.*$^~[]') : '](\|^###\|^---$'
  let l:body = s:body_in(a:lines)
  " 先頭のブロックは、題（# …）と空行の次から
  let l:bstart = 0
  while l:bstart < len(l:body) && l:body[l:bstart] =~# '^\(#\s.*\)\=$'
    let l:bstart += 1
  endwhile
  let l:named = 0
  let l:first_block = 1
  " 日記（隠れた YAML に diary:）だけ、先頭のブロックも代表の文に（題が日付で区別にならないため）。ほかのノートの先頭は題のまま
  let l:journal = !empty(a:lines) && a:lines[0] ==# '---' && match(a:lines[1 : 20], '^diary:') >= 0
  for l:i in s:match_all(l:body, l:pat, 0)
    let l:line = l:body[l:i]
    if l:line ==# '---'
      let [l:sec, l:named, l:bstart, l:first_block] = ['', 0, l:i + 1, 0]
      continue
    endif
    let l:t = s:mark_text(l:line)
    if l:t !=# ''
      let l:sec = s:anchor_key(l:t)
      let l:named = 1
      continue
    endif
    if !l:named && l:sec ==# ''
      " 先頭のブロックで文が無い（リンクだけ）なら、ノートの題のまま（リンク先の名前を自分の名前にしない）
      if !l:first_block || (l:journal && index(l:body, s:rep_line(l:body, l:bstart)) >= 0)
        let l:sec = '@' . s:rep_label(l:body, l:bstart)
      endif
    endif
    let l:start = 0
    while 1
      let l:m = matchlist(l:line, s:link_pat, l:start)
      if empty(l:m) | break | endif
      call add(l:out, [l:m[2], l:m[3] ==# '' ? '' : s:anchor_key(l:m[3]), l:sec])
      let l:start = matchend(l:line, s:link_pat, l:start)
    endwhile
  endfor
  return l:out
endfunction

" 本文（見出し・down・バックリンクを除く）にあるリンク先
function! s:body_links(lines) abort
  return uniq(sort(s:links_in(s:body_in(a:lines))))
endfunction

" id へのバックリンク（ほかのノートの本文から id か id の印へのリンク）。新しい順
function! s:backlinks_of(id) abort
  let l:out = []
  for l:c in s:grep('(' . a:id . '.md', 0)
    if l:c ==# a:id | continue | endif
    for [l:t, l:k, l:sec] in s:sec_links(s:read(l:c), '(' . a:id . '.md)')
      if l:t ==# a:id && l:k ==# ''
        call add(l:out, l:c . (l:sec !=# '' ? '#' . l:sec : ''))
      endif
    endfor
  endfor
  return reverse(sort(uniq(sort(l:out))))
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
  return s:lines_group(s:read_head(a:id), 1)
endfunction

function! s:read_head(id) abort
  let l:p = s:path(a:id)
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b)
    return s:full_lines(l:b)[: 29]
  endif
  return filereadable(l:p) ? s:readnote(l:p, 30) : []
endfunction

let s:head_pat = '^\(context\|from\|group\|up\|parent\|refparent\|refgroup\|backlinks\):\s*$'

" 親の見出しの範囲 [最初の見出しの行, 最後の行]（context: / group: / 旧 up: が続くかたまり）。
" 題（と YAML・空行）の後にだけ置ける。無ければ []
function! s:up_range(lines) abort
  let l:i = s:yaml_len(a:lines)
  " グループの group: は子の一覧（親の見出しではない）
  let l:group = s:lines_group(a:lines)
  let l:pat = l:group ? '^\(context\|from\|up\|parent\|refparent\|refgroup\|backlinks\):\s*$' : s:head_pat
  while l:i < len(a:lines)
    let l:line = a:lines[l:i]
    if l:line =~# l:pat
      let l:j = l:i
      while l:j + 1 < len(a:lines) && a:lines[l:j + 1] !~# '^\s*$'
            \ && a:lines[l:j + 1] !~# '^\(down\|note\):\s*$'
            \ && (!l:group || a:lines[l:j + 1] !~# '^group:\s*$')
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
  if !empty(l:ctx) | let l:out += ['from:'] + map(l:ctx, 's:head_link(v:val)') | endif
  if !empty(l:grp) | let l:out += ['up:'] + map(l:grp, 's:head_link(v:val, 1)') | endif
  return l:out
endfunction

function! s:head_link(id, ...) abort
  if has_key(s:ha, a:id)
    return '[' . s:ha[a:id][0] . '](' . a:id . '.md#' . s:ha[a:id][1] . ')'
  endif
  return a:0 && a:1 ? s:up_link(a:id) : s:link(a:id)
endfunction

function! s:head_sections(lines) abort
  let l:r = s:up_range(a:lines)
  let l:out = {}
  if empty(l:r) | return l:out | endif
  let l:name = ''
  for l:line in a:lines[l:r[0] : l:r[1]]
    if l:line =~# s:head_pat
      let l:name = trim(l:line)[:-2]
      let l:out[l:name] = []
    elseif l:name !=# ''
      call add(l:out[l:name], l:line)
    endif
  endfor
  return l:out
endfunction

function! s:up_link(id) abort
  let l:parts = []
  let l:seen = {}
  let l:id = a:id
  while l:id !=# '' && l:id !=# 'index' && s:is_group(l:id)
    if has_key(l:seen, l:id) | return s:link(a:id) | endif
    let l:seen[l:id] = 1
    call insert(l:parts, s:title(l:id))
    let l:head = s:head_sections(s:read_head(l:id))
    let l:links = has_key(l:head, 'parent') ? l:head.parent : get(l:head, 'up', [])
    let l:id = get(filter(s:plain_links(l:links), 's:is_group(v:val)'), 0, '')
  endwhile
  return empty(l:parts) ? s:link(a:id) : '[' . join(l:parts, '/') . '](' . a:id . '.md)'
endfunction

function! s:with_up_labels(raw) abort
  let l:raw = a:raw
  if match(l:raw, '^up:\s*$') < 0 | return l:raw | endif
  let l:head = s:up_range(l:raw)
  let l:labels = {}
  let l:new = copy(l:raw)
  for l:i in s:match_all(l:raw, '^up:\s*$', 0)
    if (empty(l:head) || l:i < l:head[0] || l:i > l:head[1]) && !s:in_meta(l:raw, l:i) | continue | endif
    let l:j = l:i + 1
    while l:j < len(l:raw) && l:raw[l:j] =~# '^\s*\['
      let l:link = matchlist(l:raw[l:j], '^\s*' . s:link_pat . '\s*$')
      if !empty(l:link) && l:link[3] ==# '' && s:is_group(l:link[2])
        let l:id = l:link[2]
        if !has_key(l:labels, l:id) | let l:labels[l:id] = s:up_link(l:id) | endif
        let l:new[l:j] = substitute(l:raw[l:j], s:link_pat, '\=l:labels[l:id]', '')
      endif
      let l:j += 1
    endwhile
  endfor
  return l:new
endfunction

function! s:up_labels() abort
  if !empty(get(b:, 'the_note_go_view', {})) | return | endif
  let l:raw = s:buf_lines_raw(bufnr('%'))
  let l:new = s:with_up_labels(l:raw)
  if l:new !=# l:raw | call s:go_put(bufnr('%'), l:new) | endif
endfunction

function! s:parent_lines(lines) abort
  let l:s = s:head_sections(a:lines)
  if has_key(l:s, 'parent') && s:lines_group(a:lines)
    return get(l:s, 'parent', [])[:0]
  endif
  let l:out = []
  for l:name in ['context', 'from', 'group', 'up', 'parent']
    call extend(l:out, get(l:s, l:name, []))
  endfor
  return l:out
endfunction

function! s:refparents(lines) abort
  return s:plain_links(get(s:head_sections(a:lines), 'refparent', []))
endfunction

function! s:refchildren(id) abort
  return filter(s:grep('(' . a:id . '.md)', 0),
        \ 'v:val !=# a:id && s:is_group(v:val) && index(s:refparents(s:read(v:val)), a:id) >= 0')
endfunction

function! s:with_refs(lines, name, ids) abort
  let l:out = copy(a:lines)
  let l:r = s:up_range(l:out)
  let l:rows = empty(a:ids) ? [] : [a:name . ':'] + map(copy(a:ids), 's:link(v:val)')
  if !empty(l:r)
    let l:i = match(l:out, '^' . a:name . ':\s*$', l:r[0])
    if l:i >= l:r[0] && l:i <= l:r[1]
      let l:end = l:i
      while l:end < l:r[1] && l:out[l:end + 1] !~# s:head_pat | let l:end += 1 | endwhile
      call remove(l:out, l:i, l:end)
      return extend(l:out, l:rows, l:i)
    endif
    let l:back = s:head_back(l:out)
    return extend(l:out, l:rows, l:back >= 0 ? l:back : l:r[1] + 1)
  endif
  if empty(l:rows) | return l:out | endif
  let l:i = match(l:out, '^# ') + 1
  return extend(l:out, l:rows + [''], l:i)
endfunction

function! s:add_refparent(id, parent) abort
  if a:id ==# a:parent || !s:is_group(a:id) || !s:is_group(a:parent) | return 0 | endif
  let l:lines = s:read(a:id)
  let l:refs = s:refparents(l:lines)
  if index(l:refs, a:parent) >= 0 | return 0 | endif
  call s:store(a:id, s:with_refs(l:lines, 'refparent', l:refs + [a:parent]))
  call s:update(a:parent)
  return 1
endfunction

" 親の見出しの中の、印を指すリンク
function! s:head_anchors(lines) abort
  let l:d = {}
  let l:r = s:up_range(a:lines)
  if empty(l:r) | return l:d | endif
  let l:h = s:head_back(a:lines)
  for l:line in s:parent_lines(a:lines)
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
  let l:sections = s:head_sections(l:lines)
  if has_key(l:sections, 'parent') && s:lines_group(l:lines)
    let l:official = get(filter(copy(a:ups), 's:is_group(v:val)'), 0, '')
    let l:head = ['parent:'] + (l:official ==# '' ? [] : [s:link(l:official)])
  endif
  for l:name in ['refparent', 'refgroup']
    if has_key(l:sections, l:name) | let l:head += [l:name . ':'] + l:sections[l:name] | endif
  endfor
  let l:r = s:up_range(l:lines)
  let l:hb = s:head_back(l:lines)
  if l:hb >= 0 | let l:head += l:lines[l:hb : l:r[1]] | endif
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
  return s:links_in(s:parent_lines(a:lines))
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

" id の印ごとの関係 {印の key: {'from': [], 'group': [], 'down': [], 'backlinks': []}}
"   context/group … その印を down に載せているノート/グループ
"   down          … 親の見出しでその印を指す子
"   backlinks     … 本文でその印へリンクしているノート
function! s:mark_rel(id) abort
  let l:rel = {}
  for l:c in s:grep('(' . a:id . '.md#', 0)
    let l:cl = s:read(l:c)
    let l:parts = []
    if l:c !=# a:id
      let l:r = s:up_range(l:cl)
      let l:h = s:head_back(l:cl)
      let l:parts = [['down', empty(l:r) ? [] : l:cl[l:r[0] : (l:h >= 0 ? l:h : l:r[1] + 1) - 1]],
            \ [s:is_group(l:c) ? 'up' : 'from', s:down_list(l:cl)]]
    endif
    for [l:kind, l:lines] in l:parts
      for [l:t, l:k] in s:anchored(l:lines)
        if l:t !=# a:id | continue | endif
        let l:e = get(l:rel, l:k, {'from': [], 'up': [], 'down': [], 'backlinks': []})
        if index(l:e[l:kind], l:c) < 0 | call add(l:e[l:kind], l:c) | endif
        let l:rel[l:k] = l:e
      endfor
    endfor
    " バックリンク: 本文のリンクがある場所の上の印に遡る（同じノートの中も）
    for [l:t, l:k, l:sec] in s:sec_links(l:cl, '(' . a:id . '.md#')
      if l:t !=# a:id || l:k ==# '' | continue | endif
      let l:e = get(l:rel, l:k, {'from': [], 'up': [], 'down': [], 'backlinks': []})
      let l:ent = l:c . (l:sec !=# '' ? '#' . l:sec : '')
      if index(l:e.backlinks, l:ent) < 0 | call add(l:e.backlinks, l:ent) | endif
      let l:rel[l:k] = l:e
    endfor
  endfor
  let l:rel['__self'] = a:id
  return l:rel
endfunction

" 印の下のかたまりで、手で書いた context/group {印の key: [ID, ...]}
function! s:mark_heads(lines) abort
  let l:d = {}
  let l:end = s:down_start(a:lines)
  let l:last = -1
  for l:i in s:match_all(a:lines, '^###\s\+\S', 0, l:end < 0 ? len(a:lines) : l:end)
    if l:i <= l:last | continue | endif
    let l:t = s:mark_text(a:lines[l:i])
    if l:t !=# '' && !s:in_meta(a:lines, l:i)
      let l:e = s:meta_end(a:lines, l:i)
      let l:ids = []
      let l:on = 0
      for l:line in a:lines[l:i + 1 : l:e]
        if l:line =~# s:meta_pat
          let l:on = l:line =~# '^\(context\|from\|up\|group\):'
        elseif l:on
          let l:ids += s:links_in([l:line])
        endif
      endfor
      let l:d[s:anchor_key(l:t)] = [l:t, uniq(sort(l:ids))]
      let l:last = l:e
    endif
  endfor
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
    " 見出しと関係の間に空行があるもの（古い形）は、空行を詰めて関係を作り直す
    if l:e == l:i
      let l:j = l:i + 1
      while l:j < len(a:lines) && a:lines[l:j] =~# '^\s*$' | let l:j += 1 | endwhile
      if l:j > l:i + 1 && l:j < l:end && a:lines[l:j] =~# s:meta_pat
        let l:e = s:meta_end(a:lines, l:j - 1)
      endif
    endif
    let l:r = get(a:rel, s:anchor_key(l:t), {})
    let l:block = []
    " 印そのものがリンク（### [題](ID.md)）なら、そのノートを下の関係にも重ねて出さない
    let l:own = s:links_in([trim(l:line[3:])])
    for l:kind in ['from', 'up', 'backlinks']
      let l:src = get(l:r, l:kind, [])
      if l:kind ==# 'backlinks'
        " 印を親の見出しで指す子も、バックリンクに出す（down は無くなった）
        let l:have = map(copy(l:src), 's:bid(v:val)')
        let l:src = filter(copy(get(l:r, 'down', [])), 'index(l:have, v:val) < 0') + l:src
      endif
      let l:ids = filter(copy(l:src), 's:exists(s:bid(v:val)) && index(l:own, s:bid(v:val)) < 0')
      if !empty(l:ids)
        let l:format = l:kind ==# 'backlinks' ? 's:blink(v:val, "' . get(a:rel, '__self', '') . '")' :
              \ l:kind ==# 'up' ? 's:up_link(v:val)' : 's:link(v:val)'
        let l:block += [l:kind . ':'] + map(reverse(sort(l:ids)), l:format)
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
  let l:new = filter(copy(l:lines), {i, l -> !(index(s:anchored([l]), [a:id, a:key]) >= 0 && substitute(l, s:task_box, '', '') =~# '^\s*\[' && s:links_in([l]) ==# [a:id] && !s:in_meta(l:lines, i))})
  if l:new !=# l:lines | call s:store(a:target, l:new) | endif
endfunction

" ---------------------------------------------------------------- 探す

" 文字列を含むノートの id（rg が無ければ全部読む）
let s:grep_memo = v:null
function! s:grep(text, whole_line) abort
  " 1つのノートの関係を集める間は、同じ検索を1回で済ませる（s:rel_args）
  if type(s:grep_memo) == v:t_dict
    let l:key = a:whole_line . a:text
    if !has_key(s:grep_memo, l:key)
      let s:grep_memo[l:key] = s:grep_now(a:text, a:whole_line)
    endif
    return copy(s:grep_memo[l:key])
  endif
  return s:grep_now(a:text, a:whole_line)
endfunction

function! s:grep_now(text, whole_line) abort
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
" 整え直しに要る関係 [子, バックリンク, 印の関係]。この間はファイルを書かないので、検索を使い回す
function! s:rel_args(id) abort
  let s:grep_memo = {}
  try
    " 日記はノートそのものを引くことは無いので、題の下の backlinks: は付けない（印の下の分は付ける）
    let l:diary = match(s:read(a:id)[: 20], '^diary:') >= 0
    return [s:children(a:id), l:diary ? [] : s:backlinks_of(a:id), s:mark_rel(a:id), s:is_group(a:id) ? s:refchildren(a:id) : []]
  finally
    let s:grep_memo = v:null
  endtry
endfunction

function! s:children(id) abort
  let l:cand = s:grep('(' . a:id . '.md', 0)
  if s:fmt3()
    " 題の下の tag: パス（ノート全体の所属）はリンクの形でないので、パスでも探す
    let l:v = s:dir()
    let l:path = the_note#py('_tn.file_paths(_A(1))["fwd"].get(_A(2), "")', l:v, a:id)
    if l:path !=# ''
      let l:cand = uniq(sort(l:cand + s:grep('tag: ' . l:path, 1)))
    endif
  endif
  return reverse(filter(l:cand,
        \ {_, c -> c !=# a:id && s:plain_child(s:read(c), a:id)}))
endfunction

" 親の見出しで id そのもの（印でなく）を指しているか
function! s:plain_child(lines, id) abort
  return index(s:plain_links(s:parent_lines(a:lines)), a:id) >= 0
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
  " 形式 3 では印（### m-）は無い。区切りのまわりの空行も変えない（区切りのすぐ下は ID・tag・from）
  if !s:fmt3()
    let l:lines = s:convert_marks(l:lines)
    if s:fmt2() | let l:lines = the_note#fmt#RefreshNames(l:lines) | endif
    if a:0 > 1 | let l:lines = s:put_mark_meta(l:lines, a:2) | endif
  endif
  let l:backs = a:0 && type(a:1) == v:t_list ? a:1 : s:backs_in(l:lines)
  " 親や子として出ているノートは、バックリンクに重ねて出さない
  let l:grp = s:lines_group(l:lines)
  " グループの子は group:/note: に出るのでバックリンクに重ねない
  let l:rel = (l:grp ? a:children : []) + s:ups_in(l:lines)
  let l:backs = filter(copy(l:backs), 'index(l:rel, s:bid(v:val)) < 0')
  " ふつうのノートの子（from: で元を指すノート）はバックリンクに出さない（from: は子の側の見出し。2026-12-11）
  if !empty(s:up_range(l:lines))
    let l:ups = []
    for l:u in s:ups_in(l:lines)
      if index(l:ups, l:u) < 0 | call add(l:ups, l:u) | endif
    endfor
    let l:lines = s:with_ups(l:lines, l:ups)
  endif
  let l:lines = s:put_backs(l:lines, map(copy(l:backs), 's:blink(v:val)'))
  if a:0 > 2 && l:grp | let l:lines = s:with_refs(l:lines, 'refgroup', a:3) | endif
  let l:d = s:down_start(l:lines)
  if l:d < 0 && (!l:grp || empty(a:children))
    return l:lines
  endif
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$'
    call remove(l:base, -1)
  endwhile
  " ふつうのノートに子の一覧は無い（子はバックリンク）。グループだけが group: / note: を持つ
  let l:down = l:grp ? s:arrange_down(s:down_list(l:lines), a:children) : []
  let l:tasks = s:markdown_tasks(l:lines) || (s:ctx_group == 1 && s:markdown_tasks(get(b:, 'the_note_yaml', [])))
  let l:out = empty(l:down) ? l:base : l:base + [''] + s:down_out(l:down, l:tasks)
  return l:out
endfunction

" backlinks: の下に書いた文字（リンクでない行）は消さず、本文の最後（down: の前）へ移す
function! s:rescue_tail(lines) abort
  let l:b = s:back_start(a:lines)
  if l:b < 0 | let l:b = s:down_start(a:lines) | endif
  if l:b < 0 | return a:lines | endif
  let l:text = filter(a:lines[l:b + 1 :], 'v:val !~# "^\\s*$" && empty(s:links_in([v:val]))')
  if empty(l:text) | return a:lines | endif
  let l:rest = a:lines[: l:b] + filter(a:lines[l:b + 1 :], 'index(l:text, v:val) < 0')
  let l:d = s:down_start(l:rest)
  let l:base = l:rest[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  return l:base + [''] + l:text + [''] + l:rest[l:d :]
endfunction

" バックリンクを、題のすぐ下（from:/group: の下）のかたまりに入れる。旧形（ファイルの最後）のものは外す
function! s:put_backs(lines, entries) abort
  let l:lines = copy(a:lines)
  let l:t = s:back_start(l:lines)
  if l:t >= 0
    let l:lines = l:lines[: l:t - 1]
    while !empty(l:lines) && l:lines[-1] =~# '^\s*$' | call remove(l:lines, -1) | endwhile
  endif
  let l:r = s:up_range(l:lines)
  let l:hb = s:head_back(l:lines)
  let l:blk = empty(a:entries) ? [] : ['backlinks:'] + a:entries
  if l:hb >= 0
    let l:alone = l:hb == l:r[0]
    call remove(l:lines, l:hb, l:r[1])
    if empty(l:blk) && l:alone && l:hb < len(l:lines) && l:lines[l:hb] =~# '^\s*$' | call remove(l:lines, l:hb) | endif
    return extend(l:lines, l:blk, l:hb)
  endif
  if empty(l:blk) | return l:lines | endif
  if !empty(l:r) | return extend(l:lines, l:blk, l:r[1] + 1) | endif
  let l:ti = match(l:lines[: 40], '^#\( \|$\)')
  let l:at = l:ti < 0 ? s:yaml_len(l:lines) : l:ti + 1
  if l:at >= len(l:lines) || l:lines[l:at] !~# '^\s*$' | call add(l:blk, '') | endif
  return extend(l:lines, l:blk, l:at)
endfunction

" 印: ブロック（--- で区切った所）の先頭の「### 名前」はブロックの名前、途中の「### 名前」はブロックの中の印（分けない。2026-12-13）。
" 名前と --- の上と下は空行で区切る。印へのリンクの # は記号なし・小文字・空白 - の形に
function! s:convert_marks(lines) abort
  let l:d = s:down_start(a:lines)
  let l:r = s:up_range(a:lines)
  let l:lines = copy(a:lines)
  " リンクの #印 を今の形に（リンクのある行だけ）
  for l:i in s:match_all(l:lines, s:link_pat, 0)
    let l:lines[l:i] = substitute(l:lines[l:i], s:link_pat, '\=submatch(3) !=# "" && s:anchor(submatch(3)) !=# submatch(3) ? "[" . submatch(1) . "](" . submatch(2) . ".md#" . s:anchor(submatch(3)) . ")" : submatch(0)', 'g')
  endfor
  return the_note#fast#ConvertMarks(l:lines, l:d < 0 ? len(l:lines) : l:d,
        \ empty(l:r) ? -1 : l:r[0], empty(l:r) ? -1 : l:r[1], match(l:lines, '^# '), s:yaml_len(l:lines), s:meta_pat)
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
  " go で並べ替えて見せていたら、元の順に戻してから直す（go がそのあとで並べ直す）
  if !empty(getbufvar(a:buf, 'the_note_go_view', {})) | call the_note#go#flatten(a:buf) | endif
  " 右の窓（gt）などの modifiable がオフのバッファでも、一時的にオンにして直す
  let l:mod = getbufvar(a:buf, '&modifiable')
  if !l:mod | call setbufvar(a:buf, '&modifiable', 1) | endif
  try
    call s:set_buffer_lines_(a:buf, a:new)
  finally
    if !l:mod | call setbufvar(a:buf, '&modifiable', 0) | endif
  endtry
endfunction

function! s:set_buffer_lines_(buf, new) abort
  " 前と後ろで同じ行は触らず、違う真ん中だけを置き換える。
  " （後ろの行を消して入れ直すと、カーソルや表示位置が飛ぶ。触らなければ Vim が行の増減に合わせて追従する）
  let l:old = s:buf_lines(a:buf)
  let l:n = len(a:new)
  let l:i = 0
  while l:i < len(l:old) && l:i < l:n && l:old[l:i] ==# a:new[l:i]
    let l:i += 1
  endwhile
  let l:j = 0
  while l:j < len(l:old) - l:i && l:j < l:n - l:i && l:old[-1 - l:j] ==# a:new[-1 - l:j]
    let l:j += 1
  endwhile
  let l:old_end = len(l:old) - l:j      " 置き換える古い範囲は l:i+1 .. l:old_end
  let l:new_mid = a:new[l:i : l:n - l:j - 1]
  " 今の窓のカーソルは、前の部分ならそのまま、後ろの部分なら行の増減ぶんずらして戻す
  " （最後の行にカーソルがあって下に行を足すと、Vim がカーソルを動かしてしまう）
  let l:cur = a:buf == bufnr('%') ? getcurpos() : []
  let l:curtext = empty(l:cur) ? '' : s:gl('.')
  " 書き換える行の中のカーソルは、元の形の位置で覚える（あとで畳むときに直る）
  if !empty(l:cur) && l:cur[1] > l:i && l:cur[1] <= l:old_end
    let l:cur[2] = s:to_full(get(s:props_by_line(a:buf, l:cur[1]), l:cur[1], []), s:lt(a:buf), l:cur[2] - 1) + 1
  endif
  let l:follow = 0
  call s:set_buffer_mid(a:buf, l:old, l:i, l:old_end, l:new_mid)
  if !empty(l:cur)
    let l:ln = l:cur[1]
    if l:ln > l:old_end
      let l:ln += len(l:new_mid) - (l:old_end - l:i)
    elseif l:ln > l:i
      let l:ln = min([l:ln, l:i + len(l:new_mid)])
    endif
    " 書きかけの行が置き換えられて別の場所へ移った（backlinks: の下に書いた文字を本文へ戻した等）なら、その行を追う
    if l:cur[1] > l:i && l:cur[1] <= l:old_end && l:curtext =~# '\S'
      let l:k = index(l:new_mid, l:curtext)
      if l:k >= 0 | let l:ln = l:i + l:k + 1 | let l:follow = 1 | endif
    endif
    let l:ln = min([max([l:ln, 1]), line('$')])
    if l:ln != line('.') || l:cur[2] != col('.')
      call cursor(l:ln, l:ln == l:cur[1] || l:follow ? l:cur[2] : 1)
    endif
  endif
  call s:fold_buf(a:buf)
endfunction

function! s:set_buffer_mid(buf, old, i, old_end, new_mid) abort
  let l:old = a:old | let l:i = a:i | let l:old_end = a:old_end | let l:new_mid = a:new_mid
  if l:old_end > l:i
    if l:old_end - l:i == len(l:new_mid) && l:old_end - l:i == 1
      call setbufline(a:buf, l:i + 1, l:new_mid[0])
      return
    endif
    if empty(l:new_mid) && l:old_end - l:i >= len(l:old)
      " 全部消えるときは空の1行が残る
      silent call deletebufline(a:buf, l:i + 1, l:old_end)
      return
    endif
    silent call deletebufline(a:buf, l:i + 1, l:old_end)
  endif
  if !empty(l:new_mid)
    if l:i == 0 && len(getbufline(a:buf, 1, '$')) == 1 && getbufline(a:buf, 1)[0] ==# ''
      call setbufline(a:buf, 1, l:new_mid)
    else
      call appendbufline(a:buf, l:i, l:new_mid)
    endif
  endif
endfunction

" 別のノートの down: を作り直す
function! s:update(id) abort
  let l:p = s:path(a:id)
  if !filereadable(l:p) | return | endif
  " 書いている最中のノートは、他のノートの保存からは触らない（改行や文字が動いてしまう）。
  " バックリンクや down: は、そのノート自身が保存されるときに作り直される
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b) && (getbufvar(l:b, '&modified') || (l:b == bufnr('%') && mode() =~# '^[iR]'))
    return
  endif
  let l:old = s:read(a:id)
  let l:new = call('s:render', [l:old] + s:rel_args(a:id))
  if l:new ==# l:old | return | endif
  call s:store(a:id, l:new)
endfunction

" 印をグループに入れた・抜いたとき: その印の下の関係（from:/up:/backlinks:）だけを書き直す。
" ノート全体を整え直す s:update より速い（長い日記で 0.6 秒 → 0.1 秒ほど）。ほかの所は次の保存で整う
function! s:update_marks(id, keys) abort
  let l:p = s:path(a:id)
  if !filereadable(l:p) | return | endif
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b) && (getbufvar(l:b, '&modified') || (l:b == bufnr('%') && mode() =~# '^[iR]'))
    return
  endif
  let l:old = s:read(a:id)
  let l:end = s:down_start(l:old)
  let l:at = filter(s:match_all(l:old, '^###\s\+\S', 0, l:end < 0 ? len(l:old) : l:end),
        \ 'index(a:keys, s:anchor_key(s:mark_text(l:old[v:val]))) >= 0 && !s:in_meta(l:old, v:val)')
  if empty(l:at) | return s:update(a:id) | endif
  let l:rel = s:mark_rel(a:id)
  let l:new = copy(l:old)
  for l:i in reverse(l:at)
    let l:e = s:meta_end(l:new, l:i)
    let l:out = s:put_mark_meta(l:new[l:i : l:e], l:rel)
    if len(l:out) > 1 && l:e + 1 < len(l:new) && l:new[l:e + 1] !~# '^\s*$'
      call add(l:out, '')
    endif
    let l:new = (l:i > 0 ? l:new[: l:i - 1] : []) + l:out + l:new[l:e + 1 :]
  endfor
  if l:new ==# l:old | return | endif
  call s:store(a:id, l:new)
endfunction

let s:own_write = {}
" ファイルが外で変わったとき。自分（s:store）が書いた分は読み直さない。
" それ以外はふだんの Vim と同じ（変えていなければ黙って読み直す・変えていれば聞く）
function! s:shell_changed(b) abort
  if has_key(s:own_write, a:b)
    let v:fcs_choice = ''
  elseif v:fcs_reason ==# 'changed' && !getbufvar(a:b, '&modified')
    let v:fcs_choice = 'reload'
    if !empty(getbufvar(a:b, 'the_note_go_view', {})) | call the_note#go#flatten(a:b) | endif
  else
    let v:fcs_choice = 'ask'
  endif
endfunction

function! s:store(id, new) abort
  let l:p = s:path(a:id)
  " 終わりの余分な空行は書かない（ファイルは最後の行と改行1つで終わる）
  let l:new = copy(a:new)
  while len(l:new) > 1 && l:new[-1] =~# '^\s*$' | call remove(l:new, -1) | endwhile
  let l:b = bufnr(l:p)
  if l:b > 0 && bufloaded(l:b) && getbufvar(l:b, '&modified')
    " 書きかけのバッファはバッファだけ直す（保存は利用者がする）
    call s:set_buffer(l:b, l:new)
  else
    call s:writenote(l:new, l:p)
    if l:b > 0 && bufloaded(l:b)
      call setbufvar(l:b, 'the_note_base', l:new)
      " Vim の中の中身もそろえる（隠れているノートは、すぐには読み直されないため）
      call s:set_buffer(l:b, l:new)
      call setbufvar(l:b, '&modified', 0)
      call setbufvar(l:b, 'the_note_ups', s:ups_in(l:new))
      call setbufvar(l:b, 'the_note_refparents', s:refparents(l:new))
      call setbufvar(l:b, 'the_note_downs', s:downs_in(l:new))
      " 書いたファイルを Vim に読み直させる。しないと次の保存で
      " 「読み込んだあとにファイルが変わりました。上書きしますか (y/n)?」と聞かれる
      call setbufvar(l:b, 'the_note_mark_heads', s:mark_heads(l:new))
      " 自分で書いたので読み直さない（中身はもう set_buffer で入れた。読み直すと長い日記で 0.3 秒ほど）。
      " checktime は「ファイルの時刻」を覚えさせるためだけ（s:shell_changed が読み直しを止める）。
      " autoread が入っていると、Vim は FileChangedShell を通らずに読み直すので、その間だけ切る
      call setbufvar(l:b, '&autoread', 0)
      let s:own_write[l:b] = 1
      try
        silent execute 'checktime' l:b
      finally
        silent! call remove(s:own_write, l:b)
        call setbufvar(l:b, '&autoread', 1)
      endtry
    endif
  endif
endfunction

" ---------------------------------------------------------------- 保存のとき

function! the_note#setup() abort
  let l:p = expand('<afile>:p')
  if !s:is_note(l:p) | return | endif
  call s:buf_internal(bufnr('%'))
  let b:the_note_yaml = []
  let b:the_note_ups = s:ups_in(s:lines())
  let b:the_note_refparents = s:refparents(s:lines())
  let b:the_note_downs = s:downs_in(s:lines())
  let b:the_note_links = s:body_links(s:lines())
  let b:the_note_mark_heads = s:mark_heads(s:lines())
  let b:the_note_marks = s:mark_texts(s:lines())
  let b:the_note_title = s:title_in(getline(1, 20), expand('<afile>:t:r'))
  let b:the_note_base = filereadable(l:p) ? s:readnote(l:p) : v:null
  let b:the_note_tidy = 0
  nnoremap <buffer><silent> gr        :call the_note#retitle(1)<CR>
  nnoremap <buffer><silent> <Tab>     :call the_note#jump_link(1)<CR>
  nnoremap <buffer><silent> <S-Tab>   :call the_note#jump_link(0)<CR>
  nnoremap <buffer><silent> <BS>      :call the_note#go_back()<CR>
  nnoremap <buffer><silent> _         :call the_note#go_previous()<CR>
  nnoremap <buffer><silent> <CR>      :call the_note#follow()<CR>
  nnoremap <buffer><silent> gs        :call the_note#browse_open()<CR>
  nnoremap <buffer><silent> <C-t>     a<C-r>=strftime('%H:%M ')<CR>
  inoremap <buffer>         <C-t>     <C-r>=strftime('%H:%M ')<CR>
  inoremap <buffer>         <C-d>     <C-r>=strftime('%Y-%m-%d')<CR>
  " ノート操作は g で統一（Leader キーは使わない）。
  nnoremap <buffer><silent> gn :call the_note#new_note()<CR>
  xnoremap <buffer><silent> gn :<C-u>call the_note#new_from_selection()<CR>
  nnoremap <buffer><silent> gl :call the_note#blocks('link')<CR>
  xnoremap <buffer><silent> gl :<C-u>call the_note#link_selection()<CR>
  xnoremap <buffer><silent> gp :<C-u>call the_note#link_from_register()<CR>
  if s:fmt3() && !s:is_group(expand('%:t:r'))
    " 形式 3: 区切り（--- / -）の直下の tag を足す・タイトルを変える
    nnoremap <buffer><silent> gt <Cmd>call the_note#blocks#tag()<CR>
    xnoremap <buffer><silent> gt <Cmd>call the_note#blocks#tag_visual()<CR>
    nnoremap <buffer><silent> ga <Cmd>call the_note#blocks#rename()<CR>
  else
    nnoremap <buffer><silent> gt <Cmd>call the_note#tag#open()<CR>
    xnoremap <buffer><silent> gt <Cmd>call the_note#tag#visual()<CR>
    nnoremap <buffer><silent> ga :call the_note#name_block()<CR>
  endif
  " gC: チェックボックスを付ける・外す（範囲選択なら、その行。グループのノートなら、チェック付きのグループ ⇔ 普通）
  nnoremap <buffer><silent> gC <Cmd>call the_note#check#normal()<CR>
  xnoremap <buffer><silent> gC <Cmd>call the_note#check#visual()<CR>
  " Ctrl+K: ブロックの中の区切り（「-」だけの行。緑の線で出る）を入れて、その下で書く
  nnoremap <buffer><silent> <C-k> :call the_note#subblock()<CR>
  inoremap <buffer><silent> <C-k> <Cmd>call the_note#subblock()<CR>
  " gw / Ctrl+J: ノートの最後に --- を入れて書き始める（g- は廃止。g- は文字を小さく）。入力中 Ctrl+L: 押した行の下で分ける
  nnoremap <buffer><silent> gw :call the_note#divider_end()<CR>
  nnoremap <buffer><silent> <C-j> :call the_note#divider_end()<CR>
  inoremap <buffer><silent> <C-j> <Cmd>call the_note#divider_end()<CR>
  inoremap <buffer><silent> <C-l> <Cmd>call the_note#divider()<CR>
  nnoremap <buffer><silent> <C-l> :call the_note#divider()<CR>
  nnoremap <buffer><silent> go :call the_note#go#open()<CR>
  nnoremap <buffer><silent> gu :call the_note#go_up()<CR>
  nnoremap <buffer><silent> gx :call the_note#squeeze_blanks()<CR>
  nnoremap <buffer><silent> gy :call the_note#toggle_yaml()<CR>
  nnoremap <buffer><silent> g. :call the_note#go_forward()<CR>
  nnoremap <buffer><silent> gp :call the_note#paste_clipboard('p')<CR>
  nnoremap <buffer><silent> gP :call the_note#paste_clipboard('P')<CR>
  " Ctrl+V: クリップボードを貼る（画像・ファイルも）。the-note の窓では Konsole が Ctrl+V を Vim に渡す
  nnoremap <buffer><silent> <C-v> :call the_note#paste_clipboard('p')<CR>
  inoremap <buffer><silent> <C-v> <Cmd>call the_note#paste_clipboard('i')<CR>
  nnoremap <buffer><silent> gm :call the_note#open#current()<CR>
  " スワップは作らず、こまめに自動で保存する。外（AI など）で書き換えられたら黙って読み直す
  let l:group = s:is_group(fnamemodify(l:p, ':t:r'))
  setlocal noswapfile autoread
  augroup the_note_buffer
    autocmd! * <buffer>
    " 保存はバッファを触らずに書く（隠した YAML と、畳んだリンク先を戻してファイルへ）
    autocmd BufWriteCmd <buffer> call s:write_cmd()
    autocmd TextChanged,InsertLeave <buffer> call s:fold_changed()
    autocmd TextYankPost <buffer> call s:on_yank()
    " nested: 自動保存でも BufWritePre/Post（YAML と関係の同期）を必ず通す
    autocmd TextChanged,TextChangedI,TextChangedP <buffer> call s:schedule_autosave()
    autocmd InsertLeave,BufLeave,WinLeave,FocusLost <buffer> nested call s:autosave()
    autocmd BufUnload <buffer> call s:cancel_autosave(str2nr(expand('<abuf>')))
    autocmd FocusGained,BufEnter,CursorHold <buffer> silent! checktime
    autocmd TextChanged,InsertLeave <buffer> silent! call the_note#sublines()
    autocmd FileChangedShell <buffer> call s:shell_changed(str2nr(expand('<abuf>')))
    autocmd FileChangedShellPost <buffer> call s:buf_internal(str2nr(expand('<abuf>')))
    autocmd FileChangedShellPost,BufEnter <buffer> if str2nr(expand('<abuf>')) == bufnr('%') | call s:hide_yaml() | call s:up_labels() | call s:fold_quiet() | endif
    " （checktime で別のバッファの分が来ることもあるので、b: ではなく <abuf> に）
    autocmd FileChangedShellPost <buffer> call setbufvar(str2nr(expand('<abuf>')), 'the_note_base', s:readnote(expand('<afile>:p')))
    if l:group
      autocmd BufEnter,FileChangedShellPost,TextChanged,InsertLeave <buffer> if str2nr(expand('<abuf>')) == bufnr('%') | call the_note#go#tasks_refresh() | endif
    endif
  augroup END
  call the_note#syntax()
  call s:hide_yaml()
  call s:up_labels()
  call s:fold_quiet()
  " 無いノートへのリンクは、開いたときに消す（あとで自動で保存される）
  if s:has_dead(s:lines())
    let l:new = call('s:render', [s:full_lines(bufnr('%'))] + s:rel_args(expand('<afile>:t:r')))
    call s:writenote(l:new, expand('<afile>:p'))
    call s:set_buffer(bufnr('%'), l:new)
    setlocal nomodified
    let b:the_note_base = l:new
  endif
  if l:group | call the_note#go#tasks_refresh() | endif
endfunction

" \?  ショートカットの一覧（README の表から作る）
let s:root = expand('<sfile>:p:h:h')
let s:help_win = 0
let s:shift = {'at': 0, 'n': 0}
let s:help_prefix = 0
highlight default link TheNoteHelpSection Title
highlight default link TheNoteHelpKey Identifier

function! the_note#help() abort
  if s:help_win > 0 && !empty(popup_getpos(s:help_win))
    call popup_close(s:help_win)
    return
  endif
  let l:sections = [
        \ ['移動・検索', [['gj', '今日のジャーナリング'], ['gi', 'Index'], ['gs', 'ブロックを探して移動'], ['Enter', 'リンク先へ移動'], ['Tab / S-Tab', '次・前のリンク'], ['Backspace / g.', '戻る・進む'], ['_', '直前のノートと往復']]],
        \ ['ブロック・分類', [['---', '話が変わったら入れる（ブロックの区切り）'], ['gw / Ctrl+J（入力中も）', 'ノートの最後に --- を入れて書き始める'], ['Ctrl+L', '押した行の下で分ける（空行・---・空行を入れて、その下で書く。入力中も）'], ['ga', 'カーソルの上の一番近い印（無ければブロックの名前）を付ける・変える'], ['go', 'ブロックの表示・絞り込み・選択'], ['gt', '選択した文章にタグを付ける'], ['r', 'グループ内の go で参照先を登録する'], ['C', 'グループ内の go で Markdown のチェック欄を作る・外す'], ['Space', '通常画面で Markdown のチェックを切り替える'], ['a', 'グループ内の go でグループを編集する'], ['gu', '上（from:/up: の親。日記・グループ）へ移動。複数ならポップで選ぶ（数字・↑↓・Enter）'], ['gx', '続く空行を1つに詰める（押したときだけ）']]],
        \ ['ノート・リンク', [['gn', '子ノートを作ってリンクにする（選択中は、その文字をリンクに。印の行なら印の子）'], ['gr', '題を変える（今の題を残して直す。空から打つなら Ctrl+U）'], ['gl', 'ブロックへのリンクを入れる（名前が無ければ聞く。そのまま Enter で最初の文が名前。選択中は、その文字をリンクに）'], ['一覧で', 'Enter 決める ／ → ブロックの中へ（Enter・r その行に印 ／ s 分ける） ／ b・BS 戻る ／ r 名前・印 ／ 1〜4 すべて・印・ブロック・ライン ／ o 個別ノートの中も ／ t 続けて ⇔ 1回で ／ q・Ctrl+Q 閉じる ／ ? ほかのキー']]],
        \ ['編集・表示', [['Ctrl+T', '時刻を入力'], ['Ctrl+D (挿入)', '日付を入力'], ['Ctrl+V', '貼り付け（入力中も。画像は attachments/ に保存して <img>）'], ['gp / gP', 'クリップボードから貼り付け（画像なら attachments/ に保存して <img>（幅 50%）。ブラウザの画像の URL だけなら落としてくる）'], ['gp (選択中)', '選択を、コピーしておいたリンクにする'], ['ファイルのパス', 'パスだけの行は、保存でファイルを attachments/ に取り込んでリンクにする（gp でコピーしたファイルも可）'], ['gP', '親子パネルを切替'], ['gy', 'YAML 表示切替'], ['gm', '指定のアプリで開く（:TheNoteOpenApp で決める）'], ['\+ / \- / \=', '文字サイズ調整']]],
        \ ['チェック・区切り', [['gC', 'チェックボックスを付ける・外す（範囲選択でその行。グループのノートならチェック付きのグループ ⇔ 普通。チェック済みがあれば yes で外す）'], ['Ctrl+K', 'ブロックの中の区切り（「-」の行・緑の線）を入れる（入力中も）']]],
        \ ['AI・設定', [['gh', 'ホーム（AI 接続・AI に許すこと・マニュアル・言語・vault・この画面）'], [':TheNoteManual', 'AI向けマニュアルを開く'], [':TheNoteVault', 'vault の切替']]]
        \ ]
  let l:out = []
  for [l:section, l:rows] in l:sections
    if !empty(l:out) | call add(l:out, {'text': ''}) | endif
    call add(l:out, {'text': '■ ' . l:section, 'props': [{'col': 1, 'length': strlen('■ ' . l:section), 'type': 'TheNoteHelpSection'}]})
    for [l:key, l:desc] in l:rows
      let l:line = '  ' . l:key . repeat(' ', max([2, 20 - strdisplaywidth(l:key)])) . l:desc
      call add(l:out, {'text': l:line, 'props': [{'col': 3, 'length': strlen(l:key), 'type': 'TheNoteHelpKey'}]})
    endfor
  endfor
  if empty(prop_type_get('TheNoteHelpSection'))
    call prop_type_add('TheNoteHelpSection', {'highlight': 'TheNoteHelpSection'})
  endif
  if empty(prop_type_get('TheNoteHelpKey'))
    call prop_type_add('TheNoteHelpKey', {'highlight': 'TheNoteHelpKey'})
  endif
  let s:help_prefix = 0
  let s:help_win = popup_create(l:out, {'title': ' 操作ガイド ｜ j/k スクロール・Esc/q/gh 閉じる ',
        \ 'border': [], 'padding': [0, 1, 0, 1], 'maxheight': max([1, &lines - 5]), 'minwidth': min([64, &columns - 4]),
        \ 'maxwidth': max([1, &columns - 4]), 'scrollbar': 1, 'mapping': 0, 'wrap': 1,
        \ 'filter': function('s:help_filter'), 'callback': function('s:help_closed')})
endfunction

function! s:help_closed(win, result) abort
  let s:help_win = 0
  let s:help_prefix = 0
endfunction

function! s:help_filter(win, key) abort
  if a:key ==# 'q' || a:key ==# "\<Esc>" || (s:help_prefix && a:key ==# 'h')
    call popup_close(a:win)
    return 1
  endif
  let s:help_prefix = a:key ==# 'g'
  if a:key ==# 'j' || a:key ==# "\<Down>" || a:key ==# "\<ScrollWheelDown>"
    call win_execute(a:win, "normal! \<C-e>")
  elseif a:key ==# 'k' || a:key ==# "\<Up>" || a:key ==# "\<ScrollWheelUp>"
    call win_execute(a:win, "normal! \<C-y>")
  elseif a:key ==# "\<PageDown>" || a:key ==# "\<C-d>"
    call win_execute(a:win, "normal! \<C-d>")
  elseif a:key ==# "\<PageUp>" || a:key ==# "\<C-u>"
    call win_execute(a:win, "normal! \<C-u>")
  endif
  return 1
endfunction

" 印の文字を上から順に（本文にある「### 語」。印の下の関係の行は除く）
function! s:mark_texts(lines) abort
  let l:end = s:down_start(a:lines)
  let l:out = []
  for l:i in s:match_all(a:lines, '^###\s\+\S', 0, l:end < 0 ? len(a:lines) : l:end)
    let l:t = s:mark_text(a:lines[l:i])
    if l:t !=# '' && !s:in_meta(a:lines, l:i) | call add(l:out, l:t) | endif
  endfor
  return l:out
endfunction

" 印の名前の変更 [[古, 新], ...]。なくなった名前と増えた名前が同じ数のときだけ、上から順に組にする
function! s:mark_renames(old, new) abort
  let l:ok = map(copy(a:old), 's:anchor_key(v:val)')
  let l:nk = map(copy(a:new), 's:anchor_key(v:val)')
  let l:gone = filter(copy(a:old), 'index(l:nk, s:anchor_key(v:val)) < 0')
  let l:came = filter(copy(a:new), 'index(l:ok, s:anchor_key(v:val)) < 0')
  if empty(l:gone) || len(l:gone) != len(l:came) | return [] | endif
  return map(range(len(l:gone)), '[l:gone[v:val], l:came[v:val]]')
endfunction

" 1行の中の、id の印 from へのリンクを to に。表示名が from と同じなら表示名も to に
function! s:relink(line, id, from, to) abort
  if a:line !~# s:link_pat | return a:line | endif
  let l:fk = s:anchor_key(a:from)
  let l:fl = substitute(a:from, '[][]', '', 'g')
  let l:tl = substitute(a:to, '[][]', '', 'g')
  return substitute(a:line, s:link_pat, {m -> m[2] ==# a:id && m[3] !=# '' && s:anchor_key(m[3]) ==# l:fk
        \ ? '[' . (m[1] ==# l:fl ? l:tl : m[1]) . '](' . a:id . '.md#' . s:anchor(a:to) . ')' : m[0]}, 'g')
endfunction

" ほかのノートの、id の印 from へのリンクを to に
function! s:relink_vault(id, from, to) abort
  for l:c in s:grep('(' . a:id . '.md#', 0)
    if l:c ==# a:id | continue | endif
    let l:old = s:read(l:c)
    let l:new = map(copy(l:old), {_, v -> s:relink(v, a:id, a:from, a:to)})
    if l:new !=# l:old | call s:store(l:c, l:new) | endif
  endfor
endfunction

" パスだけの行（端末へドラッグ・貼り付けしたファイル）は、取り込んでリンクの行にする。コードブロックの中は除く
function! s:convert_files(lines) abort
  if match(a:lines, '^\s*[''"]\=\(/\|\~/\|file://\)') < 0 | return copy(a:lines) | endif
  let l:code = 0
  let l:out = []
  for l:line in a:lines
    if l:line =~# '^\s*```' | let l:code = !l:code | endif
    if !l:code && l:line =~# '^\s*[''"]\=\(/\|\~/\|file://\)'
      let l:links = the_note#file_links(l:line)
      if len(l:links) == 1
        call add(l:out, l:links[0])
        continue
      endif
    endif
    call add(l:out, l:line)
  endfor
  return l:out
endfunction

function! s:before_write() abort
  let l:id = expand('%:t:r')
  let l:raw = s:lines()
  let l:title = s:title_in(l:raw, l:id)
  if s:is_group(l:id) && l:title !=# get(b:, 'the_note_title', l:title)
        \ && s:group_name_taken(l:title, l:id, get(s:ups_in(l:raw), 0, 'index'))
    throw '同じ名前のグループが既にあります'
  endif
  let l:id = expand('<afile>:t:r')
  let l:old = s:convert_files(l:raw)
  " down に手で書き足したリンクは、相手の up に自分を書いて本当の子にする
  let l:known = get(b:, 'the_note_downs', [])
  for l:c in s:downs_in(l:old)
    if index(l:known, l:c) < 0 && l:c !=# l:id && filereadable(s:path(l:c))
      let l:cl = s:read(l:c)
      let l:cn = s:add_ups(l:cl, [l:id])
      if l:cn !=# l:cl | call s:store(l:c, l:cn) | endif
    endif
  endfor
  if s:fmt3()
    " tag の付いたブロックに ID が無ければ区切りのすぐ下に足す（グループからのリンクの行き先）
    let l:old = the_note#py('_tn.tag_ids(_A(1), _A(2))', l:old, l:id)
  else
  " 印の下の context/group を手で変えたら、相手に載せる・外す
  " 印の名前を手で変えたら、あちこちのリンク（行き先の #印 と、同じ名前の表示名）も新しい名前にする
  let l:marks = s:mark_texts(l:old)
  for [l:from, l:to] in s:mark_renames(get(b:, 'the_note_marks', l:marks), l:marks)
    let l:old = map(l:old, {_, v -> s:relink(v, l:id, l:from, l:to)})
    call s:relink_vault(l:id, l:from, l:to)
  endfor
  let b:the_note_marks = l:marks
  let l:heads = s:mark_heads(l:old)
  call s:sync_mark_heads(l:id, get(b:, 'the_note_mark_heads', l:heads), l:heads)
  let b:the_note_mark_heads = l:heads
  endif
  let l:relations = s:rel_args(l:id)
  let s:ctx_group = s:is_group(l:id)
  try
    let l:new = call('s:render', [l:old] + l:relations)
  finally
    let s:ctx_group = -1
  endtry
  if l:new !=# l:raw
    " 行の増減には Vim がカーソルと表示位置を合わせる。行番号を元に戻すと、文章とずれる
    let l:want = winsaveview().curswant
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview({'curswant': l:want})
  endif
endfunction

function! s:after_write() abort
  let l:id = expand('<afile>:t:r')
  let l:new_ups = s:ups_in(s:lines())
  let l:old_ups = get(b:, 'the_note_ups', [])
  " 外した親・足した親・題が変わったかもしれない親を全部作り直す
  let l:refs = s:refparents(s:lines())
  for l:p in uniq(sort(l:old_ups + l:new_ups + get(b:, 'the_note_refparents', []) + l:refs))
    if l:p !=# l:id
      call s:update(l:p)
    endif
  endfor
  let l:new_links = s:body_links(s:lines())
  let l:old_links = get(b:, 'the_note_links', l:new_links)
  for l:t in uniq(sort(filter(copy(l:old_links), 'index(l:new_links, v:val) < 0') + filter(copy(l:new_links), 'index(l:old_links, v:val) < 0')))
    if l:t !=# l:id | call s:update(l:t) | endif
  endfor
  let b:the_note_links = l:new_links
  let b:the_note_ups = l:new_ups
  let b:the_note_refparents = l:refs
  let b:the_note_downs = s:downs_in(s:lines())
  let l:title = s:title_in(getline(1, 20), l:id)
  let l:old_title = get(b:, 'the_note_title', l:title)
  if l:title !=# l:old_title
    call s:retitle_links(l:id, l:old_title, l:title)
  endif
  let b:the_note_title = l:title
  if s:fmt3() | call s:sync_tag_groups() | endif
  call the_note#panel_refresh()
endfunction

" 形式 3: グループの note: の一覧をブロックの tag から作り直す（正本は tag）。知らないグループは知らせるだけ
function! s:sync_tag_groups() abort
  let l:v = s:dir()
  " グループの名前・親が変わっていたら、tag のパスを今のものに
  for [l:nid, l:lines] in items(the_note#py('_tn.retag_plan(_A(1))', l:v))
    if l:nid ==# expand('%:t:r')
      let l:view = winsaveview()
      call s:set_buffer(bufnr('%'), l:lines)
      call winrestview(l:view)
      call s:writenote(l:lines, s:path(l:nid))
      setlocal nomodified
      let b:the_note_base = l:lines
    else
      call s:store(l:nid, l:lines)
    endif
  endfor
  let l:r = the_note#py('_tn.group_plan(_A(1))', l:v)
  for [l:gid, l:lines] in items(l:r[0])
    call s:store(l:gid, l:lines)
  endfor
  let l:me = expand('%:t:r')
  let l:unknown = uniq(sort(map(filter(copy(l:r[1]), 'v:val[0] ==# l:me'), 'v:val[1]')))
  if !empty(l:unknown)
    echohl WarningMsg
    echomsg 'the-note: そのグループはありません: ' . join(l:unknown, '、')
    echohl None
  endif
endfunction

" 題が変わったとき: ほかのノートの [古い題](id.md) を [新しい題](id.md) に。
" 自分で別の名前を付けたリンクはそのまま。up と down は名前ごと作り直す
function! s:retitle_links(id, old, new) abort
  let l:from = '\V[' . escape(a:old, '\') . '](' . a:id . '.md)'
  let l:to = escape('[' . a:new . '](' . a:id . '.md)', '\&~')
  for l:c in s:grep('(' . a:id . '.md)', 0)
    if l:c ==# a:id | continue | endif
    let l:old = s:read(l:c)
    let l:new = map(copy(l:old), {_, v -> v =~# '^###\s\+' . s:link_pat . '$' ? v : substitute(v, l:from, l:to, 'g')})
    let l:new = s:render(l:new, s:downs_in(l:new))
    if l:new !=# l:old
      call s:store(l:c, l:new)
    endif
  endfor
endfunction

" gr: 今の題を残して直す（retitle(0) は空から）
function! the_note#retitle(keep) abort
  let l:id = expand('%:t:r')
  let l:cur = s:title_in(getline(1, 20), l:id)
  let l:t = trim(input('題: ', a:keep && l:cur !=# l:id ? l:cur : ''))
  redraw
  if l:t ==# '' || l:t ==# l:cur | return | endif
  call the_note#set_title(l:t)
endfunction

function! the_note#set_title(title) abort
  let l:id = expand('%:t:r')
  if s:is_group(l:id) && s:group_name_taken(a:title, l:id)
    echohl ErrorMsg | echom '同じ名前のグループが既にあります: ' . a:title | echohl None
    return
  endif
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

function! s:group_name_taken(title, except, ...) abort
  for l:p in globpath(s:dir(), '*.md', 0, 1)
    let l:id = fnamemodify(l:p, ':t:r')
    if l:id !=# a:except && s:is_group(l:id) && trim(s:title(l:id)) ==# trim(a:title)
          \ && (!a:0 || get(s:ups_in(s:read(l:id)), 0, 'index') ==# a:1)
      return 1
    endif
  endfor
  return 0
endfunction

function! s:create(title, parent, ...) abort
  if a:0 && a:1 && s:group_name_taken(a:title, '')
    throw '同じ名前のグループが既にあります: ' . a:title
  endif
  if !isdirectory(s:dir())
    call mkdir(s:dir(), 'p')
  endif
  let l:id = s:new_id()
  let l:lines = ['---'] + (a:0 && a:1 ? ['type: group'] : []) + [s:created_line(l:id), '---', '# ' . a:title]
  if a:parent !=# ''
    " a:2 は印の文字（印の子）
    let l:lines += s:head_lines([a:parent], a:0 > 1 && a:2 !=# ''
          \ ? {a:parent: [s:mark_disp(a:2), s:anchor(a:2)]} : {})
  endif
  call s:writenote(l:lines + [''], s:path(l:id))
  if a:parent !=# ''
    call s:update(a:parent)
  endif
  return l:id
endfunction

function! s:create_tag_group(title, parent) abort
  if a:title ==# '' || a:title =~# '[/#\[\]]' || s:group_name_taken(a:title, '', a:parent)
    throw 'この場所ではグループ名を使えません: ' . a:title
  endif
  let l:id = s:new_id()
  call s:writenote(['---', s:created_line(l:id), '---', '# ' . a:title, 'parent:', s:link(a:parent)], s:path(l:id))
  call s:update(a:parent)
  return l:id
endfunction

" 開く。移動元のノートと画面位置を履歴に積む。a:2 は同じノート内の移動も記録する指定
function! s:open(id, ...) abort
  let l:how = a:0 ? a:1 : ''
  if &modified && expand('%:p') !=# ''
    silent update
  endif
  let l:cur = s:is_note(expand('%:p')) ? expand('%:t:r') : ''
  let l:entry = {'id': l:cur, 'view': winsaveview()}
  if l:cur !=# a:id
    execute 'edit' fnameescape(s:path(a:id))
  elseif l:how ==# '' && !(a:0 > 1 && a:2)
    return
  endif
  if l:cur ==# '' | return | endif
  let w:the_note_back = get(w:, 'the_note_back', [])
  let w:the_note_fwd = get(w:, 'the_note_fwd', [])
  if l:how ==# 'back'
    call add(w:the_note_fwd, l:entry)
  else
    call add(w:the_note_back, l:entry)
    if l:how ==# '' | let w:the_note_fwd = [] | endif
  endif
endfunction

" 旧形式（IDのみ）の履歴も読めるようにする
function! s:history_id(entry) abort
  return type(a:entry) == v:t_dict ? a:entry.id : a:entry
endfunction

function! s:restore_history(entry) abort
  if type(a:entry) == v:t_dict
    call winrestview(a:entry.view)
  endif
endfunction

" ⌫ 戻る / g. 進む
function! the_note#go_back() abort
  call s:walk('the_note_back', 'back')
endfunction

function! the_note#go_forward() abort
  call s:walk('the_note_fwd', 'forward')
endfunction

function! s:walk(var, how) abort
  let l:list = get(w:, a:var, [])
  while !empty(l:list) && !filereadable(s:path(s:history_id(l:list[-1])))
    call remove(l:list, -1)
  endwhile
  if empty(l:list)
    echo a:how ==# 'back' ? 'これより前はありません' : 'これより先はありません'
    return
  endif
  let l:entry = l:list[-1]
  call s:open(s:history_id(l:entry), a:how)
  call remove(l:list, -1)
  call s:restore_history(l:entry)
endfunction

" _ 直前のノートと往復
function! the_note#go_previous() abort
  let l:list = get(w:, 'the_note_back', [])
  if empty(l:list)
    echo '直前のノートはありません'
    return
  endif
  let l:entry = l:list[-1]
  call s:open(s:history_id(l:entry), '', 1)
  call s:restore_history(l:entry)
endfunction

" Tab / Shift+Tab 次の / 前のリンクへ
function! the_note#jump_link(forward) abort
  " 端まで来たら止まる（ぐるっと回らない）。畳んだリンク（印）と、畳む前のリンクの両方
  let l:here = [line('.'), col('.')]
  let l:cands = []
  for [l:n, l:ps] in items(s:props_by_line(bufnr('%')))
    for l:p in l:ps
      if l:p.start | call add(l:cands, [str2nr(l:n), l:p.col]) | endif
    endfor
  endfor
  let l:raw = searchpos(s:link_pat, a:forward ? 'nW' : 'nbW')
  if l:raw[0] > 0 | call add(l:cands, l:raw) | endif
  if a:forward
    call filter(l:cands, 'v:val[0] > l:here[0] || (v:val[0] == l:here[0] && v:val[1] > l:here[1])')
    call sort(l:cands, {a, b -> a[0] != b[0] ? a[0] - b[0] : a[1] - b[1]})
  else
    call filter(l:cands, 'v:val[0] < l:here[0] || (v:val[0] == l:here[0] && v:val[1] < l:here[1])')
    call sort(l:cands, {a, b -> a[0] != b[0] ? b[0] - a[0] : b[1] - a[1]})
  endif
  if !empty(l:cands) | call cursor(l:cands[0][0], l:cands[0][1]) | endif
endfunction

" 旧形式のグループを作り、その ID を返す（既存の呼び出し用）
function! the_note#create_group(title, ...) abort
  return s:create(a:title, a:0 ? a:1 : s:topic_root(), 1)
endfunction

" 先頭の YAML は画面から外して b:the_note_yaml に覚える（一切表示しない）。保存のときだけファイルに戻す。\y で出す・隠す
function! s:full_lines(buf) abort
  let l:lines = s:buf_lines(a:buf)
  " 読み直したばかりで YAML がバッファにあるときは、覚えている方を足さない
  if s:yaml_len(l:lines[: 30]) > 0 | return l:lines | endif
  return getbufvar(a:buf, 'the_note_yaml', []) + l:lines
endfunction

" 履歴に残さず、変更の印も変えずに、バッファの行を書き換える
function! s:quiet(cmd) abort
  let l:mod = &l:modified
  let l:ul = &l:undolevels
  let l:ma = &l:modifiable
  setlocal modifiable undolevels=-1
  try
    execute a:cmd
  finally
    let &l:undolevels = l:ul
    let &l:modified = l:mod
    let &l:modifiable = l:ma
  endtry
endfunction

function! s:hide_yaml() abort
  if get(b:, 'the_note_show_yaml', 0) | return | endif
  let l:n = s:yaml_len(getline(1, 30))
  if l:n == 0 | return | endif
  let b:the_note_yaml = getline(1, l:n)
  call s:quiet('silent 1,' . l:n . 'delete _')
endfunction

" 読み込んだときに畳む（履歴に残さない）
function! s:fold_quiet() abort
  if match(getline(1, '$'), s:fold_pat) >= 0
    call s:quiet('call s:fold_buf(' . bufnr('%') . ')')
  endif
  call s:shadow()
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

" ---------------------------------------------------------------- リンク先を行から外す
" [題](ID.md#印) の「(ID.md#印)」は、隠しても折り返しの幅を取る（何も無い行が出る）。
" そこでバッファには「題」だけを置き、行き先は文字に付けた印（テキストプロパティ）に覚える。
" 読むとき（s:lines / s:gl）と保存のときだけ元の形に戻す。ファイルはいつも [題](ID.md) のまま。
" 画像 ![…](…) は畳まず、そのまま見せる
let s:fold_pat = '\%(!\)\@<!\(\[\)\([^\]]\+\)\(\](\%(\%(\d\{14}\|index\)\.md\%(#[^)]*\)\=\|attachments\/[^)]*\))\)'
let s:lid = 0

function! s:prop_type() abort
  if empty(prop_type_get('the_note_link'))
    call prop_type_add('the_note_link', {'highlight': 'TheNoteLink', 'priority': 20})
  endif
endfunction

function! s:lt(buf) abort
  let l:lt = getbufvar(a:buf, 'the_note_lt', 0)
  if type(l:lt) != v:t_dict
    let l:lt = {}
    call setbufvar(a:buf, 'the_note_lt', l:lt)
  endif
  return l:lt
endfunction

" バッファのリンクの印を、行ごとに（{行番号: [印, …]}）
function! s:props_by_line(buf, ...) abort
  let l:by = {}
  if empty(prop_type_get('the_note_link')) || !bufloaded(a:buf) | return l:by | endif
  let l:opt = {'bufnr': a:buf, 'types': ['the_note_link']}
  if a:0
    let l:ps = map(prop_list(a:1, l:opt), 'extend(v:val, {"lnum": a:1})')
  else
    let l:ps = prop_list(1, extend(l:opt, {'end_lnum': -1}))
  endif
  for l:p in l:ps
    if l:p.length > 0
      if !has_key(l:by, l:p.lnum) | let l:by[l:p.lnum] = [] | endif
      call add(l:by[l:p.lnum], l:p)
    endif
  endfor
  for l:k in keys(l:by) | call sort(l:by[l:k], {a, b -> a.col - b.col}) | endfor
  return l:by
endfunction

" 印の付いた行の文字を、元の [題](…) の形に（[s, e) の範囲だけなら、丸ごと入っているリンクだけ戻す）
function! s:ex_text(text, ps, lt, ...) abort
  let l:t = a:text
  let [l:s0, l:e0] = a:0 ? [a:1, a:2] : [0, len(a:text)]
  for l:p in reverse(copy(a:ps))
    let l:e = get(a:lt, l:p.id, [])
    let l:s = l:p.col - 1
    let l:end = l:s + l:p.length
    if empty(l:e) || l:s < l:s0 || l:end > l:e0 | continue | endif
    let l:t = strpart(l:t, 0, l:end) . (l:p.end ? l:e[1] : '') . strpart(l:t, l:end)
    let l:t = strpart(l:t, 0, l:s) . (l:p.start ? l:e[0] : '') . strpart(l:t, l:s)
  endfor
  return a:0 ? strpart(l:t, l:s0, len(l:t) - len(a:text) + l:e0 - l:s0) : l:t
endfunction

" 畳んだ行の位置 c（0 から・バイト）を、元の形の行の位置に
function! s:to_full(ps, lt, c) abort
  let l:add = 0
  for l:p in a:ps
    let l:e = get(a:lt, l:p.id, ['', ''])
    let l:s = l:p.col - 1
    if a:c >= l:s + l:p.length
      let l:add += (l:p.start ? len(l:e[0]) : 0) + (l:p.end ? len(l:e[1]) : 0)
    elseif a:c >= l:s
      let l:add += l:p.start ? len(l:e[0]) : 0
      break
    else
      break
    endif
  endfor
  return a:c + l:add
endfunction

" 元の形の行（バッファ全部・1行）
" 元の形の行。同じ変更回数（changedtick）の間は、作り直さず写しを返す（保存の間に何度も呼ばれるため）
let s:lines_cache = {}
" go で並べ替えて見せているときは、元の順に戻した形（保存も、ほかの処理もこの形を使う）
function! s:buf_lines(buf) abort
  let l:lines = s:buf_lines_raw(a:buf)
  if !empty(getbufvar(a:buf, 'the_note_go_view', {}))
    return the_note#go#unorder(a:buf, l:lines)
  endif
  return l:lines
endfunction

function! s:buf_lines_raw(buf) abort
  let l:tick = getbufvar(a:buf, 'changedtick', -1)
  let l:c = get(s:lines_cache, a:buf, [])
  if !empty(l:c) && l:c[0] == l:tick && l:c[1] == len(s:lt(a:buf))
    return copy(l:c[2])
  endif
  let l:lines = getbufline(a:buf, 1, '$')
  let l:by = s:props_by_line(a:buf)
  if !empty(l:by)
    let l:lt = s:lt(a:buf)
    for [l:n, l:ps] in items(l:by)
      let l:lines[l:n - 1] = s:ex_text(l:lines[l:n - 1], l:ps, l:lt)
    endfor
  endif
  let s:lines_cache[a:buf] = [l:tick, len(s:lt(a:buf)), copy(l:lines)]
  return l:lines
endfunction

function! s:lines() abort
  return s:buf_lines(bufnr('%'))
endfunction

function! s:gl(lnum) abort
  let l:n = type(a:lnum) == v:t_string ? line(a:lnum) : a:lnum
  return s:ex_text(getline(l:n), get(s:props_by_line(bufnr('%'), l:n), l:n, []), s:lt(bufnr('%')))
endfunction

" 試験用: 今のバッファを元の形で
function! the_note#lines() abort
  return s:lines()
endfunction

function! the_note#default_name(line) abort
  return s:default_name(a:line)
endfunction

function! the_note#gl(lnum) abort
  return s:gl(a:lnum)
endfunction

" 元の形のリンクを、文字＋印に畳む。行の位置の写し（元の形の位置 → 畳んだ位置）も返す
function! s:fold_text(full) abort
  let l:out = ''
  let l:props = []
  let l:map = []
  let l:start = 0
  while 1
    let l:m = matchstrpos(a:full, s:fold_pat, l:start)
    if l:m[1] < 0 | break | endif
    let l:ml = matchlist(l:m[0], s:fold_pat)
    let l:out .= strpart(a:full, l:start, l:m[1] - l:start)
    call add(l:map, [l:m[1], len(l:ml[1]), len(l:ml[2]), len(l:ml[3]), len(l:out)])
    call add(l:props, [len(l:out) + 1, len(l:ml[2]), l:ml[1], l:ml[3]])
    let l:out .= l:ml[2]
    let l:start = l:m[2]
  endwhile
  return [l:out . strpart(a:full, l:start), l:props, l:map]
endfunction

" バッファの中の [題](ID.md) を畳む。畳むものが無ければ何もしない
function! s:fold_buf(buf) abort
  if !bufloaded(a:buf) || !s:is_note(fnamemodify(bufname(a:buf), ':p')) | return 0 | endif
  " 入力中の行は触らない（入力を終えたときに畳む）
  if a:buf == bufnr('%') && mode() =~# '^[iR]' | return 0 | endif
  let l:lines = getbufline(a:buf, 1, '$')
  if match(l:lines, s:fold_pat) < 0 | return 0 | endif
  call s:prop_type()
  let l:lt = s:lt(a:buf)
  let l:by = s:props_by_line(a:buf)
  let l:cur = a:buf == bufnr('%') ? getcurpos() : []
  let l:ma = getbufvar(a:buf, '&modifiable')
  if !l:ma | call setbufvar(a:buf, '&modifiable', 1) | endif
  try
    for l:i in range(len(l:lines))
      if l:lines[l:i] !~# s:fold_pat | continue | endif
      let l:ps = get(l:by, l:i + 1, [])
      let l:full = s:ex_text(l:lines[l:i], l:ps, l:lt)
      let [l:out, l:props, l:map] = s:fold_text(l:full)
      call setbufline(a:buf, l:i + 1, l:out)
      for [l:col, l:len, l:pre, l:post] in l:props
        let s:lid += 1
        let l:lt[s:lid] = [l:pre, l:post]
        call prop_add(l:i + 1, l:col, {'bufnr': a:buf, 'type': 'the_note_link', 'length': l:len, 'id': s:lid})
      endfor
      if !empty(l:cur) && l:cur[1] == l:i + 1
        let l:f = s:to_full(l:ps, l:lt, l:cur[2] - 1)
        let l:c = s:fold_col(l:map, l:f)
        call cursor(l:i + 1, min([l:c + 1, max([1, len(l:out)])]))
      endif
    endfor
  finally
    if !l:ma | call setbufvar(a:buf, '&modifiable', 0) | endif
  endtry
  return 1
endfunction

" 元の形の位置 f を、畳んだ行の位置に
function! s:fold_col(map, f) abort
  let l:shift = 0
  for [l:ms, l:a, l:t, l:b, l:ns] in a:map
    if a:f < l:ms | break | endif
    if a:f < l:ms + l:a + l:t | return l:ns + max([0, a:f - l:ms - l:a]) | endif
    " 閉じ（](…)）の中は、リンクの文字の後ろ
    if a:f < l:ms + l:a + l:t + l:b | return l:ns + l:t | endif
    let l:shift = l:ns + l:t - (l:ms + l:a + l:t + l:b)
  endfor
  return a:f + l:shift
endfunction

" 打ったり貼ったりして出てきたリンクを畳む（同じ「元に戻す」の中に入れる）
function! s:fold_changed() abort
  if mode() !=# 'n' | return | endif
  if match(getline(1, '$'), s:fold_pat) >= 0
    silent! undojoin
    call s:fold_buf(bufnr('%'))
  endif
  call s:shadow()
endfunction

" 消した行のリンク先を取り戻せるように、直前の中身を覚えておく
function! s:shadow() abort
  let b:the_note_shadow = {'lines': getline(1, '$'), 'by': s:props_by_line(bufnr('%'))}
endfunction

" コピー・削除したリンクは、レジスタに元の形で入れる（貼るとまた畳まれる）
function! s:on_yank() abort
  let l:ev = v:event
  if l:ev.regtype !~# '^[vV]$' || empty(l:ev.regcontents) | return | endif
  let l:rc = l:ev.regcontents
  if l:ev.operator ==# 'y'
    let l:src = {'lines': getline(1, '$'), 'by': s:props_by_line(bufnr('%'))}
  else
    let l:src = get(b:, 'the_note_shadow', {})
    if empty(l:src) | return | endif
  endif
  if empty(l:src.by) | return | endif
  let l:lt = s:lt(bufnr('%'))
  let l:l1 = line("'[")
  let l:out = []
  for l:k in range(len(l:rc))
    let l:n = l:l1 + l:k
    if l:n > len(l:src.lines) | return | endif
    let l:text = l:src.lines[l:n - 1]
    if l:ev.regtype ==# 'V'
      let [l:s, l:e] = [0, len(l:text)]
    else
      let l:s = l:k == 0 ? col("'[") - 1 : 0
      let l:e = l:s + len(l:rc[l:k])
    endif
    if strpart(l:text, l:s, l:e - l:s) !=# l:rc[l:k] | return | endif
    call add(l:out, s:ex_text(l:text, get(l:src.by, l:n, []), l:lt, l:s, l:e))
  endfor
  if l:out ==# l:rc | return | endif
  let l:names = [l:ev.regname ==# '' ? '"' : l:ev.regname]
  if l:ev.regname ==# ''
    call add(l:names, l:ev.operator ==# 'y' ? '0' : (l:ev.regtype ==# 'V' || len(l:rc) > 1 ? '1' : '-'))
    if &clipboard =~# 'unnamedplus' | call add(l:names, '+') | elseif &clipboard =~# 'unnamed' | call add(l:names, '*') | endif
  endif
  for l:r in l:names
    call setreg(l:r, l:out, l:ev.regtype)
  endfor
  " ~/.vimrc がヤンクをクリップボード（wl-copy）へ送っているなら、元の形で送り直す（先に畳んだ形が送られている）
  if l:ev.operator ==# 'y' && exists('#YankToClipboard#TextYankPost') && executable('wl-copy') && !get(g:, 'the_note_no_clipboard', 0)
    call system('wl-copy', l:out + (l:ev.regtype ==# 'V' ? [''] : []))
  endif
endfunction

" 保存: バッファは触らず、元の形（YAML とリンク先）でファイルに書く
function! s:write_cmd() abort
  let l:file = expand('<afile>:p')
  if mode() =~# '^[iR]' && l:file ==# expand('%:p')
    " 入力中（自動保存）は、書いている所を動かさない: 整えずにファイルへ書くだけ。
    " 変更ありのままにしておき、入力を終えたとき（Esc）に整えて保存する
    " 外（AI・GUI など）で書き換えられていたら、入力中は書かない（Esc の保存で合わせる）
    if s:outside_changed(l:file) | return | endif
    let l:lines = s:full_lines(bufnr('%'))
    if s:writenote(l:lines, l:file) != 0
      throw '書けません: ' . l:file
    endif
    let b:the_note_base = l:lines
    return
  endif
  if l:file ==# expand('%:p') && !s:merge_outside(l:file) | return | endif
  " 文章を書いただけ（リンク・印・区切り・題に触れていない）なら、整え直さずに書く（長い日記で速く）
  " 開いてから一度は全部整えたノートだけ（古い形や、外で書かれた分は、まず整える）
  if l:file ==# expand('%:p') && get(b:, 'the_note_tidy', 0) && type(get(b:, 'the_note_base', v:null)) == v:t_list
    let l:lines = s:full_lines(bufnr('%'))
    if s:plain_edit(b:the_note_base, l:lines)
      if s:writenote(l:lines, l:file) != 0
        throw '書けません: ' . l:file
      endif
      setlocal nomodified
      let b:the_note_base = l:lines
      return
    endif
  endif
  call s:before_write()
  let l:lines = s:full_lines(bufnr('%'))
  if s:writenote(l:lines, l:file) != 0
    throw '書けません: ' . l:file
  endif
  if l:file ==# expand('%:p')
    setlocal nomodified
    let b:the_note_base = l:lines
    let b:the_note_tidy = 1
  endif
  call s:after_write()
endfunction

" 前の中身 old から new への変更が、本文の文章だけか（整え直しても何も変わらないか）。
" 変わった所（1か所）の前後の行も含めて、リンク・印・区切り・題・関係・コード・画像が無いこと
let s:plain_bad = '](\|^\s*#\|^---$\|^-$\|^tag:\|^from:\|^<a id=\|^\s*```\|<img\|^\s*[''"]\=\(/\|\~/\|file://\)\|^\(context\|from\|up\|group\|down\|backlinks\|note\):'
function! s:plain_edit(old, new) abort
  if a:old ==# a:new | return 1 | endif
  let l:n = min([len(a:old), len(a:new)])
  let l:a = 0
  while l:a < l:n && a:old[l:a] ==# a:new[l:a] | let l:a += 1 | endwhile
  let l:b = 0
  while l:b < l:n - l:a && a:old[-1 - l:b] ==# a:new[-1 - l:b] | let l:b += 1 | endwhile
  let l:o = a:old[l:a : len(a:old) - l:b - 1]
  let l:w = a:new[l:a : len(a:new) - l:b - 1]
  " 前後の1行も見る（区切りや印のすぐ隣に書くと、空行が入るため）
  let l:near = (l:a > 0 ? [a:new[l:a - 1]] : []) + (l:b > 0 ? [a:new[len(a:new) - l:b]] : [])
  if match(l:o + l:w + l:near, s:plain_bad) >= 0 | return 0 | endif
  " 本文の中（題の下の関係より後・ノートの最後の関係より前）で、次の文の行が印でないこと
  let l:d = s:down_start(a:new)
  if l:a == 0 || (l:d >= 0 && len(a:new) - l:b > l:d) | return 0 | endif
  let l:r = s:up_range(a:new)
  if !empty(l:r) && l:a <= l:r[1] + 1 | return 0 | endif
  if l:a <= s:yaml_len(a:new) | return 0 | endif
  let l:next = match(a:new, '\S', len(a:new) - l:b)
  if l:next >= 0 && a:new[l:next] =~# '^###' | return 0 | endif
  " 印の下の関係のかたまりの中・すぐ下でないこと
  if s:in_meta(a:new, l:a) | return 0 | endif
  return 1
endfunction

" ---------------------------------------------------------------- 外での書き換え（古い画面のまま上書きしない）
" b:the_note_base = 最後に読んだ／書いたときのファイルの中身。保存の前にファイルがこれと違えば、
" 開いている間に外（AI・GUI・同期）で書き換えられた。黙って上書きすると外の変更が消える

function! s:outside_changed(file) abort
  let l:base = get(b:, 'the_note_base', v:null)
  return type(l:base) == v:t_list && filereadable(a:file) && s:readnote(a:file) !=# l:base
endfunction

" 保存の前: 外の変更と自分の変更を合わせる。合わせられないときだけ聞く。1 = このまま保存する / 0 = 保存しない
function! s:merge_outside(file) abort
  if !s:outside_changed(a:file) | return 1 | endif
  let l:base = b:the_note_base
  let l:disk = s:readnote(a:file)
  let l:mine = s:full_lines(bufnr('%'))
  if l:mine ==# l:base
    " 自分は何も変えていない: 黙って読み直す
    call s:take_outside(l:disk)
    return 0
  endif
  let l:tmp = [tempname(), tempname(), tempname()]
  call writefile(l:base, l:tmp[0])
  call writefile(l:mine, l:tmp[1])
  call writefile(l:disk, l:tmp[2])
  let l:merged = systemlist('python3 -I ' . shellescape(s:root() . '/bin/the-note-merge') . ' ' . join(map(copy(l:tmp), 'shellescape(v:val)')))
  let l:clean = v:shell_error == 0
  for l:t in l:tmp | call delete(l:t) | endfor
  if l:clean
    call s:set_buffer(bufnr('%'), l:merged)
    call s:fold_quiet()
    let b:the_note_base = l:disk
    let b:the_note_tidy = 0
    echomsg 'the-note: 外（AI など）での変更と合わせて保存しました'
    return 1
  endif
  let l:ans = s:ask_clash()
  if l:ans ==# 'r'
    call s:take_outside(l:disk)
  elseif l:ans ==# 'o'
    return 1
  elseif l:ans ==# 'b'
    let l:id = s:clash_note(l:mine)
    call s:take_outside(l:disk)
    echomsg 'the-note: 自分の版は「' . s:title(l:id) . '」に残しました'
  endif
  return 0
endfunction

function! s:ask_clash() abort
  if exists('g:the_note_clash_answer') | return g:the_note_clash_answer | endif
  redraw
  echohl WarningMsg
  echo 'このノートは開いている間に外（AI・GUI など）で書き換えられ、同じ所を自分も変えています。'
  echohl None
  echo 'r 読み直す（自分の変更を捨てる） / o 上書き（外の変更が消える） / b 両方残す（自分の版を別のノートに） / ほか やめる: '
  let l:c = nr2char(getchar())
  redraw
  return l:c
endfunction

" 外の中身をバッファに入れて、変更なしにする
function! s:take_outside(disk) abort
  call s:set_buffer(bufnr('%'), a:disk)
  call s:fold_quiet()
  setlocal nomodified
  let b:the_note_base = a:disk
  let b:the_note_tidy = 0
  let b:the_note_ups = s:ups_in(s:lines())
  let b:the_note_links = s:body_links(s:lines())
endfunction

" 自分の版を「（衝突）題」のノートに残す（親は元のノートと同じ）
function! s:clash_note(mine) abort
  let l:y = s:yaml_len(a:mine)
  let l:body = a:mine[l:y :]
  let l:t = s:title_in(l:body[: 20], expand('%:t:r'))
  let l:id = s:new_id()
  let l:k = match(l:body, '^# ')
  if l:k >= 0
    let l:body[l:k] = '# （衝突）' . l:t
  else
    let l:body = ['# （衝突）' . l:t, ''] + l:body
  endif
  " 自分の版の down: / backlinks: は外す（元のノートの方が持つ）
  let l:d = s:down_start(l:body)
  if l:d >= 0 | let l:body = l:body[: l:d - 1] | endif
  let l:y2 = s:yaml_len(l:body)
  if l:y2 > 0
    call filter(l:body, 'v:key >= l:y2 || v:val !~# "^created:"')
    call insert(l:body, s:created_line(l:id), 1)
  else
    let l:body = ['---', s:created_line(l:id), '---'] + l:body
  endif
  call s:writenote(l:body, s:path(l:id))
  return l:id
endfunction

" \h は関係も聞く（d: 子 / u: 親 / o: 本文のリンクだけ。Enter は d）。a:2 で関係を渡せば聞かない
" \n  何を作るか聞く: Enter 子 / m 印の子 / h 子＋この下にリンク / u 親 / o 本文のリンクだけ
function! the_note#new_note() abort
  " 印の行なら、その印の子。ふつうは子ノートを作って、カーソル行の下にリンクを入れる
  if s:mark_text(s:gl('.')) !=# '' && !s:in_meta(s:lines(), line('.') - 1)
    call the_note#new_mark_child(line('.'))
  else
    call the_note#new_child(1, '', 'd')
  endif
endfunction

" 選んだ文字を題にした子ノートを作り、その文字をリンクにする
function! the_note#new_from_selection() abort
  if !s:capture_sel() | return | endif
  call the_note#link_selection_apply('+', trim(s:sel.text), 'd')
endfunction

" このノートの印から選ぶ（カーソルより上で一番近い印が先頭）
function! s:pick_mark() abort
  let l:marks = []
  let l:near = -1
  let l:d = s:down_start(s:lines())
  for l:n in range(1, l:d < 0 ? line('$') : l:d)
    let l:t = s:mark_text(s:gl(l:n))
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
  let l:t = s:mark_text(s:gl(a:lnum))
  if l:t ==# '' | return | endif
  let l:id = s:create(a:0 ? a:1 : '', expand('%:t:r'), 0, l:t)
  call s:open(l:id)
  call the_note#write_at_end()
endfunction

function! the_note#new_child(with_link, ...) abort
  let l:self = expand('%:t:r')
  let l:rel = a:0 >= 2 ? a:2 : 'd'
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
    call s:writenote(['# index', ''], s:path('index'))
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

" 日記は YAML の diary: 日付 で探す（題を変えても見つかる）。前の日記（題が日付で diary: が無い）は、題で見つけて diary: を足す
function! s:find_diary(day) abort
  for l:id in s:grep('diary: ' . a:day, 1)
    let l:lines = s:read(l:id)
    if index(l:lines[: s:yaml_len(l:lines) - 1], 'diary: ' . a:day) >= 0
      return l:id
    endif
  endfor
  let l:id = s:find_by_title(a:day)
  if l:id !=# '' && !s:is_group(l:id)
    call s:diary_mark(l:id, a:day)
    return l:id
  endif
  return ''
endfunction

" ノートの YAML に diary: 日付 を書く
function! s:diary_mark(id, day) abort
  let l:lines = s:read(a:id)
  let l:y = s:yaml_len(l:lines)
  if l:y > 0
    let l:k = match(l:lines[: l:y - 1], '^diary:')
    if l:k >= 0
      let l:lines[l:k] = 'diary: ' . a:day
    else
      call insert(l:lines, 'diary: ' . a:day, l:y - 1)
    endif
  else
    let l:lines = ['---', 'diary: ' . a:day, '---'] + l:lines
  endif
  call s:store(a:id, l:lines)
endfunction

function! the_note#diary() abort
  let l:today = strftime('%Y-%m-%d')
  let l:id = s:find_diary(l:today)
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
    call s:diary_mark(l:id, l:today)
  endif
  call s:open(l:id)
  " 本文との間に空行を1つ空けて入力する（生成領域の手前）
  call the_note#write_at_end()
endfunction

" 本文にリンクを入れる行（この行の下に入れる）。ふつうはカーソル行。
" カーソルが題・up・down の中なら、本文の終わり
function! s:link_anchor() abort
  let l:all = s:lines()
  let l:i = line('.') - 1
  let l:r = s:up_range(l:all)
  let l:d = s:down_start(l:all)
  let l:in_head = !empty(l:r) ? l:i <= l:r[1] : l:all[l:i] =~# '^#\( \|$\)' && l:i == match(l:all, '^#\( \|$\)')
  if !l:in_head && (l:d < 0 || l:i < l:d)
    " 印の見出し・その下の関係（group: など）の中なら、関係の後ろの空行の下（本文の最初）に入れる。
    " 関係の行のすぐ下に置くと、プログラムが書く関係の一部と見なされてしまう
    if s:mark_text(l:all[l:i]) !=# '' || s:in_meta(l:all, l:i)
      let l:h = l:i
      while l:h > 0 && s:mark_text(l:all[l:h]) ==# '' | let l:h -= 1 | endwhile
      let l:e = s:meta_end(l:all, l:h)
      if l:e + 1 >= len(l:all) || l:all[l:e + 1] !~# '^\s*$'
        call append(l:e + 1, '')
      endif
      return l:e + 2
    endif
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
  let l:d = s:down_start(s:lines())
  let l:n = l:d < 0 ? line('$') : l:d
  while l:n > 1 && getline(l:n) =~# '^\s*$'
    let l:n -= 1
  endwhile
  call cursor(l:n, 1)
endfunction

" カーソルの下のリンク（無ければその行の最初のリンク）を開く
function! the_note#follow() abort
  let l:line = s:gl('.')
  let l:col = s:to_full(get(s:props_by_line(bufnr('%'), line('.')), line('.'), []), s:lt(bufnr('%')), col('.') - 1)
  let l:first = ''
  let l:anchor = ''
  let l:name = ''
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0 | break | endif
    let l:ml = matchlist(l:m[0], s:link_pat)
    if l:first ==# '' | let [l:first, l:anchor, l:name] = [l:ml[2], l:ml[3], l:ml[1]] | endif
    if l:col >= l:m[1] && l:col < l:m[2]
      let [l:first, l:anchor, l:name] = [l:ml[2], l:ml[3], l:ml[1]]
      break
    endif
    let l:start = l:m[2]
  endwhile
  if l:first ==# ''
    execute "normal! \<CR>"
  elseif filereadable(s:path(l:first))
    let l:me = s:is_note(expand('%:p')) ? expand('%:t:r') : ''
    let l:sec = l:me ==# '' ? '' : s:my_anchor(s:lines(), line('.'))
    call s:open(l:first, '', 1)
    if l:me !=# l:first
      call s:land(l:me, l:sec, l:anchor, l:name, l:first)
    elseif l:anchor !=# ''
      call s:goto_mark(l:anchor)
    elseif l:name !=# '' && l:name !=# s:title(l:first)
      " 同じノートの中の [印](ID.md): その印へ
      call s:goto_mark(l:name)
    endif
  else
    echohl WarningMsg | echo 'ノートがありません: ' . l:first | echohl None
  endif
endfunction

" gu: 上（このノートの from:/up: の親）へ。複数あればポップで選ぶ（数字キー・↑↓/j/k・Enter・Esc）
function! the_note#go_up() abort
  let l:ids = filter(copy(s:ups_in(s:lines())), 'filereadable(s:path(v:val))')
  if empty(l:ids)
    echo '上のノートはありません'
    return
  endif
  if len(l:ids) == 1
    call s:open(l:ids[0], '', 1)
    return
  endif
  let s:up_ids = l:ids
  let l:items = map(copy(l:ids), {i, id -> (i < 9 ? (i + 1) . ' ' : '  ') . s:title(id)})
  call popup_menu(l:items, {'title': ' 上へ（数字・↑↓・Enter） ', 'callback': function('s:up_chosen'),
        \ 'filter': function('s:up_filter'), 'padding': [0, 1, 0, 1]})
endfunction

function! s:up_filter(win, key) abort
  if a:key =~# '^[1-9]$' && str2nr(a:key) <= len(s:up_ids)
    call popup_close(a:win, str2nr(a:key))
    return 1
  endif
  if a:key ==# 'j' | return popup_filter_menu(a:win, "\<Down>") | endif
  if a:key ==# 'k' | return popup_filter_menu(a:win, "\<Up>") | endif
  if a:key ==# 'q' | return popup_filter_menu(a:win, "\<Esc>") | endif
  return popup_filter_menu(a:win, a:key)
endfunction

function! s:up_chosen(win, result) abort
  if a:result > 0 && a:result <= len(s:up_ids)
    call s:open(s:up_ids[a:result - 1], '', 1)
  endif
endfunction

" ---------------------------------------------------------------- バックリンク

function! the_note#backlinks() abort
  let l:id = expand('%:t:r')
  let l:lines = s:lines()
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
  let l:m = matchlist(l:t, '^' . s:link_pat . '$')
  return empty(l:m) ? l:t : l:m[1]
endfunction

" 印へのリンクの # のあと。Markdown ビューアと同じ形（スラッグ: 小文字・記号なし・空白は -）
let s:mark_id_pat = '^\s*\(m-[0-9a-z]\+\)\(\*\=\)\%(\s\+\(.\{-}\)\)\=\s*$'

" 印の表示名（新しい形の ### m-… 名前 なら名前。古い形なら [] を除いた文字）
function! s:mark_disp(t) abort
  let l:m = matchlist(a:t, s:mark_id_pat)
  if !empty(l:m) | return l:m[3] !=# '' ? l:m[3] : l:m[1] | endif
  let l:l = matchlist(trim(a:t), '^' . s:link_pat . '$')
  return substitute(empty(l:l) ? a:t : l:l[1], '[][]', '', 'g')
endfunction

function! the_note#mark_disp(t) abort
  return s:mark_disp(a:t)
endfunction

function! s:anchor(text) abort
  let l:m = matchlist(a:text, s:mark_id_pat)
  if !empty(l:m) | return l:m[1] | endif
  let l:t = tolower(substitute(a:text, '%20', ' ', 'g'))
  let l:t = substitute(l:t, '[\x00-\x1f\x21-\x2c\x2e\x2f\x3a-\x40\x5b-\x5e\x60\x7b-\x7f'
        \ . '\u00a1-\u00a9\u00ab-\u00b4\u00b6-\u00b9\u00bb-\u00bf\u2000-\u206f'
        \ . '\u3000-\u3004\u3008-\u3020\u3030\u30fb\uff01-\uff0f\uff1a-\uff20'
        \ . '\uff3b-\uff40\uff5b-\uff65]', '', 'g')
  return substitute(l:t, ' ', '-', 'g')
endfunction

" くらべるとき用（古い形のリンク: 記号あり・%20 も同じ印を指す）
function! s:anchor_key(a) abort
  return s:anchor(a:a)
endfunction

function! s:goto_mark(anchor) abort
  let l:key = s:anchor_key(a:anchor)
  if s:fmt3() && l:key =~# '^[bm]-[0-9a-z]\+$'
    let l:n = search('^<a id="' . l:key . '"', 'nw')
    if l:n > 0
      call cursor(max([1, l:n - 1]), 1)
      normal! zz
      return 1
    endif
  endif
  for l:n in range(1, line('$'))
    let l:t = s:mark_text(s:gl(l:n))
    if l:t !=# '' && s:anchor_key(l:t) ==# l:key
      call cursor(l:n, 1)
      normal! zz
      return 1
    endif
  endfor
  " 名前のないブロック: 最初の行の文で指している
  for l:n in range(1, line('$'))
    let l:t = s:gl(l:n)
    if l:t =~# '\S' && s:anchor_key(s:plain_line(l:t)) ==# l:key
      call cursor(l:n, 1)
      normal! zz
      return 1
    endif
  endfor
  return 0
endfunction

" リンクを開いたとき、相手のページの「自分との関係の位置」へ（2026-12-14 の仕様）:
"   1 相手のページにある、自分へのリンク（自分の区切りを指すものを先に）
"   2 リンクが指している区切り（印）  3 指している文  4 どれも無ければ先頭
" 指している区切りがあるときは、その区切りの中にある自分へのリンクを 1 とする
function! s:my_anchor(lines, lnum) abort
  if s:fmt3()
    return the_note#py('_tn.block_info(_A(1), _A(2))["id"]', a:lines, a:lnum - 1)
  endif
  for l:j in range(a:lnum - 1, 0, -1)
    if a:lines[l:j] ==# '---' | break | endif
    let l:t = s:mark_text(a:lines[l:j])
    if l:t !=# '' && !s:in_meta(a:lines, l:j) | return s:anchor(l:t) | endif
  endfor
  return ''
endfunction

" k 行目（0 から）が題・印のすぐ下の関係のかたまりなら、その題・印の行（0 から）。違えば -1
function! s:rel_head(lines, k) abort
  let l:i = a:k
  while l:i >= 0 && a:lines[l:i] !~# '^\s*$'
    if l:i < a:k && (a:lines[l:i] =~# '^###\s\+\S' || a:lines[l:i] =~# '^# ') | return l:i | endif
    if a:lines[l:i] !~# s:meta_pat && a:lines[l:i] !~# '^\s*\[' | return -1 | endif
    let l:i -= 1
  endwhile
  " 題・印の無い所の関係のかたまり（up: などで始まる）
  return l:i + 1 < a:k && a:lines[l:i + 1] =~# s:meta_pat ? l:i + 1 : -1
endfunction

" 自分へのリンクの行。利用者が書いた所（本文）を先に、作られた関係の行（バックリンクなど）はあと
function! s:find_back(me, sec, lo, hi) abort
  let l:lines = s:lines()
  let l:pats = (a:sec !=# '' ? ['(' . a:me . '.md#' . a:sec . ')'] : []) + ['(' . a:me . '.md)', '(' . a:me . '.md#']
  for l:body in [1, 0]
    for l:p in l:pats
      for l:n in range(a:lo, a:hi)
        if stridx(s:gl(l:n), l:p) >= 0 && (!l:body || s:rel_head(l:lines, l:n - 1) < 0)
          return l:n
        endif
      endfor
    endfor
  endfor
  return 0
endfunction

function! s:section_end(lnum) abort
  let l:n = a:lnum + 1
  while l:n <= line('$') && s:gl(l:n) !=# '---' && s:mark_text(s:gl(l:n)) ==# ''
    let l:n += 1
  endwhile
  return l:n - 1
endfunction

" 見つけた行が印（題）のすぐ下の関係の行なら、その印（題）の行にする
function! s:owner(n) abort
  let l:h = s:rel_head(s:lines(), a:n - 1)
  return l:h >= 0 ? l:h + 1 : a:n
endfunction

function! s:land(me, sec, anchor, name, target) abort
  if s:fmt3()
    let l:k = the_note#py('_tn.land3(_A(1), _A(2), _A(3), _A(4), _A(5))', s:full_lines(bufnr('%')), a:me, a:sec,
          \ s:anchor_key(a:anchor), a:name ==# s:title(a:target) ? '' : a:name)
    call cursor(l:k < 0 ? s:yaml_len(s:lines()) + 1 : max([1, l:k - s:yoff() + 1]), 1)
    normal! zz
    return
  endif
  let l:top = s:yaml_len(s:lines()) + 1
  if a:anchor !=# '' && s:goto_mark(a:anchor)
    let l:at = s:find_back(a:me, a:sec, line('.'), s:section_end(line('.')))
    if l:at | call cursor(s:owner(l:at), 1) | endif
    return
  endif
  let l:at = a:me ==# '' ? 0 : s:find_back(a:me, a:sec, l:top, line('$'))
  if l:at | let l:at = s:owner(l:at) | endif
  if l:at
    call cursor(l:at, 1)
    normal! zz
    return
  endif
  if a:name !=# '' && a:name !=# s:title(a:target) && s:goto_mark(a:name)
    return
  endif
  call cursor(l:top, 1)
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
  call the_note#blocks('go')
endfunction

" ---------------------------------------------------------------- ブロック（gs / gl / gc / ga）
" 本文は --- で区切ったブロックの集まり。名前（### 語）はブロックの先頭にだけ付く（名前のないブロックもある）。
" gs / gl / gc は同じ一覧（ブロックごと・名前と本文2行）。Enter で 移動 / リンク / 分類。
" → でブロックの中に入り、選んだ行の上に --- を入れて分ける（← で戻る）。Ctrl+R で名前を付ける・変える。
" Tab で このノート → 全体 → グループ。gc は S-Tab で未分類だけ。

" バッファで隠している YAML の行数（ファイルの行 = バッファの行 + これ）
function! s:yoff() abort
  return s:yaml_len(getline(1, 30)) > 0 ? 0 : len(get(b:, 'the_note_yaml', []))
endfunction

" 名前を聞く。Esc なら v:none
function! s:ask_name(prompt, ...) abort
  " 試験: g:the_note_ask に答えを並べておく（v:none は Esc）
  if !empty(get(g:, 'the_note_ask', [])) | return remove(g:the_note_ask, 0) | endif
  call inputsave()
  let l:t = inputdialog(a:prompt, a:0 ? a:1 : '', "\x01")
  call inputrestore()
  redraw
  if l:t ==# "\x01" | return v:none | endif
  return trim(substitute(l:t, '[][]', '', 'g'))
endfunction

" 本文の始まり（題と、題の下の関係の行のあと。0 から）
function! s:body_start(lines) abort
  let l:r = s:up_range(a:lines)
  if !empty(l:r) | return l:r[1] + 1 | endif
  let l:t = match(a:lines, '^# ')
  return l:t >= 0 ? l:t + 1 : s:yaml_len(a:lines)
endfunction

" k（0 から）を含むブロック: [先頭, 名前の行（無ければ -1）, 最初の文の行（無ければ -1）]（どれも 0 から）
function! s:block_at(lines, k) abort
  let l:start = s:body_start(a:lines)
  let l:top = l:start
  for l:j in range(min([a:k, len(a:lines) - 1]), l:start, -1)
    if a:lines[l:j] ==# '---'
      let l:top = l:j + 1
      break
    endif
  endfor
  let l:d = s:down_start(a:lines)
  let l:end = l:d < 0 ? len(a:lines) : l:d
  let l:j = l:top
  while l:j < l:end && a:lines[l:j] =~# '^\s*$' | let l:j += 1 | endwhile
  let l:h = -1
  if l:j < l:end && s:mark_text(a:lines[l:j]) !=# ''
    let l:h = l:j
    let l:j = s:meta_end(a:lines, l:j) + 1
  endif
  while l:j < l:end && a:lines[l:j] !=# '---' && (a:lines[l:j] =~# '^\s*$' || a:lines[l:j] =~# '^# ')
    let l:j += 1
  endwhile
  return [l:top, l:h, l:j < l:end && a:lines[l:j] !=# '---' ? l:j : -1]
endfunction

" リンクの文字だけにした行（名前のないブロックを、最初の行で指すとき）
function! s:plain_line(line) abort
  return trim(substitute(substitute(a:line, s:link_pat, '\1', 'g'), '[][]', '', 'g'))
endfunction

" 名前を打たなかったときの名前: ブロックの最初の文（最初の行の「。」「！」「？」まで）
" ブロックの代表の行: k（0 から）から下へ、ブロックの終わり（--- か次の名前）まで、空行とリンクだけの行を飛ばした最初の文。
" 文が無ければ最初のリンクの表示名。ブロックの位置や本文は変えない（名前の初期値・表示のためだけ）
function! s:rep_line(lines, k) abort
  let l:first = ''
  let l:i = a:k
  while l:i < len(a:lines)
    let l:l = a:lines[l:i]
    if l:i > a:k && (l:l ==# '---' || l:l =~# '^###\s\+\S') | break | endif
    if l:l =~# '\S' && l:l !~# '^###\s'
      if !s:link_only(l:l) | return l:l | endif
      if l:first ==# '' | let l:first = matchlist(l:l, s:link_pat)[1] | endif
    endif
    let l:i += 1
  endwhile
  return l:first !=# '' ? l:first : get(a:lines, a:k, '')
endfunction

" バックリンクに出す、名前の無いブロックの代表の文（リンクは表示名だけ・長ければ切る）
function! s:rep_label(body, k) abort
  let l:t = substitute(s:rep_line(a:body, a:k), '!\[[^]]*\]([^)]*)', '', 'g')
  let l:t = substitute(l:t, '^\s*\(#\+\|>\|[-*+]\)\s\+', '', '')
  let l:t = trim(substitute(substitute(l:t, s:link_pat, '\1', 'g'), '[][]', '', 'g'))
  return strchars(l:t) > 60 ? strcharpart(l:t, 0, 60) . '…' : l:t
endfunction

function! s:link_only(line) abort
  return a:line =~# s:link_pat && substitute(substitute(a:line, s:link_pat, '', 'g'), '[[:space:]、，,・|/／*_>–—-]', '', 'g') ==# ''
endfunction

function! s:default_name(line) abort
  let l:t = substitute(a:line, s:link_pat, '\1', 'g')
  let l:t = trim(substitute(l:t, '[][#*`|]', '', 'g'))
  let l:t = substitute(l:t, '^\%([-+>]\|\d\+\.\)\s\+', '', '')
  let l:m = matchstr(l:t, '^.\{-}[。．！？!?]')
  return trim(l:m !=# '' ? substitute(l:m, '[。．]$', '', '') : l:t)
endfunction

" id のノートの flnum 行目（ファイルの行）の上に、ブロックの名前「### name」を付ける。付けた（またはもうあった）名前を返す
function! s:put_mark(id, flnum, name) abort
  let s:shift = {'at': 0, 'n': 0}
  if a:id ==# expand('%:t:r') | call s:go_plain() | endif
  if a:id ==# expand('%:t:r')
    let l:lines = s:lines()
    let l:k = a:flnum - s:yoff() - 1
  else
    let l:lines = s:read(a:id)
    let l:k = a:flnum - 1
  endif
  if l:k < 0 || l:k >= len(l:lines) || a:name ==# '' | return '' | endif
  if s:mark_text(l:lines[l:k]) !=# '' && !s:in_meta(l:lines, l:k)
    return s:mark_text(l:lines[l:k])
  endif
  if s:fmt2()
    " 新しい形: 名前ではなく ID の印（名前は本文から自動で付く。ga で自分で付けられる）
    let l:name = the_note#fmt#NewId(l:lines, a:id . a:flnum)
    let l:tmp = l:lines[: l:k - 1] + ['### ' . l:name, ''] + l:lines[l:k :]
    let l:auto = the_note#fmt#AutoName(l:tmp, l:k)
    let l:name .= l:auto !=# '' ? ' ' . l:auto : ''
  else
    let l:name = a:name
  endif
  let l:have = map(s:mark_texts(l:lines), 's:anchor_key(v:val)')
  let l:n = 2
  while index(l:have, s:anchor_key(l:name)) >= 0
    let l:name = a:name . ' ' . l:n
    let l:n += 1
  endwhile
  let l:new = (l:k > 0 && l:lines[l:k - 1] !~# '^\s*$' ? [''] : []) + ['### ' . l:name, '']
  if a:id ==# expand('%:t:r')
    let l:cur = line('.')
    call append(l:k, l:new)
    let s:shift = {'at': l:k + 1, 'n': len(l:new)}
    call cursor(l:cur >= l:k + 1 ? l:cur + len(l:new) : l:cur, col('.'))
    silent write
  else
    call s:store(a:id, l:lines[: l:k - 1] + l:new + l:lines[l:k :])
    call s:update(a:id)
  endif
  return l:name
endfunction

" 印の名前を変える（リンクの #印 と、同じ名前の表示名も）
function! s:rename_mark(id, flnum, to) abort
  if a:id ==# expand('%:t:r') | call s:go_plain() | endif
  if a:id ==# expand('%:t:r')
    let l:n = a:flnum - s:yoff()
    let l:from = s:mark_text(s:gl(l:n))
    if l:from ==# '' | return 0 | endif
    if index(map(s:mark_texts(s:lines()), 's:anchor_key(v:val)'), s:anchor_key(a:to)) >= 0 | return 0 | endif
    call setline(l:n, '### ' . a:to)
    silent write
    return 1
  endif
  let l:lines = s:read(a:id)
  let l:from = s:mark_text(get(l:lines, a:flnum - 1, ''))
  if l:from ==# '' | return 0 | endif
  if index(map(s:mark_texts(l:lines), 's:anchor_key(v:val)'), s:anchor_key(a:to)) >= 0 | return 0 | endif
  let l:lines[a:flnum - 1] = '### ' . a:to
  call map(l:lines, {_, v -> s:relink(v, a:id, l:from, a:to)})
  call s:store(a:id, l:lines)
  call s:relink_vault(a:id, l:from, a:to)
  return 1
endfunction

function! the_note#rename_mark(id, flnum, to) abort
  return s:rename_mark(a:id, a:flnum, a:to)
endfunction

" ブロック（代表の行 k: 名前の行か最初の文。ファイルの行）の名前。無ければ聞いて付ける（空なら最初の文）。
" ask が 1 なら、名前があっても聞いて変える。やめたら ''
function! s:block_name(id, k, ask) abort
  let l:lines = s:read(a:id)
  let l:line = get(l:lines, a:k - 1, '')
  let l:t = s:mark_text(l:line)
  if l:t !=# ''
    if !a:ask | return l:t | endif
    let l:to = s:ask_name('名前: ', l:t)
    if l:to is v:none || l:to ==# '' || l:to ==# l:t | return l:t | endif
    if !s:rename_mark(a:id, a:k, l:to)
      echohl WarningMsg | echo '名前を変えられませんでした（同じ名前のブロックがあるかもしれません）' | echohl None
      return l:t
    endif
    call s:auto_set(a:id, l:t, 0)
    return l:to
  endif
  let l:to = s:ask_new_name(s:auto_name(a:id, a:k))
  return l:to ==# '' ? '' : s:put_mark(a:id, a:k, l:to)
endfunction

" 名前のないブロック（最初の行 a:line）の名前を聞く。そのまま Enter なら最初の文。Esc なら ''
function! s:ask_new_name(def) abort
  let l:to = s:ask_name('名前（そのまま Enter で「' . a:def . '」）: ')
  if l:to is v:none | return '' | endif
  return l:to ==# '' ? a:def : l:to
endfunction

" 自動の名前: 本文の先頭から 40 文字（リンク・URL・画像・改行は数えない。最後の「。」「、」まで）。中身は bin/the-note-browse
function! s:auto_name(id, flnum) abort
  if a:id ==# expand('%:t:r') | silent! update | endif
  return trim(system('python3 -I ' . shellescape(s:root() . '/bin/the-note-browse') . ' autoname '
        \ . shellescape(s:dir()) . ' ' . a:id . ' ' . a:flnum))
endfunction

function! the_note#auto_name(id, flnum) abort
  return s:auto_name(a:id, a:flnum)
endfunction

" 自動で付けた名前の記録（.the-note/auto-names.json。{"ID#key": "名前"}）。AI があとで付け直してよい印。本文には書かない
function! s:auto_file() abort
  return s:dir() . '/.the-note/auto-names.json'
endfunction

function! s:auto_names() abort
  try
    let l:d = json_decode(join(readfile(s:auto_file()), ''))
    return type(l:d) == v:t_dict ? l:d : {}
  catch
    return {}
  endtry
endfunction

function! s:auto_set(id, name, on) abort
  let l:d = s:auto_names()
  let l:key = a:id . '#' . s:anchor_key(a:name)
  if a:on
    let l:d[l:key] = a:name
  elseif has_key(l:d, l:key)
    call remove(l:d, l:key)
  else
    return
  endif
  call mkdir(fnamemodify(s:auto_file(), ':h'), 'p')
  call writefile([json_encode(l:d)], s:auto_file())
endfunction

" ブロックを分ける: k 行目（ファイルの行）の上に --- を入れる。分けたあとのブロックの最初の行を返す（できなければ 0）
function! s:split_block(id, k) abort
  let l:lines = s:read(a:id)
  let l:i = a:k - 1
  if l:i <= 0 || l:i >= len(l:lines) || s:block_at(l:lines, l:i)[2] == l:i | return 0 | endif
  let l:j = l:i
  while l:j > 0 && l:lines[l:j - 1] =~# '^\s*$' | let l:j -= 1 | endwhile
  if l:j > 0 && l:lines[l:j - 1] ==# '---' | return 0 | endif
  let l:new = l:lines[: l:j - 1] + ['', '---', ''] + l:lines[l:i :]
  if a:id ==# expand('%:t:r')
    call s:set_buffer(bufnr('%'), l:new)
    silent write
  else
    call s:store(a:id, l:new)
  endif
  return l:j + 4
endfunction

function! s:mark_link(id, t) abort
  return '[' . s:mark_disp(a:t) . '](' . a:id . '.md#' . s:anchor(a:t) . ')'
endfunction

" gs / gl / gc: ブロックの一覧を開く。state は前の画面の続き、more は画面をまたいで覚えること
function! the_note#blocks(act, ...) abort
  call s:autosave()
  let l:ctx = {'act': a:act, 'buf': bufnr('%'), 'lnum': line('.'), 'flnum': line('.') + s:yoff(),
        \ 'self': s:is_note(expand('%:p')) ? expand('%:t:r') : ''}
  if a:0 && !empty(a:1)
    let l:ctx.state = a:1
  endif
  if a:0 > 1 | call extend(l:ctx, a:2) | endif
  call the_note#browse#start('blocks', s:dir(), '', 0, 0, l:ctx)
endfunction

" ga  カーソルのあるブロックに名前を付ける・変える（ブロックのどこからでも）
" 入力中 Ctrl+L: 押した行の下で分ける（空行・---・空行を入れ、--- の下の空行で書き始める）
" gx: 続く空行を1つにする（押したときだけ。保存では自動でやらない。コードの ``` の中は触らない）
function! the_note#squeeze_blanks() abort
  let l:fence = 0
  let l:del = []
  let l:prev_blank = 0
  for l:i in range(1, line('$'))
    let l:t = getline(l:i)
    if l:t =~# '^\s*```'
      let l:fence = !l:fence
    endif
    let l:blank = !l:fence && l:t =~# '^\s*$'
    if l:blank && l:prev_blank
      call add(l:del, l:i)
    endif
    let l:prev_blank = l:blank
  endfor
  if empty(l:del)
    echo '続く空行はありません'
    return
  endif
  let l:view = winsaveview()
  for l:i in reverse(l:del)
    silent execute l:i . 'delete _'
  endfor
  call winrestview(l:view)
  echo len(l:del) . ' 行の余分な空行を詰めました'
endfunction

function! the_note#divider() abort
  let l:n = line('.')
  let l:new = (getline(l:n) =~# '^\s*$' ? [] : ['']) + ['---']
  " すぐ下がもう空行なら、その空行を使う
  if l:n == line('$') || getline(l:n + 1) !~# '^\s*$'
    call add(l:new, '')
  endif
  call append(l:n, l:new)
  call cursor(l:n + len(l:new) + (l:new[-1] ==# '---' ? 1 : 0), 1)
  " ノーマルモードならノーマルのまま、入力中なら入力のまま
endfunction

" Ctrl+K: ブロックの中の区切り（「-」だけの行）。押した行の下に 空行・-・空行 を入れて、その下で書く
" （Markdown では、すぐ上が文だと「-」が見出しの下線になるので、空行を挟む）
function! the_note#subblock() abort
  let l:n = line('.')
  let l:new = (getline(l:n) =~# '^\s*$' ? [] : ['']) + ['-']
  if l:n == line('$') || getline(l:n + 1) !~# '^\s*$'
    call add(l:new, '')
  endif
  call append(l:n, l:new)
  call cursor(l:n + len(l:new) + (l:new[-1] ==# '-' ? 1 : 0), 1)
endfunction

" g-: ノートの最後（本文の終わり。down: の前）に --- を入れて、その下で書き始める
function! the_note#divider_end() abort
  let l:lines = s:lines()
  let l:d = s:down_start(l:lines)
  let l:end = l:d < 0 ? len(l:lines) : l:d
  let l:last = l:end
  while l:last > 1 && getline(l:last) =~# '^\s*$'
    let l:last -= 1
  endwhile
  if l:last < l:end
    silent execute (l:last + 1) . ',' . l:end . 'delete _'
  endif
  let l:new = (getline(l:last) ==# '---' ? [''] : ['', '---', '']) + ['']
  call append(l:last, l:new + (l:d < 0 ? [] : ['']))
  call cursor(l:last + len(l:new), 1)
  if mode() !~# '^[iR]' | startinsert | endif
endfunction

function! the_note#name_block() abort
  if !s:is_note(expand('%:p')) | return | endif
  if s:fmt2() | return s:name_mark2() | endif
  let l:id = expand('%:t:r')
  let l:lines = s:lines()
  let [l:top, l:h, l:first] = s:block_at(l:lines, line('.') - 1)
  let l:k = l:h >= 0 ? l:h : l:first
  " カーソルの上で一番近い印（ブロックの中の印も）。無ければブロックの名前
  for l:j in range(min([line('.') - 1, len(l:lines) - 1]), max([l:top, 0]), -1)
    if s:mark_text(l:lines[l:j]) !=# '' && !s:in_meta(l:lines, l:j)
      let l:k = l:j
      break
    endif
  endfor
  if l:k < 0
    echohl WarningMsg | echo 'このブロックには、まだ文がありません' | echohl None
    return
  endif
  let l:t = s:block_name(l:id, l:k + 1 + s:yoff(), 1)
  if l:t !=# '' | echo 'ブロックの名前: ' . l:t | endif
endfunction

" ga（新しい形）: カーソルの行か、その上で一番近い印の表示名を直す。印が無ければ何もしない（新しく作らない）。
" 今の名前が入った欄から。Enter で決める・Esc でやめる・Ctrl+U で全部消す。空で決めると自動の名前に戻る
function! s:name_mark2() abort
  let l:n = search('^###\s\+m-[0-9a-z]\+', 'bcnW')
  if l:n <= 0
    echohl WarningMsg | echo 'この上に印がありません' | echohl None
    return
  endif
  let l:m = matchlist(getline(l:n), '^###\s\+\(m-[0-9a-z]\+\)\(\*\=\)\%(\s\+\(.\{-}\)\)\=\s*$')
  let l:cur = l:m[3]
  let l:new = exists('g:the_note_ga_answer') ? g:the_note_ga_answer : inputdialog('印の名前（空で自動）: ', l:cur, "\x01")
  if l:new ==# "\x01" || l:new ==# l:cur
    redraw | echo ''
    return
  endif
  let l:view = winsaveview()
  let l:new = trim(l:new)
  if l:new ==# ''
    let l:line = '### ' . l:m[1]
  else
    let l:line = '### ' . l:m[1] . '* ' . l:new
  endif
  call setline(l:n, l:line)
  silent write
  call winrestview(l:view)
  redraw | echo ''
endfunction

function! the_note#name_mark2() abort
  return s:name_mark2()
endfunction

" 一覧で選んだあと
" gs / gl / gc 共通: 決めたあと一覧に戻って続けるか（一覧の Ctrl+T で切り替え。browse.json に覚えている）
function! s:cont() abort
  let l:f = empty($THE_NOTE_BROWSE_PREFS) ? expand('~/.local/state/the-note/browse.json') : $THE_NOTE_BROWSE_PREFS
  try
    let l:p = json_decode(join(readfile(l:f), ''))
    return get(l:p, 'cont', get(l:p, 'gc_cont', v:false)) ? 1 : 0
  catch
    return 0
  endtry
endfunction

function! s:blocks_done(ctx, rows) abort
  let s:shift = {'at': 0, 'n': 0}
  let l:res = get(get(a:ctx, 'state', {}), 'result', v:null)
  if type(l:res) == v:t_dict
    return s:apply_result(a:ctx, l:res)
  endif
  if empty(a:rows) | return | endif
  let [l:kind, l:id, l:k] = [a:rows[0][0], a:rows[0][1], str2nr(a:rows[0][2])]
  let l:act = a:ctx.act
  let l:st = extend(get(a:ctx, 'state', {}), {'focus_on': v:true})
  let l:more = {'visual': get(a:ctx, 'visual', 0)}
  " 名前は一覧の中で打ったもの（Ctrl+R、または名前の無いブロックで Enter）
  let l:nm = get(l:st, 'naming', v:null)
  let l:name = get(l:st, 'name', '')
  let l:st.naming = v:null
  let l:st.name = ''
  let l:auto = get(l:st, 'auto', 0)
  let l:jump = get(l:st, 'jump', v:null)
  let l:st.auto = 0
  let l:st.jump = v:null
  if type(l:nm) == v:t_dict && get(l:nm, 'via', '') ==# 'rename'
    " 名前を付ける・変える（ブロック・中の印・ライン・ブロックの中の行。名前の無い所なら、その行の上に印）
    let l:st.split = v:null
    if (l:kind ==# 'block' || l:kind ==# 'split') && bufnr('%') == a:ctx.buf && l:name !=# ''
      if l:nm.old !=# ''
        if !s:rename_mark(l:id, l:k, l:name)
          echohl WarningMsg | echo '名前を変えられませんでした（同じ名前のブロックがあるかもしれません）' | echohl None
        else
          call s:auto_set(l:id, l:nm.old, 0)
        endif
      else
        call s:put_mark(l:id, l:k, l:name)
      endif
      " 印の行は k か k+1（上に空行が入ったとき）。どちらでも、その印が選ばれる
      let l:st.focus = {'id': l:id, 'line': l:k + 1}
    endif
    call timer_start(10, {-> the_note#blocks(l:act, l:st, l:more)})
    return
  endif
  if l:kind ==# 'split'
    if bufnr('%') != a:ctx.buf || !get(l:st, 'do_split', 0) | return | endif
    let l:st.do_split = v:false
    let l:at = s:split_block(l:id, l:k)
    let l:st.split = v:null
    let l:st.focus = {'id': l:id, 'line': l:at > 0 ? l:at : l:k}
    call timer_start(10, {-> the_note#blocks(l:act, l:st, l:more)})
    return
  endif
  if l:act ==# 'go' || l:act ==# 'org'
    call s:open(l:id, '', l:kind ==# 'block')
    if l:kind ==# 'block'
      let l:to = type(l:jump) == v:t_dict && get(l:jump, 'id', '') ==# l:id ? l:jump.line : l:k
      call cursor(max([1, min([l:to - s:yoff(), line('$')])]), 1)
      normal! zz
    endif
    call s:again(l:act, l:st, l:more)
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  let l:sel = get(l:st, 'sel', [])
  if l:act ==# 'group' && !empty(l:sel)
    " Ctrl+A で選んだものを、まとめて1つのグループに入れる（名前はグループを選んでから付ける）
    let l:st.sel = []
    let l:st.focus = {'id': l:id, 'line': l:k}
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': a:ctx.buf, 'items': l:sel, 'then_blocks': l:st})
    return
  endif
  if l:kind ==# 'note'
    " ノートそのもの（ブロックに分けない）: gl はノートへのリンク、gc はグループに入れる（ノートの親にする）
    if l:act ==# 'link'
      if get(a:ctx, 'visual', 0)
        let l:line = s:gl(s:sel.lnum)
        call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
        silent write
      else
        call cursor(a:ctx.lnum, 1)
        call s:insert_lines([s:link(l:id)])
        silent! update
        call s:again(l:act, l:st, l:more)
      endif
    elseif l:act ==# 'group'
      let l:st.focus = {'id': l:id, 'line': 1}
      call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
            \ {'buf': a:ctx.buf, 'note_id': l:id, 'then_blocks': l:st})
    endif
    return
  endif
  if l:kind ==# 'group'
    " gl: グループそのものへのリンク
    if l:act !=# 'link' | return | endif
    if get(a:ctx, 'visual', 0)
      let l:line = s:gl(s:sel.lnum)
      call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
      silent write
    else
      call cursor(a:ctx.lnum, 1)
      call s:insert_lines([s:link(l:id)])
      silent! update
      call s:again(l:act, l:st, l:more)
    endif
    return
  endif
  call cursor(a:ctx.lnum, 1)
  if l:act ==# 'group'
    " 名前のないブロックは名前を聞くが、付けるのはグループを選んでから（途中でやめたら何も変えない）
    let l:line = get(s:read(l:id), l:k - 1, '')
    let l:t = s:mark_text(l:line)
    let l:new = l:t ==# ''
    if l:new | let l:t = l:name !=# '' ? l:name : s:ask_new_name(s:auto_name(l:id, l:k)) | endif
    if l:t ==# '' | return | endif
    let l:st.focus = {'id': l:id, 'line': l:k}
    call the_note#browse#start('groupadd', s:dir(), '*', 0, 0,
          \ {'buf': a:ctx.buf, 'mark_id': l:id, 'mark_text': l:t, 'mark_k': l:new ? l:k : 0, 'then_blocks': l:st})
    return
  endif
  if s:fmt3()
    return s:link_block3(a:ctx, l:id, l:k, l:act, l:st, l:more)
  endif
  let l:t = l:name !=# '' && s:mark_text(get(s:read(l:id), l:k - 1, '')) ==# ''
        \ ? s:put_mark(l:id, l:k, l:name) : s:block_name(l:id, l:k, 0)
  if l:t ==# '' | return | endif
  if l:auto && l:name !=# '' | call s:auto_set(l:id, l:t, 1) | endif
  if get(a:ctx, 'visual', 0)
    let l:ln = s:sel.lnum + (s:shift.n > 0 && s:shift.at <= s:sel.lnum ? s:shift.n : 0)
    let l:line = s:gl(l:ln)
    call setline(l:ln, strpart(l:line, 0, s:sel.start) . '[' . s:sel.text . '](' . l:id . '.md#' . s:anchor(l:t) . ')' . strpart(l:line, s:sel.end))
    silent write
  else
    call s:insert_lines([s:mark_link(l:id, l:t)])
    silent! update
    call s:again(l:act, l:st, l:more)
  endif
endfunction

" 形式 3: gs から相手のブロックへのリンク（l）か、今のブロックの from:（r。返信）を作る。
" 名前は相手のブロックの tag のタイトル（0 個は自動・1 個はそのまま・2 個以上だけ選ぶ）。印は作らない
function! s:link_block3(ctx, id, k, act, st, more) abort
  let l:reply = get(a:st, 'reply', 0)
  let a:st.reply = 0
  let l:lines = s:read(a:id)
  let l:t = the_note#blocks#link_title(l:lines, a:k - 1)
  if l:t is v:none || l:t ==# '' | return | endif
  let l:r = the_note#py('_tn.id_at(_A(1), _A(2), _A(3))', l:lines, a:k - 1, a:id)
  if l:r[0] !=# l:lines | call s:store(a:id, l:r[0]) | endif
  let l:link = '[' . l:t . '](' . a:id . '.md' . (l:r[1] !=# '' ? '#' . l:r[1] : '') . ')'
  if l:reply
    let l:full = s:full_lines(bufnr('%'))
    let l:new = the_note#py('_tn.add_from_at(_A(1), _A(2), _A(3))', l:full, a:ctx.lnum - 1 + s:yoff(), l:link)
    if type(l:new) != v:t_list
      echomsg 'the-note: 返信は区切り（--- か -）の中で使います'
      return
    endif
    let l:view = winsaveview()
    call s:set_buffer(bufnr('%'), l:new)
    call winrestview(l:view)
    silent write
    return
  endif
  if get(a:ctx, 'visual', 0)
    let l:line = s:gl(s:sel.lnum)
    call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start) . '[' . s:sel.text . '](' . a:id . '.md' . (l:r[1] !=# '' ? '#' . l:r[1] : '') . ')' . strpart(l:line, s:sel.end))
    silent write
  else
    call s:insert_lines([l:link])
    silent! update
    call s:again(a:act, a:st, a:more)
  endif
endfunction

" 一覧の m / a / d と、行き先で決めた分類（state.result）を実行する。実行の前に取り消し用の写しを取る（一覧の u）
"   op: classify（分類）/ move（from から外して group へ）/ add（group にも）/ remove（from から外す）
"   items: [[block|note|group, ID, 行]]。名前の無いブロックは names['ID:行']（無ければ最初の文）を名前にする
" 行 k（1 から）の文が want でなければ、近くで同じ文の行を探す（無ければ k のまま）
function! s:find_line(lines, k, want) abort
  if a:want ==# '' || get(a:lines, a:k - 1, '') ==# a:want | return a:k | endif
  for l:d in range(1, 40)
    for l:j in [a:k + l:d, a:k - l:d]
      if l:j >= 1 && get(a:lines, l:j - 1, v:null) ==# a:want | return l:j | endif
    endfor
  endfor
  return a:k
endfunction

function! s:apply_result(ctx, res) abort
  if has_key(a:res, 'tag')
    let l:token = the_note#tag#undo_snapshot()
    try
      return s:apply_result_inner(a:ctx, a:res)
    finally
      call the_note#tag#undo_seal(l:token)
    endtry
  endif
  call system('python3 -I ' . shellescape(s:root() . '/bin/the-note-browse') . ' undo-snap ' . shellescape(s:dir()))
  return s:apply_result_inner(a:ctx, a:res)
endfunction

function! s:apply_result_inner(ctx, res) abort
  let l:st = copy(get(a:ctx, 'state', {}))
  for l:k in ['result', 'pending', 'dest', 'naming', 'name', 'help']
    let l:st[l:k] = v:null
  endfor
  let l:st.sel = []
  let l:op = a:res.op
  let l:tagging = has_key(a:res, 'tag')
  let l:from = get(a:res, 'from', '')
  let l:gs = copy(get(a:res, 'groups', []))
  if get(a:res, 'group', '') !=# '' | call add(l:gs, a:res.group) | endif
  try
    if l:tagging
      let l:tag = a:res.tag
      let l:parent = l:tag.parent
      for l:title in l:tag.create
        let l:parent = s:create_tag_group(l:title, l:parent)
      endfor
      if !empty(l:tag.create) | call add(l:gs, l:parent) | endif
    endif
    if type(get(a:res, 'new', v:null)) == v:t_dict && !empty(a:res.new)
      call add(l:gs, s:create(a:res.new.name, a:res.new.parent ==# '' ? 'index' : a:res.new.parent, 1))
    endif
  catch
    echohl ErrorMsg | echo v:exception | echohl None
    return
  endtry
  call filter(l:gs, 'v:val !=# "" && v:val !=# "index" && s:is_group(v:val)')
  if l:op !=# 'remove' && empty(l:gs) | return | endif
  let l:g = get(l:gs, 0, '')
  let l:auto = get(a:res, 'auto', [])
  let l:keys = {}
  let l:done = {}
  let l:n = 0
  " 印を入れると、関係の行（backlinks: など）が上に足されて行がずれることがある。先に各行の文を覚えておき、近くの同じ文の行を使う
  let l:want = {}
  let l:scopes = l:tagging ? the_note#tag#scopes() : {}
  let l:previous = deepcopy(l:scopes)
  for l:it in a:res.items
    if index(['block', 'line'], l:it[0]) >= 0 && s:exists(l:it[1])
      let l:want[l:it[1] . ':' . l:it[2]] = get(s:read(l:it[1]), str2nr(l:it[2]) - 1, '')
    endif
  endfor
  for l:it in sort(copy(a:res.items), {x, y -> x[1] ==# y[1] ? y[2] - x[2] : (x[1] <# y[1] ? -1 : 1)})
    let [l:kind, l:id, l:k] = [l:it[0], l:it[1], str2nr(l:it[2])]
    if !s:exists(l:id) | continue | endif
    if index(['block', 'line'], l:kind) >= 0
      let l:k = s:find_line(s:read(l:id), l:k, get(l:want, l:id . ':' . l:it[2], ''))
      let l:line = get(s:read(l:id), l:k - 1, '')
      let l:t = s:mark_text(l:line)
      if l:t ==# ''
        if l:op ==# 'remove' | continue | endif
        let l:names = get(a:res, 'names', {})
        let l:name = get(l:names, l:id . ':' . l:it[2], get(l:names, l:id . ':' . l:k, ''))
        if l:name ==# '' | let l:name = s:auto_name(l:id, l:k) | endif
        let l:t = s:put_mark(l:id, l:k, l:name)
        if l:t ==# '' | continue | endif
        call s:auto_set(l:id, l:t, 1)
      endif
      if l:op ==# 'move' || l:op ==# 'remove'
        call s:unlist_mark(l:from, l:id, s:anchor_key(s:anchor(l:t)))
      endif
      if l:op !=# 'remove'
        for l:x in l:gs
          let l:added = s:list_mark(l:x, l:id, l:t)
          if l:tagging
            let l:key = l:id . '#' . s:anchor_key(l:t)
            call the_note#tag#scope(l:scopes, l:key, l:x, l:kind ==# 'line' ? l:it[3] : '', l:added)
          endif
        endfor
      endif
      let l:keys[l:id] = get(l:keys, l:id, []) + [s:anchor_key(l:t)]
      let l:done[l:id . '#' . s:anchor_key(l:t)] = l:op ==# 'remove' ? '' : join(map(copy(l:gs), 's:title(v:val)'), '・')
    else
      let l:first = 1
      for l:x in l:gs
        if l:kind ==# 'group' && (l:id ==# l:x || index(s:descendants(l:id), l:x) >= 0) | continue | endif
        call s:reparent(l:id, l:from, l:x, l:first ? l:op : 'add')
        let l:first = 0
      endfor
      if l:op ==# 'remove' | call s:reparent(l:id, l:from, '', 'remove') | endif
      let l:done[l:id] = l:op ==# 'remove' ? '' : join(map(copy(l:gs), 's:title(v:val)'), '・')
    endif
    let l:n += 1
  endfor
  for [l:id, l:ks] in items(l:keys)
    call s:update_marks(l:id, l:ks)
  endfor
  for l:x in uniq(sort(filter([l:from] + l:gs, 'v:val !=# "" && v:val !=# "index"')))
    call s:update(l:x)
  endfor
  if l:tagging && l:scopes !=# l:previous | call the_note#tag#save_scopes(l:scopes) | endif
  let l:verb = {'classify': 'に入れました', 'add': 'に追加しました', 'move': 'に移しました', 'remove': 'から外しました'}[l:op]
  echo l:n . ' 件を ' . (l:op ==# 'remove' ? s:title(l:from) : join(map(copy(l:gs), 's:title(v:val)'), '・')) . ' ' . l:verb . '（u で取り消し）'
  " 戻る所: m / a / d は元の画面、未分類から分類したら未分類へ（分類したものは閉じるまで「→ グループ」で残す）
  " gc の一覧から分類したら、続ける設定（t）なら一覧へ・そうでなければ閉じる
  let l:back = get(a:res, 'back', v:null)
  if has_key(a:ctx, 'after') | return l:g | endif
  if !get(a:res, 'stay', 0) && !s:cont() | return | endif
  if type(l:back) == v:t_dict
    call extend(l:st, filter(copy(l:back), 'v:key !=# "q"'))
    let l:st.query = get(l:back, 'q', '')
  endif
  if get(a:res, 'review', 0)
    let l:st.done = extend(get(l:st, 'done', {}), filter(l:done, 'v:val !=# ""'))
  endif
  let l:st.focus_on = v:true
  call timer_start(10, {-> the_note#blocks(a:ctx.act, l:st, {'visual': get(a:ctx, 'visual', 0)})})
endfunction

" ノート・グループの親を変える: move は from を to に、add は to を足す、remove は from を外す。
" グループが親を失ったら index の直下へ
function! s:reparent(id, from, to, op) abort
  let l:nl = s:read(a:id)
  let l:ups = s:ups_in(l:nl)
  let l:new = copy(l:ups)
  if a:op ==# 'move' || a:op ==# 'remove'
    call filter(l:new, 'v:val !=# a:from')
  endif
  if a:op !=# 'remove' && index(l:new, a:to) < 0
    call add(l:new, a:to)
  endif
  if empty(l:new) && s:is_group(a:id) | let l:new = ['index'] | endif
  if l:new ==# l:ups | return | endif
  call s:store(a:id, s:with_ups(l:nl, l:new))
  for l:u in uniq(sort(l:ups + l:new)) | call s:update(l:u) | endfor
endfunction

" グループの中の全部のグループ（子・孫…）
function! s:descendants(id) abort
  let l:out = []
  let l:todo = [a:id]
  while !empty(l:todo)
    let l:c = remove(l:todo, 0)
    for l:x in s:grep('(' . l:c . '.md)', 0)
      if index(l:out, l:x) < 0 && l:x !=# a:id && s:is_group(l:x) && index(s:ups_in(s:read(l:x)), l:c) >= 0
        call add(l:out, l:x)
        call add(l:todo, l:x)
      endif
    endfor
  endwhile
  return l:out
endfunction

" 「続けて」なら、同じ一覧をもう一度開く（選んだ文字をリンクにしたときは続けない）
function! s:again(act, st, more) abort
  if !s:cont() || get(a:more, 'visual', 0) | return | endif
  call timer_start(10, {-> the_note#blocks(a:act, a:st, a:more)})
endfunction

" （旧 gk）このノートの印へのリンクを入れる（このノートの印だけの一覧）
function! the_note#link_here() abort
  silent! update
  call the_note#browse#start('link', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'lnum': line('.'), 'only_marks': 1})
endfunction

function! s:row_link(row, ...) abort
  let [l:kind, l:id, l:lnum] = a:row
  if l:kind ==# 'mark'
    let l:t = s:mark_text(get(s:read(l:id), l:lnum - 1, ''))
    if l:t !=# ''
      return '[' . (a:0 ? a:1 : s:mark_disp(l:t)) . '](' . l:id . '.md#' . s:anchor(l:t) . ')'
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
  if a:ctx.purpose ==# 'blocks'
    call s:blocks_done(a:ctx, l:rows)
    return
  endif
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
    elseif l:rows[0][0] ==# 'new'
      " 「＋ 新しいグループ」の行。今見ている階層（行の ID）の下に作る
      let l:g = s:create(l:q, l:rows[0][1], 1)
    else
      let l:g = l:rows[0][1]
    endif
    let l:move = get(a:ctx, 'move', 0)
    if has_key(a:ctx, 'items')
      if s:is_group(l:g) && l:g !=# 'index'
        let l:n = s:items_to_group(l:g, a:ctx.items, l:move)
        echo l:n . ' 件を ' . s:title(l:g) . ' に' . (l:move ? '移しました' : '入れました')
      endif
      if has_key(a:ctx, 'then_blocks') && s:cont()
        call timer_start(10, {-> the_note#blocks('group', a:ctx.then_blocks)})
      endif
      return
    endif
    if has_key(a:ctx, 'note_id')
      " gc: ノートをまるごとグループに入れる（グループをノートの親にする）
      if s:is_group(l:g) && l:g !=# 'index'
        call s:note_to_group(l:g, a:ctx.note_id, l:move)
        echo '「' . s:title(a:ctx.note_id) . '」を ' . s:title(l:g) . ' に' . (l:move ? '移しました' : '入れました')
      endif
      if has_key(a:ctx, 'then_blocks') && s:cont()
        call timer_start(10, {-> the_note#blocks('group', a:ctx.then_blocks)})
      endif
      return
    endif
    if get(a:ctx, 'mark_k', 0) > 0 && s:is_group(l:g) && l:g !=# 'index'
      " gc: 選んだので、ここで名前を付ける
      let a:ctx.mark_text = s:put_mark(a:ctx.mark_id, a:ctx.mark_k, a:ctx.mark_text)
      if a:ctx.mark_text ==# '' | return | endif
    endif
    if s:is_group(l:g) && l:g !=# 'index' && l:move
      call s:unlist_others(l:g, a:ctx.mark_id, a:ctx.mark_text)
    endif
    if s:is_group(l:g) && l:g !=# 'index' && the_note#add_mark_to_group(l:g, a:ctx.mark_id, a:ctx.mark_text)
      echo '「' . a:ctx.mark_text . '」を ' . s:title(l:g) . ' に' . (l:move ? '移しました' : '載せました')
    elseif s:is_group(l:g) && l:g !=# 'index' && l:move
      call s:update_marks(a:ctx.mark_id, [s:anchor_key(a:ctx.mark_text)])
    endif
    if has_key(a:ctx, 'then_blocks') && s:cont()
      " gc: 一覧に戻って続けて分類する（一覧の Ctrl+T で「1回でやめる」にできる）
      call timer_start(10, {-> the_note#blocks('group', a:ctx.then_blocks)})
    endif
    return
  endif
  if a:ctx.purpose ==# 'open'
    if empty(l:rows) | return | endif
    let [l:kind, l:id, l:lnum] = l:rows[0]
    call s:open(l:id, '', l:kind ==# 'mark' || l:kind ==# 'line')
    if l:kind ==# 'mark'
      call s:goto_mark(s:mark_text(get(s:read(l:id), str2nr(l:lnum) - 1, '')))
    elseif l:kind ==# 'line'
      call cursor(min([str2nr(l:lnum), line('$')]), 1)
      normal! zz
    endif
    return
  endif
  if bufnr('%') != a:ctx.buf | return | endif
  if a:ctx.purpose ==# 'visual'
    if empty(l:rows)
      if l:q ==# '' || !(a:0 ? a:1 : s:ask_create(l:q)) | return | endif
      call the_note#link_selection_apply('+', l:q, 'd')
    elseif l:rows[0][0] ==# 'mark'
      let l:line = s:gl(s:sel.lnum)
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
    call s:insert_lines(map(copy(l:rows), 's:row_link(v:val)'))
    return
  endif
  call s:place(map(copy(l:rows), 'v:val[1]'), 'h')
endfunction

" 印の行（無ければカーソルより上で一番近い印）。[行, 印の文字]
function! s:mark_here() abort
  let l:d = s:down_start(s:lines())
  for l:n in range(min([line('.'), l:d < 0 ? line('$') : l:d]), 1, -1)
    let l:t = s:mark_text(s:gl(l:n))
    if l:t !=# '' | return [l:n, l:t] | endif
  endfor
  return [0, '']
endfunction

" 印をグループに載せる（グループの down の、ノートのかたまりの先頭に [印](ID.md#印)）
" ---- GUI（裏で動く vim）から呼ぶ入口。結果は g:the_note_result に置く（GUI がファイルと一緒に受け取る）
function! the_note#put_mark_at(id, flnum, name) abort
  let g:the_note_result = s:put_mark(a:id, a:flnum, a:name)
endfunction

function! the_note#create_child(title, parent) abort
  let g:the_note_result = s:create(a:title, a:parent)
endfunction

function! the_note#items_into_group(g, items, move) abort
  let g:the_note_result = s:items_to_group(a:g, a:items, a:move)
endfunction

" ノートをグループに入れる（グループをノートの親にする）。move なら、ほかのグループの親は外す
function! s:note_to_group(g, id, move) abort
  let l:nl = s:read(a:id)
  let l:ups = s:ups_in(l:nl)
  let l:drop = a:move ? filter(copy(l:ups), {_, u -> u !=# a:g && s:is_group(u)}) : []
  if index(l:ups, a:g) >= 0 && empty(l:drop) | return | endif
  let l:new = filter(copy(l:ups), {_, u -> index(l:drop, u) < 0})
  if index(l:new, a:g) < 0 | call add(l:new, a:g) | endif
  call s:store(a:id, s:with_ups(l:nl, l:new))
  for l:u in [a:g] + l:drop | call s:update(l:u) | endfor
endfunction

" 印を、g 以外のグループから外す（gc の「元のグループから抜く」）
function! s:unlist_others(g, id, text) abort
  let l:key = s:anchor_key(s:anchor(a:text))
  for l:t in s:grep('(' . a:id . '.md#', 0)
    if l:t !=# a:g && l:t !=# a:id && s:is_group(l:t)
      call s:unlist_mark(l:t, a:id, l:key)
    endif
  endfor
endfunction

" Ctrl+A で選んだもの（[種類, ID, 行]）をまとめてグループへ。名前の無いブロックは最初の文を名前にする。
" 同じノートの中は下から（名前の行を足すと、上の行の番号は変わらない）
function! s:items_to_group(g, items, move) abort
  let l:done = 0
  let l:keys = {}
  for l:it in sort(copy(a:items), {x, y -> x[1] ==# y[1] ? y[2] - x[2] : (x[1] <# y[1] ? -1 : 1)})
    let [l:kind, l:id, l:k] = [l:it[0], l:it[1], str2nr(l:it[2])]
    if !s:exists(l:id) | continue | endif
    if l:kind ==# 'note'
      call s:note_to_group(a:g, l:id, a:move)
      let l:done += 1
      continue
    endif
    let l:line = get(s:read(l:id), l:k - 1, '')
    let l:t = s:mark_text(l:line)
    if l:t ==# ''
      let l:t = s:put_mark(l:id, l:k, s:default_name(s:rep_line(s:read(l:id), l:k - 1)))
      if l:t ==# '' | continue | endif
    endif
    if a:move | call s:unlist_others(a:g, l:id, l:t) | endif
    if s:list_mark(a:g, l:id, l:t) || a:move | let l:done += 1 | endif
    let l:keys[l:id] = get(l:keys, l:id, []) + [s:anchor_key(l:t)]
  endfor
  for [l:id, l:ks] in items(l:keys)
    if s:exists(l:id) | call s:update_marks(l:id, l:ks) | endif
  endfor
  for l:id in uniq(sort(map(filter(copy(a:items), 'v:val[0] ==# "note"'), 'v:val[1]')))
    if s:exists(l:id) | call s:update(l:id) | endif
  endfor
  return l:done
endfunction

function! the_note#add_mark_to_group(group, id, text) abort
  let l:r = s:list_mark(a:group, a:id, a:text)
  if l:r | call s:update_marks(a:id, [s:anchor_key(a:text)]) | endif
  return l:r
endfunction

function! s:list_mark(group, id, text) abort
  if trim(a:text) ==# '' | return 0 | endif
  let l:line = '[' . s:mark_disp(a:text) . '](' . a:id . '.md#' . s:anchor(a:text) . ')'
  let l:lines = s:read(a:group)
  if index(map(copy(l:lines), 's:anchor_key(substitute(v:val, s:task_box, "", ""))'), s:anchor_key(l:line)) >= 0 | return 0 | endif
  let l:tidy = s:down_list(l:lines)
  while !empty(l:tidy) && l:tidy[-1] =~# '^\s*$' | call remove(l:tidy, -1) | endwhile
  call s:place_new(l:tidy, a:id, l:line)
  let l:d = s:down_start(l:lines)
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$' | call remove(l:base, -1) | endwhile
  call s:store(a:group, l:base + [''] + s:down_out(l:tidy, s:markdown_tasks(l:lines)) + [''])
  return 1
endfunction


let s:root_dir = expand('<sfile>:p:h:h')
function! s:root() abort
  return s:root_dir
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

" 選んだ範囲（1行の中だけ）を s:sel に覚える。使えなければ 0
function! s:capture_sel() abort
  let [l:l1, l:c1] = getpos("'<")[1:2]
  let [l:l2, l:c2] = getpos("'>")[1:2]
  if l:l1 != l:l2
    echohl WarningMsg | echo '1行の中だけ選んでください' | echohl None
    return 0
  endif
  let l:line = getline(l:l1)
  let l:end = l:c2 - 1 + len(matchstr(l:line[l:c2 - 1 :], '.'))
  " 位置は元の形（リンク先を戻した行）で覚える
  let l:ps = get(s:props_by_line(bufnr('%'), l:l1), l:l1, [])
  let l:lt = s:lt(bufnr('%'))
  let s:sel = {'buf': bufnr('%'), 'lnum': l:l1, 'start': s:to_full(l:ps, l:lt, l:c1 - 1), 'end': s:to_full(l:ps, l:lt, l:end),
        \ 'text': l:line[l:c1 - 1 : l:end - 1]}
  return trim(s:sel.text) !=# ''
endfunction

" 範囲選択を、コピー（dd・yy・クリップボード）しておいたリンクにする。表示名は選んだ文字、行き先（#印も）はコピーしたリンク
function! the_note#link_from_register() abort
  if !s:capture_sel() | return | endif
  let l:re = '^\[[^\]]*\](\(\(\d\{14}\|index\)\.md\(#[^)]*\)\?\))$'
  let l:found = ''
  for l:src in get(g:, 'the_note_no_clipboard', 0) ? ['"'] : ['"', '+']
    let l:t = l:src ==# '+' && executable('wl-paste') ? system('wl-paste --no-newline 2>/dev/null') : getreg(l:src)
    let l:t = trim(substitute(l:t, '\n\+$', '', ''))
    if l:t =~# l:re
      let l:found = l:t
      break
    endif
  endfor
  if l:found ==# ''
    echohl WarningMsg | echo 'コピーしたリンクがありません（dd・yy・クリップボードに、リンク1つだけの行を入れてください）' | echohl None
    return
  endif
  let l:target = matchlist(l:found, l:re)[1]
  let l:line = s:gl(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:target . ')' . strpart(l:line, s:sel.end))
  silent write
  echo 'リンクにしました: ' . l:target
endfunction

function! the_note#link_selection(...) abort
  if !s:capture_sel() | return | endif
  if !a:0
    " gl（選択中）: ブロックを選んで、選んだ文字をそこへのリンクにする
    call the_note#blocks('link', {}, {'visual': 1})
    return
  endif
  if a:0 && a:1
    silent! update
    call the_note#browse#start('visual', s:dir(), s:here(), 1, 0, {'buf': bufnr('%'), 'query': '', 'only_marks': 1})
    return
  endif
  call the_note#browse#start('visual', s:dir(), '*', 2, 0,
        \ {'buf': bufnr('%'), 'query': '', 'self': s:here()})
endfunction

function! s:link_selection_done(id) abort
  if bufnr('%') != s:sel.buf | return | endif
  let l:new = a:id ==# '+'
  let l:rel = l:new ? 'd' : 'o'
  call the_note#link_selection_apply(a:id, l:new ? trim(s:pk.query) : '', l:rel)
endfunction

" 試験からも呼べるように分けてある。id が '+' なら title で作る
function! the_note#link_selection_apply(id, title, rel) abort
  let l:self = expand('%:t:r')
  " 子を作ると、このノートの上にバックリンクの行が増える。そのぶん選んだ行をずらす
  let l:n0 = line('$')
  if a:id ==# '+'
    let l:id = s:create(a:title, a:rel ==# 'd' ? l:self : '')
  else
    let l:id = a:id
    if a:rel ==# 'd' | call s:relate(l:id, 'd') | endif
  endif
  let s:sel.lnum += line('$') - l:n0
  let l:line = s:gl(s:sel.lnum)
  call setline(s:sel.lnum, strpart(l:line, 0, s:sel.start)
        \ . '[' . s:sel.text . '](' . l:id . '.md)' . strpart(l:line, s:sel.end))
  if a:rel ==# 'u' | call s:relate(l:id, 'u') | endif
  silent write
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
    let l:want = winsaveview().curswant
    call s:set_buffer(bufnr('%'), s:add_ups(s:lines(), [a:id]))
    call winrestview({'curswant': l:want})
  endif
endfunction

function! s:place(ids, where) abort
  let l:ids = filter(copy(a:ids), 'v:val !=# expand("%:t:r")')
  if empty(l:ids) | return | endif
  call s:insert_lines(map(copy(l:ids), 's:link(v:val)'))
endfunction

" リンクの行をカーソルの直下に入れる。カーソルの行が空行なら、その行に入れる（空行を増やさない）。
" 入れたあとは、入れた最後の行にカーソルを置く
" n 行目（1 から）が印の行か、印の下の関係の中か
function! s:after_mark(all, n) abort
  return a:n >= 1 && a:n <= len(a:all) && a:all[a:n - 1] !~# '^\s*$' && (s:mark_text(a:all[a:n - 1]) !=# '' || s:in_meta(a:all, a:n - 1))
endfunction

function! s:insert_lines(texts) abort
  if empty(a:texts) | return | endif
  let l:cur = line('.')
  let l:at = s:link_anchor()
  " 印（### 語）やその下の関係のすぐ下に、空行なしでリンクを置くと、印の関係（from: など）と見なされる。
  " そこでは空行を1つ挟む
  let l:all = s:lines()
  if l:at == l:cur && getline(l:cur) =~# '^\s*$' && s:after_mark(l:all, l:cur - 1)
    call append(l:cur, a:texts)
    call cursor(l:cur + len(a:texts), 1)
  elseif l:at != l:cur && s:after_mark(l:all, l:at)
    call append(l:at, [''] + a:texts)
    call cursor(l:at + 1 + len(a:texts), 1)
  elseif l:at == l:cur && getline(l:cur) =~# '^\s*$'
    call setline(l:cur, a:texts[0])
    call append(l:cur, a:texts[1 :])
    call cursor(l:cur + len(a:texts) - 1, 1)
  else
    call append(l:at, a:texts)
    call cursor(l:at + len(a:texts), 1)
  endif
endfunction

" up: にリンクを足した中身を返す（すでにあるものは足さない。up: が無ければ題の下に作る）
" 今のノート全体を group に所属させる（題の下の tag:）
function! s:add_up_here(group) abort
  let l:full = s:full_lines(bufnr('%'))
  let l:new = s:add_ups(l:full, [a:group])
  if l:new ==# l:full
    echomsg 'the-note: もうそのグループに入っています'
    return
  endif
  let l:view = winsaveview()
  call s:set_buffer(bufnr('%'), l:new)
  call winrestview(l:view)
  silent update
endfunction

function! s:add_ups(lines, ids) abort
  let l:have = s:ups_in(a:lines)
  let l:add = filter(copy(a:ids), 'index(l:have, v:val) < 0')
  if empty(l:add) | return copy(a:lines) | endif
  return s:with_ups(a:lines, l:have + l:add)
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
  let l:lines = s:lines()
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
    for [l:t, l:k, l:sec] in s:sec_links(l:lines[l:id])
      if l:t !=# l:id && l:k ==# ''
        let l:ent = l:id . (l:sec !=# '' ? '#' . l:sec : '')
        if index(get(l:backs, l:t, []), l:ent) < 0 | let l:backs[l:t] = add(get(l:backs, l:t, []), l:ent) | endif
      endif
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:kids = filter(reverse(sort(get(l:children, l:id, []))), 's:plain_child(l:lines[v:val], l:id)')
    let l:bk = match(l:old[: 20], '^diary:') >= 0 ? [] : reverse(sort(get(l:backs, l:id, [])))
    let l:new = s:render(l:old, l:kids, l:bk, s:mark_rel(l:id))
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
  " 入力中の最後の空行は、保存の整形で消えて、続きの文字が前の行に付いてしまう。書き出すまで待つ
  if mode(1) =~# '^[iR]' && line('.') == line('$') && getline('.') =~# '^\s*$'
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
highlight default link TheNoteFile TheNoteLink
highlight default link TheNoteImage TheNoteLink
highlight default TheNoteURL ctermfg=75 cterm=NONE guifg=#5fafff gui=NONE
highlight default TheNoteMark ctermfg=214 cterm=bold guifg=#ffaf00 gui=bold
highlight default TheNoteMarkName ctermbg=235 guibg=#2e2626
" 区切り: --- 大区切り・- 小区切り（文字のまま。色だけ別。2026-12-14）
highlight default TheNoteDivBig ctermfg=74 guifg=#5f9fcf
highlight default TheNoteDivSmall ctermfg=71 guifg=#4caf50
highlight default link TheNoteSubBlock TheNoteDivSmall

" 前は「-」の右に緑の線を出していた（2026-12-14 の仕様で、飾りは付けない）
function! the_note#sublines() abort
  if has('textprop') && !empty(prop_type_get('TheNoteSubLine'))
    call prop_remove({'type': 'TheNoteSubLine', 'all': 1})
  endif
endfunction
highlight Conceal ctermfg=167 ctermbg=NONE guifg=#DC3838 guibg=NONE

" 画面のアイコン（Nerd Font の記号。代わりの文字は使わない）
let s:icon = {'tag': "\uf02b", 'from': "\uf062", 'folder': "\uf07b", 'folder_open': "\uf07c",
      \ 'parent': "\uf148", 'back': "\uf112"}

" リンクは [題](ID.md) の「題」だけを青く見せる。インサートモードのときだけ、カーソルの行を全部見せる
function! the_note#syntax(...) abort
  " a:1 が 1 なら、ノートのファイルでなくても（go の未分類・スレッドの画面）
  if !(a:0 && a:1) && !s:is_note(expand('%:p')) | return | endif
  for l:g in ['TheNoteLink', 'TheNoteLinkOpen', 'TheNoteLinkTail', 'TheNoteURL', 'TheNoteFile', 'TheNoteFileTail', 'TheNoteImage']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  execute 'syntax match TheNoteLink /\[[^\]]*\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/'
        \ . ' contains=TheNoteLinkOpen,TheNoteLinkTail containedin=ALL'
  syntax match TheNoteLinkOpen /\[/ contained conceal
  execute 'syntax match TheNoteLinkTail /\](' . s:id_pat . '\.md\%(#[^)]*\)\=)/ contained conceal'
  " 取り込んだファイルのリンク [名前.html](attachments/…): 名前の _ や * を Markdown の強調と見なさない
  syntax match TheNoteFile /!\@<!\[[^\]]*\](attachments\/[^)]*)/ contains=TheNoteLinkOpen,TheNoteFileTail containedin=ALL
  syntax match TheNoteImage /!\[[^\]]*\](attachments\/[^)]*)\|<img\s[^>]*>/ containedin=ALL
  syntax match TheNoteFileTail /\](attachments\/[^)]*)/ contained conceal
  " ブロックの中の区切り（「-」だけの行）は緑の線
  for l:g in ['TheNoteSubBlock', 'TheNoteDivBig', 'TheNoteDivSmall', 'TheNoteTagKey', 'TheNoteFromKey']
    if hlexists(l:g) | silent! execute 'syntax clear' l:g | endif
  endfor
  syntax match TheNoteDivBig /^---$/
  syntax match TheNoteDivSmall /^-$/
  " tag: と from: の文字だけをアイコンに（リンク・表示名は隠さない）。アイコンは Nerd Font（タグの形・上向きの矢印）だけ
  execute 'syntax match TheNoteTagKey /^tag:\ze\%(\s\|$\)/ conceal cchar=' . s:icon.tag
  execute 'syntax match TheNoteFromKey /^from:\ze\%(\s\|$\)/ conceal cchar=' . s:icon.from
  " ブロックの ID の行（区切りのすぐ下の <a id="…"></a>）は見せない
  if hlexists('TheNoteBid') | silent! syntax clear TheNoteBid | endif
  syntax match TheNoteBid /^<a id="[bm]-[0-9a-z]\+"\%( data-name="manual"\)\=><\/a>\s*$/ conceal
  call the_note#sublines()
  if hlexists('TheNoteMark') | silent! syntax clear TheNoteMark | endif
  syntax match TheNoteMark /^###\s\+\S.*$/ contains=TheNoteLink,TheNoteURL
  if s:fmt2()
    syntax match TheNoteMarkName /^###\s\+m-[0-9a-z]\+.*$/ contains=TheNoteBook
    syntax match TheNoteBook /^###\s\+m-[0-9a-z]\+\*\=\s\=/ contained conceal
    for [l:name, l:icon] in [['up', s:icon.tag], ['group', s:icon.folder], ['parent', s:icon.parent], ['refparent', s:icon.parent],
          \ ['refgroup', s:icon.folder_open], ['backlinks', s:icon.back], ['context', s:icon.from]]
      execute 'syntax match TheNoteRel_' . l:name . ' /^' . l:name . ':$/ conceal cchar=' . l:icon
    endfor
  endif
  syntax match TheNoteURL /https\?:\/\/[^[:space:]<>()"']\+/ containedin=ALL contains=NONE
  " 色づけの状態を、見ている位置から途中で数え始めずに、いつもファイルの頭から数える
  " （途中から数えると、``` や ` の対応を取り違えて、そこから先の見出しの色が消えることがある。数えるのは 0.03 秒ほど）
  syntax sync fromstart
  setlocal conceallevel=2 concealcursor=nvc
endfunction

augroup the_note_syntax
  autocmd!
  autocmd FileType,Syntax * call the_note#syntax()
  autocmd BufWinEnter *.md if s:is_note(expand('%:p')) | setlocal conceallevel=2 concealcursor=nvc | endif
augroup END

" ---------------------------------------------------------------- \a 未所属（up の無いノート）

" ---------------------------------------------------------------- gs 本文の全文検索

" ---------------------------------------------------------------- gw 本文の一番下から書く

function! the_note#write_at_end() abort
  let l:lines = s:lines()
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

" ---------------------------------------------------------------- \v \V PC のクリップボードを貼る

function! s:paste_image() abort
  " クリップボードが画像なら、vault の attachments/ に保存してリンクを返す（無ければ ''）
  let l:type = ''
  if executable('wl-paste')
    let l:types = systemlist('wl-paste --list-types 2>/dev/null')
    let l:hit = filter(copy(l:types), 'v:val =~# "^image/"')
    let l:type = empty(l:hit) ? '' : l:hit[0]
    let l:cmd = 'wl-paste --type ' . shellescape(l:type) . ' 2>/dev/null'
  elseif executable('xclip')
    let l:types = systemlist('xclip -selection clipboard -t TARGETS -o 2>/dev/null')
    let l:hit = filter(copy(l:types), 'v:val =~# "^image/"')
    let l:type = empty(l:hit) ? '' : l:hit[0]
    let l:cmd = 'xclip -selection clipboard -t ' . shellescape(l:type) . ' -o 2>/dev/null'
  endif
  if l:type ==# ''
    return ''
  endif
  let l:ext = substitute(substitute(l:type, '^image/', '', ''), '[^a-z0-9].*', '', '')
  let l:ext = l:ext ==# 'jpeg' ? 'jpg' : (l:ext ==# '' ? 'png' : l:ext)
  let l:dir = s:dir() . '/attachments'
  call mkdir(l:dir, 'p')
  let l:name = strftime('%Y%m%d%H%M%S') . '.' . l:ext
  call system(l:cmd . ' > ' . shellescape(l:dir . '/' . l:name))
  if v:shell_error || getfsize(l:dir . '/' . l:name) <= 0
    call delete(l:dir . '/' . l:name)
    return ''
  endif
  return s:img_tag('attachments/' . l:name)
endfunction

" 画像は HTML の <img> で、幅を 50% にして書く
function! s:img_tag(path) abort
  return '<img src="' . a:path . '" width="50%">'
endfunction

let s:img_ext = '\.\%(png\|jpe\=g\|gif\|webp\|bmp\|svg\|heic\|avif\)'

" クリップボードに画像そのものが無いとき: ブラウザの「画像をコピー」が HTML の <img> や画像の URL だけを
" 渡すことがある。その画像をネットから落として attachments/ に保存し、<img> を返す（無ければ ''）
function! s:paste_image_url() abort
  if !executable('curl') || !executable('wl-paste') | return '' | endif
  let l:types = systemlist('wl-paste --list-types 2>/dev/null')
  let l:url = ''
  if index(l:types, 'text/html') >= 0
    let l:url = matchstr(system('wl-paste --type text/html 2>/dev/null'), '<img\_[^>]\{-}\<src="\zshttps\=://[^"]\+')
  endif
  if l:url ==# ''
    let l:t = trim(system('wl-paste --no-newline 2>/dev/null'))
    if l:t =~# '^https\=://\S\+$' && l:t =~? s:img_ext . '\%([?#].*\)\=$'
      let l:url = l:t
    endif
  endif
  if l:url ==# '' | return '' | endif
  let l:url = substitute(l:url, '&amp;', '\&', 'g')
  let l:dir = s:dir() . '/attachments'
  call mkdir(l:dir, 'p')
  let l:base = fnamemodify(substitute(l:url, '[?#].*', '', ''), ':t')
  let l:ext = tolower(matchstr(l:base, '\c' . s:img_ext . '$'))
  let l:name = strftime('%Y%m%d%H%M%S') . l:ext
  let l:tmp = l:dir . '/.' . l:name . '.part'
  echo '画像を取ってきています…'
  call system('curl -fsSL --max-time 30 -o ' . shellescape(l:tmp) . ' ' . shellescape(l:url))
  let l:mime = executable('file') ? trim(system('file -b --mime-type ' . shellescape(l:tmp))) : 'image/'
  if getfsize(l:tmp) <= 0 || l:mime !~# '^image/'
    call delete(l:tmp)
    echohl WarningMsg | echo '画像を取ってこられませんでした: ' . l:url | echohl None
    return ''
  endif
  if l:ext ==# ''
    let l:e = substitute(matchstr(l:mime, 'image/\zs[a-z0-9]\+'), '^jpeg$', 'jpg', '')
    let l:name .= '.' . (l:e ==# '' ? 'png' : l:e)
  endif
  call rename(l:tmp, l:dir . '/' . l:name)
  return s:img_tag('attachments/' . l:name)
endfunction

" コピー（またはドラッグ）したファイルのパス・file:// を、vault の attachments/ に取り込んでリンクの行にする。
" 表示名は拡張子つきのファイル名。ファイルでなければ空のリスト
function! the_note#file_links(text) abort
  let l:links = []
  let l:dir = s:dir() . '/attachments'
  for l:raw in split(a:text, '\r\?\n')
    let l:p = trim(l:raw)
    if l:p =~# '^file://'
      let l:p = substitute(l:p[7:], '^localhost', '', '')
      let l:p = substitute(l:p, '%\(\x\x\)', '\=nr2char("0x" . submatch(1), 1)', 'g')
    endif
    let l:p = substitute(l:p, '^[''"]\(.*\)[''"]$', '\1', '')
    let l:p = substitute(l:p, '\\\(.\)', '\1', 'g')
    let l:p = expand(l:p)
    if l:p ==# '' || l:p !~# '^/' || !filereadable(l:p) | return [] | endif
    call mkdir(l:dir, 'p')
    let l:name = fnamemodify(l:p, ':t')
    let l:dst = l:dir . '/' . l:name
    let l:k = 0
    " 同じ名前で中身が違うなら、番号を付けて別のファイルにする（同じ中身なら、そのファイルを使う）
    while filereadable(l:dst) && readfile(l:dst, 'B') !=# readfile(l:p, 'B')
      let l:k += 1
      let l:name = fnamemodify(l:p, ':t:r') . '-' . l:k . (fnamemodify(l:p, ':e') ==# '' ? '' : '.' . fnamemodify(l:p, ':e'))
      let l:dst = l:dir . '/' . l:name
    endwhile
    if !filereadable(l:dst)
      call system('cp -- ' . shellescape(l:p) . ' ' . shellescape(l:dst))
      if v:shell_error | return [] | endif
    endif
    let l:path = substitute('attachments/' . l:name, '[ ()#%]', '\=printf("%%%02X", char2nr(submatch(0)))', 'g')
    " 画像は <img>（幅 50%）。それ以外はふつうのリンク
    if l:path =~? s:img_ext . '$'
      call add(l:links, s:img_tag(l:path))
    else
      call add(l:links, '[' . substitute(l:name, '[][]', '', 'g') . '](' . l:path . ')')
    endif
  endfor
  return l:links
endfunction

" クリップボードを貼る。a:how は p / P（ふつうの状態）か i（入力中: カーソルの所へ）。
" 画像なら attachments/ に保存して <img>、コピーしたファイルなら取り込んでリンク、文字ならそのまま
function! the_note#paste_clipboard(how) abort
  let l:img = s:paste_image()
  if l:img ==# '' | let l:img = s:paste_image_url() | endif
  if l:img !=# ''
    " 画像は 1 行として入れる（文の途中に入らない）
    call s:put_clip(l:img, 1, a:how)
    echo '画像を保存しました: ' . l:img
    return
  endif
  " ファイルマネージャでコピーしたファイル（text/uri-list）や、パスの文字
  let l:uris = executable('wl-paste') ? system('wl-paste --type text/uri-list 2>/dev/null') : ''
  let l:txt = executable('wl-paste') ? system('wl-paste --no-newline 2>/dev/null') : (executable('xclip') ? system('xclip -selection clipboard -o 2>/dev/null') : getreg('+'))
  let l:files = the_note#file_links(l:uris !=# '' ? l:uris : l:txt)
  if !empty(l:files)
    call s:put_clip(join(l:files, "\n"), 1, a:how)
    echo 'ファイルを取り込みました: ' . len(l:files) . ' 件'
    return
  endif
  if l:txt ==# ''
    echo 'クリップボードが空です'
    return
  endif
  call s:put_clip(l:txt, a:how !=# 'i' && l:txt =~# '\n', a:how)
endfunction

function! s:put_clip(text, linewise, how) abort
  if a:how ==# 'i'
    if a:linewise
      " 入力中の行の下に行として入れる（今の行が空なら、そこへ）。その下の空の行で続きを書く
      let l:lines = split(a:text, "\n", 1) + ['']
      let l:n = line('.')
      if getline(l:n) =~# '^\s*$'
        call setline(l:n, l:lines[0])
        call append(l:n, l:lines[1:])
        let l:last = l:n + len(l:lines) - 1
      else
        call append(l:n, l:lines)
        let l:last = l:n + len(l:lines)
      endif
      call cursor(l:last, 1)
    else
      " 打ったのと同じように入れる（同じ行の畳んだリンクを壊さない）
      let l:save = [getreg('z'), getregtype('z')]
      call setreg('z', a:text, 'v')
      call feedkeys("\<C-r>\<C-o>z", 'in')
      call timer_start(0, {-> setreg('z', l:save[0], l:save[1])})
    endif
    return
  endif
  let l:save = [getreg('z'), getregtype('z')]
  call setreg('z', a:text . (a:linewise ? "\n" : ''), a:linewise ? 'V' : 'v')
  execute 'normal! "z' . a:how
  call setreg('z', l:save[0], l:save[1])
endfunction

" ---------------------------------------------------------------- zl / zL リンクの表示名を変える

" go（autoload/the_note/go.vim）から、この中の部品を使う
" go で並べ替えて見せていたら、バッファを元の順に戻す（行の番号で直す前に。go があとで並べ直す）
function! s:go_plain() abort
  if empty(get(b:, 'the_note_go_view', {})) | return | endif
  let l:lines = s:buf_lines(bufnr('%'))
  call the_note#go#flatten(bufnr('%'))
  call s:go_put(bufnr('%'), l:lines)
endfunction

" go: 並べ替えた中身をバッファに入れる（履歴に残さず、変更の印も付けない）
function! s:go_put(buf, lines) abort
  let s:go_tmp = a:lines
  call s:quiet('call s:set_buffer_lines_(' . a:buf . ', s:go_tmp)')
endfunction

function! the_note#call(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
