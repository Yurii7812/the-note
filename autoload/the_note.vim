" the-note 本体
"
" ノートの形:
"   # 題
"   up:
"   [親の題](20261201090000.md)
"
"   本文
"
"   down:
"   [子の題](20261210153012.md)
"
" up: は人が書く。down: から下（ファイルの最後）はプログラムが書く。

" ノートの id は14桁のタイムスタンプ。index だけは index.md
let s:id_pat = '\(\d\{14}\|index\)'
let s:link_pat = '\[\([^\]]*\)\](' . s:id_pat . '\.md)'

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
    return getbufline(l:b, 1, '$')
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
    if l:line =~# '^# '
      return trim(l:line[2:])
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
function! s:down_start(lines) abort
  let l:i = len(a:lines) - 1
  while l:i >= 0
    if a:lines[l:i] =~# '^down:\s*$'
      return l:i
    endif
    let l:i -= 1
  endwhile
  return -1
endfunction

" up: の範囲 [up: の行, 最後のリンク行]。題と空行の後にだけ置ける。無ければ []
function! s:up_range(lines) abort
  let l:i = 0
  while l:i < len(a:lines)
    let l:line = a:lines[l:i]
    if l:line =~# '^up:\s*$'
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

function! s:ups_in(lines) abort
  let l:r = s:up_range(a:lines)
  return empty(l:r) ? [] : s:links_in(a:lines[l:r[0] : l:r[1]])
endfunction

function! s:downs_in(lines) abort
  let l:d = s:down_start(a:lines)
  return l:d < 0 ? [] : s:links_in(a:lines[l:d :])
endfunction

" up: と down: を除いた本文
function! s:body_in(lines) abort
  let l:d = s:down_start(a:lines)
  let l:body = l:d < 0 ? copy(a:lines) : a:lines[: l:d - 1]
  let l:r = s:up_range(l:body)
  if !empty(l:r)
    call remove(l:body, l:r[0], l:r[1])
  endif
  return l:body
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
  return filter(s:grep('(' . a:id . '.md)', 0),
        \ {_, c -> c !=# a:id && index(s:ups_in(s:read(c)), a:id) >= 0})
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

" up のリンクの名前を親の今の題に合わせ、down: を作り直した中身を返す
function! s:render(lines, children) abort
  let l:lines = copy(a:lines)
  let l:r = s:up_range(l:lines)
  if !empty(l:r)
    for l:i in range(l:r[0] + 1, l:r[1])
      let l:lines[l:i] = substitute(l:lines[l:i], s:link_pat,
            \ '\=s:link(submatch(2))', 'g')
    endfor
  endif
  let l:d = s:down_start(l:lines)
  if l:d < 0 && empty(a:children)
    return l:lines
  endif
  let l:base = l:d < 0 ? l:lines : l:lines[: l:d - 1]
  while !empty(l:base) && l:base[-1] =~# '^\s*$'
    call remove(l:base, -1)
  endwhile
  if empty(a:children)
    return l:base
  endif
  return l:base + ['', 'down:'] + map(copy(a:children), 's:link(v:val)')
endfunction

" バッファの中身を、違う所だけ置き換える
function! s:set_buffer(buf, new) abort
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
  let l:new = s:render(l:old, s:children(a:id))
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
      call s:set_buffer(l:b, l:new)
      call setbufvar(l:b, '&modified', 0)
    endif
  endif
endfunction

" ---------------------------------------------------------------- 保存のとき

function! the_note#setup() abort
  let l:p = expand('<afile>:p')
  if !s:is_note(l:p) | return | endif
  let b:the_note_ups = s:ups_in(getline(1, '$'))
  nnoremap <buffer><silent> <Leader>n :call the_note#new_child(0)<CR>
  nnoremap <buffer><silent> <Leader>h :call the_note#new_child(1)<CR>
  nnoremap <buffer><silent> <Leader>l :call the_note#insert_link()<CR>
  nnoremap <buffer><silent> <Leader>b :call the_note#backlinks()<CR>
  nnoremap <buffer><silent> <Leader>f :call the_note#find()<CR>
  nnoremap <buffer><silent> <Leader>t :call the_note#panel_toggle()<CR>
  nnoremap <buffer><silent> <Tab>     :call the_note#jump_link(1)<CR>
  nnoremap <buffer><silent> <S-Tab>   :call the_note#jump_link(0)<CR>
  nnoremap <buffer><silent> <BS>      :call the_note#go_back()<CR>
  nnoremap <buffer><silent> <Leader>. :call the_note#go_forward()<CR>
  nnoremap <buffer><silent> _         :call the_note#go_previous()<CR>
  nnoremap <buffer><silent> <CR>      :call the_note#follow()<CR>
  augroup the_note_buffer
    autocmd! * <buffer>
    autocmd BufWritePre  <buffer> call s:before_write()
    autocmd BufWritePost <buffer> call s:after_write()
  augroup END
endfunction

function! s:before_write() abort
  let l:id = expand('<afile>:t:r')
  let l:old = getline(1, '$')
  let l:new = s:render(l:old, s:children(l:id))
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
  let b:the_note_ups = l:new_ups
  call the_note#panel_refresh()
endfunction

" ---------------------------------------------------------------- 作る・開く

function! s:new_id() abort
  let l:t = localtime()
  while filereadable(s:path(strftime('%Y%m%d%H%M%S', l:t)))
    let l:t += 1
  endwhile
  return strftime('%Y%m%d%H%M%S', l:t)
endfunction

function! s:create(title, parent) abort
  if !isdirectory(s:dir())
    call mkdir(s:dir(), 'p')
  endif
  let l:id = s:new_id()
  let l:lines = ['# ' . a:title]
  if a:parent !=# ''
    let l:lines += ['up:', s:link(a:parent)]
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

function! s:ask_title() abort
  let l:t = trim(input('題: '))
  redraw
  return l:t
endfunction

" with_link = 1 なら、カーソル行の直下にリンクも入れる（\h）
function! the_note#new_child(with_link, ...) abort
  let l:title = a:0 ? a:1 : s:ask_title()
  if l:title ==# '' | return | endif
  let l:parent = expand('%:t:r')
  let l:id = s:create(l:title, l:parent)
  if a:with_link
    call append(line('.'), s:link(l:id))
  endif
  call s:open(l:id)
  normal! G
  startinsert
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

function! the_note#diary() abort
  let l:today = strftime('%Y-%m-%d')
  let l:id = s:find_by_title(l:today)
  if l:id ==# ''
    let l:group = s:find_by_title('日記')
    if l:group ==# ''
      call s:ensure_index()
      let l:group = s:create('日記', 'index')
    endif
    let l:id = s:create(l:today, l:group)
  endif
  call s:open(l:id)
  normal! G
endfunction

" カーソルの下のリンク（無ければその行の最初のリンク）を開く
function! the_note#follow() abort
  let l:line = getline('.')
  let l:col = col('.') - 1
  let l:first = ''
  let l:start = 0
  while 1
    let l:m = matchstrpos(l:line, s:link_pat, l:start)
    if l:m[1] < 0 | break | endif
    let l:id = matchlist(l:m[0], s:link_pat)[2]
    if l:first ==# '' | let l:first = l:id | endif
    if l:col >= l:m[1] && l:col < l:m[2]
      let l:first = l:id
      break
    endif
    let l:start = l:m[2]
  endwhile
  if l:first ==# ''
    execute "normal! \<CR>"
  elseif filereadable(s:path(l:first))
    call s:open(l:first)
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
  for l:c in s:grep('(' . l:id . '.md)', 0)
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

function! s:pick(prompt, callback) abort
  let s:pk = {'all': [], 'shown': [], 'query': '', 'cur': 0, 'cb': a:callback,
        \ 'prompt': a:prompt}
  for l:id in reverse(s:all_ids())
    call add(s:pk.all, [l:id, s:title(l:id)])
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

function! the_note#insert_link() abort
  let s:link_buf = bufnr('%')
  let s:link_lnum = line('.')
  call s:pick('リンク: ', function('s:insert_link_done'))
endfunction

function! s:insert_link_done(id) abort
  if bufnr('%') != s:link_buf | return | endif
  call append(s:link_lnum, s:link(a:id))
  call cursor(s:link_lnum + 1, 1)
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
    call add(l:text, '↑ ' . s:title(l:u)) | call add(l:ids, l:u)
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
  let l:lines = {}
  for l:id in s:all_ids()
    let l:lines[l:id] = s:read(l:id)
    for l:p in s:ups_in(l:lines[l:id])
      let l:children[l:p] = add(get(l:children, l:p, []), l:id)
    endfor
  endfor
  let l:n = 0
  for [l:id, l:old] in items(l:lines)
    let l:new = s:render(l:old, sort(get(l:children, l:id, [])))
    if l:new !=# l:old
      call s:store(l:id, l:new)
      let l:n += 1
    endif
  endfor
  echo '作り直したノート: ' . l:n
endfunction
