" go: ノート内で文章を絞り込み、並べ替えて選ぶ。分類の入口は gt。
" 表示だけを変えている間も、保存には元の順の全行を使う。
highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b
highlight default TheNoteGoThread ctermfg=211 guifg=#ff87af
highlight default TheNoteGoSim ctermfg=114 guifg=#87d787

highlight default TheNoteGoLine ctermbg=24 guibg=#225476

let s:nkeys = ['<Tab>', '<S-Tab>', '<Space>', 'v', 'V', 'o', 's', 'm', 'z', 'x', '<Esc>', 'u', '<Left>', '<Right>', 'r', 'c', 'C', 'a', '?']
let s:seps = ['-', '~', '---']
let s:task_box = '^\s*[-*+]\s\+\[[ xX]\]\s\+'

augroup the_note_go_status
  autocmd!
  autocmd WinLeave,BufLeave,CmdlineEnter,InsertEnter * call s:hide_popup()
  autocmd WinEnter,BufEnter,CmdlineLeave,InsertLeave,VimResized * call s:show()
augroup END

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ---------------------------------------------------------------- 入る・出る

" go: 整理モードの開始 ⇔ 終了（全部のノートで）
function! the_note#go#open() abort
  if get(g:, 'the_note_go_on', 0)
    if exists('b:the_note_go') && !s:detach() | return | endif
    let g:the_note_go_on = 0
    augroup the_note_go
      autocmd!
    augroup END
    call s:show()
    return
  endif
  if !the_note#call('is_note', expand('%:p'))
    echo 'ノートの中で使います'
    return
  endif
  let g:the_note_go_on = 1
  augroup the_note_go
    autocmd!
    autocmd BufEnter *.md if get(g:, 'the_note_go_on', 0) && the_note#call('is_note', expand('%:p')) | call s:attach() | endif
    autocmd BufLeave *.md if exists('b:the_note_go') | call s:detach() | endif
    autocmd BufReadPre *.md if !empty(get(b:, 'the_note_go_view', {})) | call the_note#go#flatten(bufnr('%')) | endif
    autocmd BufReadPost *.md if get(get(b:, 'the_note_go', {}), 'stale', 0) | call timer_start(0, {-> s:sync()}) | endif
  augroup END
  call s:attach()
endfunction

" 今のノートに go のキーと下の表示を付ける（画面はそのまま）
function! s:attach() abort
  if exists('b:the_note_go') | return | endif
  let b:the_note_go = {'id': expand('%:t:r'), 'sel': [], 'tick': -1, 'stale': 0, 'lay': {},
        \ 'opseq': undotree().seq_cur, 'thread': 0, 'sim': 0, 'unc': 1, 'closed': {},
        \ 'group': the_note#call('is_group', expand('%:t:r'))}
  let l:saved = {}
  for l:k in s:nkeys
    let l:saved[l:k] = maparg(l:k, 'n', 0, 1)
  endfor
  let b:the_note_go_saved = l:saved
  nnoremap <buffer><silent><nowait> <Tab>   :call <SID>jump(1)<CR>
  nnoremap <buffer><silent><nowait> <S-Tab> :call <SID>jump(-1)<CR>
  nnoremap <buffer><silent><nowait> <Space> :call <SID>toggle()<CR>
  nnoremap <buffer><silent><nowait> v       :call <SID>toggle_line()<CR>
  nnoremap <buffer><silent><nowait> V       :call <SID>toggle_thread()<CR>
  nnoremap <buffer><silent><nowait> o       :call <SID>set_order('thread')<CR>
  nnoremap <buffer><silent><nowait> s       :call <SID>set_order('sim')<CR>
  nnoremap <buffer><silent><nowait> m       :call <SID>set_order('unc')<CR>
  nnoremap <buffer><silent><nowait> z       :call <SID>fold_all()<CR>
  nnoremap <buffer><silent> <Left>  :call <SID>fold_one(1)<CR>
  nnoremap <buffer><silent> <Right> :call <SID>fold_one(0)<CR>
  if b:the_note_go.group
    nnoremap <buffer><silent> r <Cmd>call the_note#tag#reference()<CR>
    nnoremap <buffer><silent> c <Cmd>call <SID>check()<CR>
    nnoremap <buffer><silent> C <Cmd>call <SID>task_mode()<CR>
    nnoremap <buffer><silent> a <Cmd>call <SID>group_menu()<CR>
  endif
  nnoremap <buffer><silent><nowait> x       :call <SID>exclude()<CR>
  nnoremap <buffer><silent><nowait> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent><nowait> u       :call <SID>undo()<CR>
  nnoremap <buffer><silent><nowait> ?       <Cmd>call <SID>help()<CR>
  augroup the_note_go_buf
    autocmd! * <buffer>
    autocmd TextChanged,InsertLeave <buffer> call s:sync()
    autocmd BufWritePost <buffer> call timer_start(0, {-> s:sync()})
  augroup END
  call s:status()
  call s:fresh(2)
endfunction

" キーと下の表示を元に戻す（選んだものは捨てる。並べ替えていたら元の順に）
function! s:detach() abort
  if !exists('b:the_note_go') | return | endif
  if !empty(get(b:, 'the_note_go_view', {}))
    let l:st = b:the_note_go
    let l:order = [l:st.thread, l:st.sim, l:st.unc]
    let [l:st.thread, l:st.sim, l:st.unc] = [0, 0, 0]
    if !s:fresh(2)
      let [l:st.thread, l:st.sim, l:st.unc] = l:order
      return 0
    endif
  endif
  for l:k in s:nkeys
    silent! execute 'nunmap <buffer> ' . l:k
    let l:m = get(b:the_note_go_saved, l:k, {})
    if !empty(l:m) && get(l:m, 'buffer', 0) | call mapset('n', 0, l:m) | endif
  endfor
  call s:unpaint()
  if has_key(b:the_note_go, 'foldopt')
    silent! normal! zE
    let [&l:foldmethod, &l:foldtext, &l:foldenable] = b:the_note_go.foldopt
  endif
  call s:hide()
  augroup the_note_go_buf
    autocmd! * <buffer>
  augroup END
  let l:group = b:the_note_go.group
  unlet b:the_note_go b:the_note_go_saved
  let b:the_note_go_view = {}
  if l:group | call the_note#go#tasks_refresh() | endif
  return 1
endfunction

" いちばん下の行に、ポップアップの窓で出す（メッセージや画面の書き直しで消えない。go の間ずっと）
function! s:show() abort
  if get(s:, "task_confirm_open", 0) | return | endif
  if exists('b:the_note_go')
    let l:hint = b:the_note_go.group ?
          \ (s:tasks_enabled() ? 'C チェック欄を外す' : 'C チェック欄を作る') : ''
    let l:hint = (l:hint ==# '' ? '' : l:hint . ' | ') . '? 操作'
    let l:bar = get(b:the_note_go, 'bar', 'GO')
    let l:t = strdisplaywidth(l:bar . ' | ' . l:hint) <= &columns ? l:bar . ' | ' . l:hint : 'GO | ' . l:hint
  elseif !empty(get(b:, 'the_note_task_members', {}))
    let l:t = 'Space チェック切替'
  else
    call s:hide()
    return
  endif
  let l:opt = {'line': &lines, 'col': 1, 'minwidth': &columns, 'maxwidth': &columns, 'wrap': 0,
        \ 'highlight': 'StatusLine', 'zindex': 1}
  if get(g:, 'the_note_go_pop', 0) && !empty(popup_getpos(g:the_note_go_pop))
    call popup_settext(g:the_note_go_pop, l:t)
    call popup_move(g:the_note_go_pop, l:opt)
    call popup_show(g:the_note_go_pop)
  else
    let g:the_note_go_pop = popup_create(l:t, l:opt)
  endif
endfunction

function! s:hide_popup() abort
  if get(g:, 'the_note_go_pop', 0) | call popup_hide(g:the_note_go_pop) | endif
endfunction

function! s:help_key(win, key) abort
  if index(["\<Esc>", '?', 'q', "\<CR>"], a:key) >= 0
    call popup_close(a:win)
    return 1
  endif
  return popup_filter_menu(a:win, a:key)
endfunction

function! s:help() abort
  let l:lines = ['Space  ブロック選択    v  行選択    V  スレッド選択',
        \ 'Tab / Shift+Tab  移動    Esc  選択解除',
        \ 'gt  タグ付け    x  分類不要    u  取り消し',
        \ 'z / ← →  折りたたみ    o  並び順    s  類似']
  if b:the_note_go.group
    let l:lines += ['C  チェック欄を作る・外す    c  チェック切替',
          \ 'a  グループ編集    r  参照先を登録',
          \ '通常画面の Space  チェック切替']
  else
    call add(l:lines, 'm  未分類 / 全表示')
  endif
  call add(l:lines, 'go  モードを終了')
  call popup_create(l:lines, {'title': ' go の操作 ', 'padding': [0, 1, 0, 1],
        \ 'border': [], 'mapping': 0, 'filter': function('s:help_key'), 'maxwidth': max([12, &columns - 6])})
endfunction

function! s:hide() abort
  if get(g:, 'the_note_go_pop', 0) | call popup_close(g:the_note_go_pop) | endif
  let g:the_note_go_pop = 0
endfunction

function! s:order_name() abort
  let l:st = b:the_note_go
  return l:st.thread && l:st.sim ? 'スレッド＋類似' : l:st.thread ? 'スレッド優先' : l:st.sim ? '類似' : '時系列'
endfunction

function! s:status() abort
  let l:st = b:the_note_go
  let b:the_note_go.bar = 'GO | ' . (!l:st.group && l:st.unc ? '未分類' : '全表示')
        \ . ' | ' . s:order_name() . ' | 選択: ' . len(l:st.sel)
  call s:show()
endfunction

" ---------------------------------------------------------------- 並べ替え（表示だけ。保存は元の順）

" 区切りでブロックに分ける: [[始め, 終わり]…]（バッファの行 1 から）。数が合わなければ []
function! s:split(lines, view) abort
  let l:parts = []
  let l:s = a:view.h + 1
  let l:last = len(a:lines) - a:view.t
  if a:view.n == 0 | return [] | endif
  let l:code = 0
  for l:l in range(a:view.h + 1, l:last)
    let l:text = a:lines[l:l - 1]
    if l:text =~# '^\s*```' | let l:code = !l:code | endif
    if !l:code && ((l:text ==# '-' || l:text ==# '~') && index(a:view.seps, l:text) >= 0 || trim(l:text) ==# '---')
      call add(l:parts, [l:s, l:l - 1])
      let l:s = l:l + 1
    endif
  endfor
  call add(l:parts, [l:s, l:last])
  return len(l:parts) == a:view.n ? l:parts : []
endfunction

" 並べ替えて見せている中身 → 元の順（保存の形）
function! the_note#go#unorder(buf, lines) abort
  let l:v = getbufvar(a:buf, 'the_note_go_view', {})
  if has_key(l:v, 'slots')
    if len(a:lines) != l:v.count | throw 'go: 行数が変わりました。並べ替えを戻してから編集してください' | endif
    let l:out = copy(a:lines)
    for [l:dst, l:src] in items(l:v.slots)
      let l:out[l:src - 1] = a:lines[str2nr(l:dst) - 1]
    endfor
    return l:out
  endif
  let l:parts = s:split(a:lines, l:v)
  if len(l:parts) != l:v.n || (l:v.n == 0 && len(a:lines) != l:v.h + l:v.t)
    throw 'go: 区切り（- ~ ---）の数が合わないので保存しません。u で戻すか、区切りの行を戻してください'
  endif
  " 隠しているブロック（未分類だけ）は、覚えている中身をそのまま戻す
  let l:by = map(range(l:v.all), 'get(l:v.hidden, v:val, [])')
  for l:j in range(l:v.n)
    let [l:a, l:b] = l:parts[l:j]
    let l:by[l:v.perm[l:j]] = l:b >= l:a ? a:lines[l:a - 1 : l:b - 1] : []
  endfor
  let l:out = a:lines[: l:v.h - 1]
  if l:v.h == 0 | let l:out = [] | endif
  " 見せている1つの区切りの中に、元で続いている単位（同じブロックの中）がいくつか入っていることがある: 頭の単位に全部入れる
  for l:i in range(l:v.all)
    if l:i && l:v.glue[l:i] !=# '' | call add(l:out, l:v.glue[l:i]) | endif
    call extend(l:out, l:by[l:i])
  endfor
  return l:out + (l:v.t ? a:lines[len(a:lines) - l:v.t :] : [])
endfunction

" the-note がバッファを書き換える前（印を付けた・外で書き換えた）: 元の順に戻す。go があとで並べ直す
function! the_note#go#flatten(buf) abort
  let l:st = getbufvar(a:buf, 'the_note_go', {})
  if !empty(l:st) && a:buf == bufnr('%') && !has_key(l:st, 'flatcur')
    let l:st.flatcur = s:keep()
  endif
  if !empty(l:st) | let l:st.stale = 1 | endif
  call setbufvar(a:buf, 'the_note_go_view', {})
endfunction

" 画面の行 → 元の順の行（バッファの行 1 から）
function! s:to_time(lnum) abort
  let l:v = get(b:, 'the_note_go_view', {})
  if empty(l:v) | return a:lnum | endif
  if has_key(l:v, 'slots') | return get(l:v.slots, a:lnum, a:lnum) | endif
  let l:lines = getline(1, '$')
  let l:parts = s:split(l:lines, l:v)
  if empty(l:parts) || a:lnum <= l:v.h | return a:lnum | endif
  if a:lnum > len(l:lines) - l:v.t | return a:lnum | endif
  let l:len = map(range(l:v.all), 'len(get(l:v.hidden, v:val, []))')
  for l:j in range(l:v.n)
    let l:len[l:v.perm[l:j]] = l:parts[l:j][1] - l:parts[l:j][0] + 1
  endfor
  for l:j in range(l:v.n)
    let [l:a, l:b] = l:parts[l:j]
    if a:lnum >= l:a && a:lnum <= l:b
      let l:i = l:v.perm[l:j]
      let l:t = l:v.h + 1
      for l:x in range(l:i) | let l:t += l:len[l:x] + (l:v.glue[l:x + 1] !=# '') | endfor
      return l:t + max([0, a:lnum - l:a])
    endif
  endfor
  return a:lnum
endfunction

" 並べ方: まとまり（スレッド・類似）を上に、まとまりの中と残りは元の順。[並び, 区切り]
function! s:arrange(lay) abort
  let l:st = b:the_note_go
  let l:n = len(a:lay.blocks)
  let l:key = []
  for l:b in a:lay.blocks
    call add(l:key, l:st.thread && l:b.thread >= 0 ? 't' . l:b.thread : l:st.sim && l:b.sim >= 0 ? 's' . l:b.sim : '')
  endfor
  let l:show = l:st.unc ? filter(range(l:n), '!a:lay.blocks[v:val].cls') : range(l:n)
  if !l:st.thread && !l:st.sim | return [l:show, repeat(['---'], len(l:show))] | endif
  let l:perm = []
  let l:seen = {}
  for l:i in l:show
    if l:key[l:i] ==# '' || has_key(l:seen, l:key[l:i]) | continue | endif
    let l:seen[l:key[l:i]] = 1
    call extend(l:perm, filter(copy(l:show), 'l:key[v:val] ==# l:key[l:i]'))
  endfor
  call extend(l:perm, filter(copy(l:show), 'l:key[v:val] ==# ""'))
  let l:syms = ['']
  for l:j in range(1, len(l:perm) - 1)
    let [l:a, l:b] = [l:key[l:perm[l:j - 1]], l:key[l:perm[l:j]]]
    call add(l:syms, l:a !=# '' && l:a ==# l:b ? (l:a[0] ==# 't' ? '-' : '~') : '---')
  endfor
  return [l:perm, l:syms]
endfunction

" ブロックの位置を新しくし、並べ方に合わせてバッファを直す（直したとき・並べ方を変えたとき）
function! s:reload() abort
  let l:path = expand('%:p')
  if !filereadable(l:path) | return 0 | endif
  let l:disk = readfile(l:path)
  let l:display = the_note#call('with_up_labels', l:disk)
  if !&modified && l:display !=# the_note#call('full_lines', bufnr('%'))
    if the_note#call('yaml_len', l:display) == 0 | let b:the_note_yaml = [] | endif
    call the_note#call('set_buffer', bufnr('%'), l:display)
    setlocal nomodified
    let b:the_note_base = l:disk
  endif
  return 1
endfunction

function! s:fresh(...) abort
  let l:st = b:the_note_go
  if !a:0 && l:st.tick == b:changedtick && !l:st.stale && !empty(l:st.lay) | return 1 | endif
  let l:cur = get(l:st, 'flatcur', {})
  if empty(l:cur) | let l:cur = s:keep() | endif
  if has_key(l:st, 'flatcur') | call remove(l:st, 'flatcur') | endif
  try
    silent update
  catch
    echohl ErrorMsg | echo v:exception | echohl None
    return 0
  endtry
  if !s:reload() | return 0 | endif
  if l:st.group | return s:group_view(l:cur) | endif
  let l:time = the_note#call('buf_lines', bufnr('%'))
  try
    let l:lay = json_decode(system(s:py() . ' go-order ' . shellescape(expand('%:p')) . (l:st.unc ? ' cls' : '')))
  catch
    return 0
  endtry
  let l:yoff = the_note#call('yoff')
  let l:n = len(l:lay.blocks)
  if l:n == 0 | let l:st.lay = {} | return 0 | endif
  " 並べ方は o / s のときだけ決め直す（打っている途中で、まとまりが変わって文が動かないように）
  let l:old = l:st.lay
  if l:st.unc || (a:0 && a:1 == 2) || empty(l:old) || len(l:old.blocks) != l:n
    let [l:perm, l:syms] = s:arrange(l:lay)
  else
    let [l:perm, l:syms] = [l:old.perm, l:old.syms]
  endif
  " 元の順の中のブロックの位置（バッファの行 1 から）
  let l:h = l:lay.blocks[0].lo - l:yoff
  " ファイルの終わりの改行のぶん、最後のブロックが1行はみ出すことがある
  let l:lay.blocks[-1].hi = min([l:lay.blocks[-1].hi, len(l:time) + l:yoff])
  let l:tail = len(l:time) - (l:lay.blocks[-1].hi - l:yoff)
  let l:blk = map(copy(l:lay.blocks), 'v:val.hi > v:val.lo ? l:time[v:val.lo - l:yoff : v:val.hi - l:yoff - 1] : []')
  let l:show = l:h ? l:time[: l:h - 1] : []
  let l:dpos = repeat([0], l:n)
  let l:vis = repeat([0], l:n)
  let l:glue = map(copy(l:lay.blocks), 'get(v:val, "glue", v:key ? "---" : "")')
  " 区切りで分けて見せる。元で続いている単位（同じブロックの中で、前の単位のすぐ次）は区切らずにつなげる
  let l:heads = []
  for l:j in range(len(l:perm))
    let l:u = l:perm[l:j]
    let l:join = l:j && l:u == l:perm[l:j - 1] + 1 && l:glue[l:u] ==# ''
    if l:j && !l:join
      call add(l:show, !l:st.thread && !l:st.sim && l:glue[l:u] !=# '' ? l:glue[l:u] : l:syms[l:j])
    endif
    if !l:join | call add(l:heads, l:u) | endif
    let l:dpos[l:u] = len(l:show) + 1
    let l:vis[l:u] = 1
    call extend(l:show, l:blk[l:u])
  endfor
  let l:hidden = {}
  for l:i in range(l:n)
    if !l:vis[l:i] | let l:hidden[l:i] = l:blk[l:i] | endif
  endfor
  call extend(l:show, l:tail ? l:time[len(l:time) - l:tail :] : [])
  let l:view = l:show ==# l:time ? {} :
        \ {'h': l:h, 't': l:tail, 'n': len(l:heads), 'all': l:n, 'perm': l:heads, 'hidden': l:hidden, 'glue': l:glue, 'seps': l:syms}
  let b:the_note_go_view = {}
  if l:show !=# the_note#call('buf_lines_raw', bufnr('%'))
    call the_note#call('go_put', bufnr('%'), l:show)
  endif
  let b:the_note_go_view = l:view
  " 元の順の行 → 見せている行
  let l:tpos = []
  let l:t = l:h + 1
  for l:i in range(l:n)
    call add(l:tpos, l:t)
    let l:t += len(l:blk[l:i]) + (l:i + 1 < l:n && l:glue[l:i + 1] !=# '')
  endfor
  call s:retarget(l:old, l:lay.blocks)
  let l:st.lay = {'yoff': l:yoff, 'h': l:h, 'n': l:n, 'blocks': l:lay.blocks, 'dpos': l:dpos, 'tpos': l:tpos,
        \ 'len': map(copy(l:blk), 'len(v:val)'), 'vis': l:vis, 'perm': l:perm, 'syms': l:syms, 'total': len(l:show), 'source': l:time}
  " 印が上に入ると、同じ文は少し下へずれる。同じ文を近くで探し直す
  let l:to = s:to_show(l:cur.t)
  if get(l:cur, 'text', '') =~# '\S'
    let l:to = the_note#call('find_line', getline(1, '$'), l:to, l:cur.text)
  endif
  let l:view = get(l:cur, 'view', winsaveview())
  let l:view.topline = max([1, l:to - l:cur.row + 1])
  let l:view.lnum = l:to
  call s:fold_render()
  let l:closed = foldclosed(l:view.lnum)
  if l:closed >= 0 | let l:view.lnum = l:closed | endif
  call winrestview(l:view)
  let l:st.tick = b:changedtick
  let l:st.stale = 0
  let l:st.opseq = undotree().seq_cur
  call s:status()
  call s:paint()
  return 1
endfunction

function! s:retarget(old, blocks) abort
  if empty(a:old) | return | endif
  let l:before = map(copy(a:old.blocks), 'v:val.identity')
  let l:after = map(copy(a:blocks), 'v:val.identity')
  if l:before ==# l:after | return | endif
  let l:sel = []
  for l:x in b:the_note_go.sel
    let l:id = get(l:before, l:x.b, '')
    let l:next = index(l:after, l:id)
    if l:id !=# '' && l:next >= 0 && count(l:before, l:id) == 1 && count(l:after, l:id) == 1
      let l:x.b = l:next
      call add(l:sel, l:x)
    elseif l:next < 0 && len(l:before) == len(l:after) && index(l:before, l:after[l:x.b]) < 0
          \ && (l:x.b == 0 || l:before[l:x.b - 1] ==# l:after[l:x.b - 1])
          \ && get(l:before, l:x.b + 1, '') ==# get(l:after, l:x.b + 1, '')
      call add(l:sel, l:x)
    endif
  endfor
  let b:the_note_go.sel = l:sel
endfunction

" 元の順の行 → 見せている行
function! s:to_show(t) abort
  let l:L = b:the_note_go.lay
  for l:i in range(l:L.n)
    if a:t >= l:L.tpos[l:i] && a:t < l:L.tpos[l:i] + l:L.len[l:i]
      if !l:L.vis[l:i]
        " 隠したブロックの中なら、次に見えているブロックの頭へ
        let l:nx = filter(range(l:i, l:L.n - 1), 'l:L.vis[v:val] && l:L.blocks[v:val].k')
        if !empty(l:nx) | return s:block_top(l:nx[0]) | endif
        let l:prev = filter(range(l:i - 1, 0, -1), 'l:L.vis[v:val] && l:L.len[v:val]')
        return empty(l:prev) ? min([line('$'), l:L.h + 1]) : s:block_top(l:prev[0])
      endif
      return l:L.dpos[l:i] + max([0, a:t - l:L.tpos[l:i]])
    endif
  endfor
  return a:t
endfunction

" 直したあと（並べ替えの最中に the-note が元の順に戻したら、並べ直す）
function! s:sync() abort
  if !exists('b:the_note_go') | return | endif
  if b:the_note_go.stale || b:the_note_go.unc || !empty(b:the_note_go.sel) || !empty(get(b:, 'the_note_go_view', {}))
    call s:fresh()
  endif
  call s:paint()
endfunction

" o / s: スレッド優先 ⇔ 時系列、類似 ⇔ 戻す。カーソルの文は同じ文に
function! s:set_order(which) abort
  if b:the_note_go.group && a:which ==# 'unc' | return | endif
  let l:old = b:the_note_go[a:which]
  let b:the_note_go[a:which] = !l:old
  if !s:fresh(2) | let b:the_note_go[a:which] = l:old | endif
endfunction

" カーソルのブロック（元の順の番号）。無ければ -1
function! s:block_at(lnum) abort
  let l:L = b:the_note_go.lay
  for l:i in range(l:L.n)
    if l:L.blocks[l:i].k && l:L.vis[l:i] && a:lnum >= l:L.dpos[l:i] && a:lnum < l:L.dpos[l:i] + l:L.len[l:i] | return l:i | endif
  endfor
  return -1
endfunction

" ブロックの最初の文の行
function! s:block_top(i) abort
  let l:L = b:the_note_go.lay
  let l:l = l:L.dpos[a:i]
  while l:l < l:L.dpos[a:i] + l:L.len[a:i] - 1 && getline(l:l) !~# '\S' | let l:l += 1 | endwhile
  return l:l
endfunction

function! s:fold_render() abort
  let l:st = b:the_note_go
  let l:L = l:st.lay
  if !has_key(l:st, 'foldopt')
    if empty(l:st.closed) | return | endif
    let l:st.foldopt = [&l:foldmethod, &l:foldtext, &l:foldenable]
    setlocal foldmethod=manual foldenable
    let &l:foldtext = expand('<SID>') . 'fold_text()'
  endif
  silent! normal! zE
  if l:st.group
    let l:first = 0
    let l:prev = 0
    let l:last = ''
    for l:pos in l:L.positions + [0]
      let l:key = get(l:L.member_at, l:pos, '')
      let l:thread = get(get(l:st.member_meta, l:key, {}), 'thread', '')
      if l:thread !=# l:last || l:pos != l:prev + 1
        if l:prev > l:first && has_key(l:st.closed, l:last)
          execute l:first . ',' . l:prev . 'fold'
        endif
        let l:first = l:pos
      endif
      let [l:prev, l:last] = [l:pos, l:thread]
    endfor
    return
  endif
  let l:perm = l:L.perm
  let l:j = 0
  while l:j < len(l:perm)
    let l:i = l:perm[l:j]
    let l:thread = l:L.blocks[l:i].thread
    let l:start = l:L.dpos[l:i]
    let l:end = l:start + l:L.len[l:i] - 1
    let l:j += 1
    if !has_key(l:st.closed, l:thread) | continue | endif
    while l:j < len(l:perm) && l:L.blocks[l:perm[l:j]].thread == l:thread
      let l:k = l:perm[l:j]
      let l:end = l:L.dpos[l:k] + l:L.len[l:k] - 1
      let l:j += 1
    endwhile
    if l:end > l:start | execute l:start . ',' . l:end . 'fold' | endif
  endwhile
endfunction

function! s:fold_text() abort
  let l:head = v:foldstart
  while l:head < v:foldend && getline(l:head) !~# '\S' | let l:head += 1 | endwhile
  let l:text = substitute(getline(l:head), '^\s*###\s*', '', '')
  let l:suffix = ' +' . (v:foldend - v:foldstart) . '行'
  let l:width = max([1, winwidth(0) - strdisplaywidth(l:suffix) - 10])
  while strdisplaywidth(l:text) > l:width
    let l:text = strcharpart(l:text, 0, strchars(l:text) - 1)
  endwhile
  let l:selected = 0
  let l:L = b:the_note_go.lay
  for l:x in b:the_note_go.sel
    if b:the_note_go.group
      let l:inside = filter(copy(get(l:L.members, l:x.link, [])), 'v:val >= v:foldstart && v:val <= v:foldend')
      if !empty(l:inside) | let l:selected = 1 | break | endif
      continue
    endif
    if l:x.b >= l:L.n || !l:L.vis[l:x.b] | continue | endif
    let l:pos = l:x.kind ==# 'block' ? l:L.dpos[l:x.b] : s:line_target(l:x)
    if l:x.kind ==# 'line' && l:pos > 0 | let l:pos = s:to_show(l:pos) | endif
    if l:pos >= v:foldstart && l:pos <= v:foldend
      let l:selected = 1
      break
    endif
  endfor
  return '▸ ' . (l:selected ? '● ' : '') . l:text . l:suffix
endfunction

function! s:fold_update() abort
  let l:view = winsaveview()
  call s:fold_render()
  let l:start = foldclosed(l:view.lnum)
  if l:start >= 0 | let l:view.lnum = l:start | endif
  call winrestview(l:view)
  call s:paint()
endfunction

function! s:fold_all() abort
  if !s:fresh() | return | endif
  let l:st = b:the_note_go
  if l:st.group
    let l:threads = uniq(sort(map(values(l:st.member_meta), 'v:val.thread')))
    call filter(l:threads, 'v:val !=# ""')
  else
    let l:threads = uniq(sort(map(filter(copy(l:st.lay.blocks), 'v:val.thread >= 0'), 'v:val.thread'), 'n'))
  endif
  let l:closed = b:the_note_go.closed
  let b:the_note_go.closed = {}
  if !empty(l:threads) && len(l:closed) != len(l:threads)
    for l:t in l:threads | let b:the_note_go.closed[l:t] = 1 | endfor
  endif
  call s:fold_update()
endfunction

function! s:fold_one(close) abort
  if s:fresh()
    let l:st = b:the_note_go
    if l:st.group
      let l:key = get(l:st.lay.member_at, line('.'), '')
      let l:thread = get(get(l:st.member_meta, l:key, {}), 'thread', '')
    else
      let l:i = s:block_at(line('.'))
      let l:t = l:i < 0 ? -1 : l:st.lay.blocks[l:i].thread
      let l:thread = l:t < 0 ? '' : string(l:t)
    endif
    if l:thread !=# ''
      if a:close
        let l:st.closed[l:thread] = 1
      elseif has_key(l:st.closed, l:thread)
        call remove(l:st.closed, l:thread)
      endif
      call s:fold_update()
      return
    endif
  endif
  execute 'normal! ' . (a:close ? 'h' : 'l')
endfunction

" ---------------------------------------------------------------- 動く・選ぶ

" Tab / Shift+Tab: 次・前のブロックの頭へ（見えている順）
function! s:jump(dir) abort
  if !s:fresh() | return | endif
  if b:the_note_go.group
    let l:l = line('.') + a:dir
    while l:l >= 1 && l:l <= line('$') && empty(s:member(l:l)) | let l:l += a:dir | endwhile
    if l:l >= 1 && l:l <= line('$') | call cursor(l:l, 1) | endif
    return
  endif
  let l:L = b:the_note_go.lay
  let l:tops = map(filter(copy(l:L.perm), 'l:L.blocks[v:val].k && (foldclosed(l:L.dpos[v:val]) < 0 || foldclosed(l:L.dpos[v:val]) == l:L.dpos[v:val])'), 's:block_top(v:val)')
  let l:cur = line('.')
  if a:dir > 0
    let l:to = filter(copy(l:tops), 'v:val > l:cur')
    let l:go = empty(l:to) ? 0 : l:to[0]
  else
    let l:i = s:block_at(l:cur)
    let l:here = l:i >= 0 ? s:block_top(l:i) : l:cur
    let l:to = filter(copy(l:tops), 'v:val < (l:cur > l:here ? l:here + 1 : l:here)')
    let l:go = empty(l:to) ? 0 : l:to[-1]
  endif
  if l:go | call cursor(l:go, 1) | endif
endfunction

" 選んだもの: {'kind': 'block', 'b': ブロック} か {'kind': 'line', 't': 元の順の行, 'show': 画面の文}
" Space: カーソルのブロックを選ぶ ⇔ 外す
function! s:toggle() abort
  if b:the_note_go.group | return s:toggle_member('block') | endif
  if !s:fresh() | return | endif
  let l:i = s:block_at(line('.'))
  if l:i < 0 | return | endif
  call s:flip([l:i])
endfunction

" V: カーソルのブロックのスレッドを全部選ぶ ⇔ 外す（スレッドでなければブロックだけ）
function! s:toggle_thread() abort
  if b:the_note_go.group | return s:toggle_member('block', 1) | endif
  if !s:fresh() | return | endif
  let l:i = s:block_at(line('.'))
  if l:i < 0 | return | endif
  let l:th = b:the_note_go.lay.blocks[l:i].thread
  call s:flip(l:th < 0 ? [l:i] : filter(range(b:the_note_go.lay.n), 'b:the_note_go.lay.blocks[v:val].thread == l:th'))
endfunction

" ブロックをまとめて選ぶ（全部選んであれば外す）
function! s:flip(bs) abort
  let l:sel = b:the_note_go.sel
  let l:have = map(filter(copy(l:sel), 'v:val.kind ==# "block"'), 'v:val.b')
  if empty(filter(copy(a:bs), 'index(l:have, v:val) < 0'))
    call filter(l:sel, 'v:val.kind !=# "block" || index(a:bs, v:val.b) < 0')
  else
    for l:i in a:bs
      if index(l:have, l:i) < 0 | call add(l:sel, {'kind': 'block', 'b': l:i}) | endif
    endfor
  endif
  call s:after_sel()
endfunction

" v: カーソルの行を選ぶ ⇔ 外す
function! s:toggle_line() abort
  if getline('.') !~# '\S' || index(s:seps, getline('.')) >= 0 | return | endif
  if b:the_note_go.group | return s:toggle_member('line') | endif
  if !s:fresh() | return | endif
  let l:b = s:block_at(line('.'))
  if l:b < 0 | return | endif
  let l:sel = b:the_note_go.sel
  let l:t = s:to_time(line('.'))
  let l:text = the_note#gl(line('.'))
  let l:i = index(map(copy(l:sel), 'v:val.kind ==# "line" && v:val.b == l:b ? s:line_target(v:val) : -1'), l:t)
  if l:i >= 0
    call remove(l:sel, l:i)
  else
    call add(l:sel, {'kind': 'line', 'b': l:b, 'offset': l:t - b:the_note_go.lay.tpos[l:b], 'text': l:text})
  endif
  call s:after_sel()
endfunction

function! s:clear() abort
  let b:the_note_go.sel = []
  call s:after_sel()
endfunction

function! s:after_sel() abort
  call s:status()
  call s:paint()
endfunction

function! s:unpaint() abort
  for l:m in getmatches()
    if l:m.group =~# '^TheNoteGo' | call matchdelete(l:m.id) | endif
  endfor
endfunction

" 選んだ所に背景の色。区切りの「-」は青、「~」は紫
function! s:paint() abort
  if !exists('b:the_note_go') || empty(b:the_note_go.lay) | return | endif
  call s:unpaint()
  let l:L = b:the_note_go.lay
  if !empty(get(b:, 'the_note_go_view', {}))
    call matchadd('TheNoteGoThread', '^-$', 5)
    call matchadd('TheNoteGoSim', '^\~$', 5)
  endif
  let l:block = []
  let l:line = []
  for l:x in b:the_note_go.sel
    let l:pos = []
    if b:the_note_go.group
      let l:pos = get(b:the_note_go.lay.members, l:x.link, [])
    elseif l:x.b < l:L.n && l:L.vis[l:x.b]
      if l:x.kind ==# 'block'
        let l:pos = range(l:L.dpos[l:x.b], l:L.dpos[l:x.b] + l:L.len[l:x.b] - 1)
      else
        let l:t = s:line_target(l:x)
        if l:t > 0 | let l:pos = [s:to_show(l:t)] | endif
      endif
    endif
    for l:p in l:pos
      let l:f = foldclosed(l:p)
      call add(l:x.kind ==# 'line' ? l:line : l:block, l:f < 0 ? l:p : l:f)
    endfor
  endfor
  for [l:pos, l:name, l:priority] in [[l:block, 'TheNoteGoSel', 10], [l:line, 'TheNoteGoLine', 11]]
    let l:pos = uniq(sort(l:pos, 'n'))
    for l:j in range(0, len(l:pos) - 1, 8)
      call matchaddpos(l:name, l:pos[l:j : l:j + 7], l:priority)
    endfor
  endfor
endfunction

function! s:line_target(sel) abort
  let l:L = b:the_note_go.lay
  if a:sel.b >= l:L.n | return 0 | endif
  let l:start = l:L.tpos[a:sel.b]
  let l:lines = l:L.source[l:start - 1 : l:start + l:L.len[a:sel.b] - 2]
  if get(l:lines, a:sel.offset, v:null) ==# a:sel.text | return l:start + a:sel.offset | endif
  let l:i = index(l:lines, a:sel.text)
  return l:i < 0 || index(l:lines, a:sel.text, l:i + 1) >= 0 ? 0 : l:start + l:i
endfunction

" ---------------------------------------------------------------- グループ内の文章リンク

function! s:group_links(lines) abort
  let l:entries = []
  let l:section = ''
  for l:i in range(len(a:lines))
    let l:line = a:lines[l:i]
    if l:line =~# '^\a\+:\s*$'
      let l:section = trim(l:line)
    elseif index(['note:', 'down:'], l:section) >= 0
      let l:link = s:member_link(l:line)
      if !empty(l:link)
        call add(l:entries, {'pos': l:i + 1, 'link': l:link})
      endif
    endif
  endfor
  return l:entries
endfunction

function! s:group_view(cur) abort
  let l:st = b:the_note_go
  let l:raw = the_note#call('buf_lines', bufnr('%'))
  let l:entries = s:group_links(l:raw)
  let l:positions = map(copy(l:entries), 'v:val.pos')
  if l:st.stale || !has_key(l:st, 'member_meta') || l:st.tick != b:changedtick
    let l:json = system(s:py() . ' go-members ' . shellescape(expand('%:p')))
    let l:st.member_meta = v:shell_error ? {} : json_decode(l:json)
  endif
  if l:st.thread || l:st.sim
    let l:ordered = []
    let l:bins = {}
    let l:other = []
    for l:entry in l:entries
      let l:meta = get(l:st.member_meta, s:member_key(l:entry.link), {})
      let l:label = l:st.thread ? get(l:meta, 'thread', '') : ''
      if l:label ==# '' && l:st.sim | let l:label = get(l:meta, 'sim', '') | endif
      if l:label ==# ''
        call add(l:other, l:entry)
      else
        if !has_key(l:bins, l:label)
          let l:bins[l:label] = []
          call add(l:ordered, l:bins[l:label])
        endif
        call add(l:bins[l:label], l:entry)
      endif
    endfor
    let l:entries = flatten(l:ordered, 1) + l:other
  endif
  let l:slots = {}
  let l:show = copy(l:raw)
  let l:members = {}
  let l:member_at = {}
  let l:task_at = {}
  let l:to = a:cur.t
  for l:i in range(len(l:positions))
    let l:dst = l:positions[l:i]
    let l:src = l:entries[l:i].pos
    if l:src != l:dst | let l:slots[l:dst] = l:src | endif
    if l:src == a:cur.t | let l:to = l:dst | endif
    let l:show[l:dst - 1] = l:raw[l:src - 1]
    let l:key = s:member_key(l:entries[l:i].link)
    let l:members[l:key] = get(l:members, l:key, []) + [l:dst]
    let l:member_at[l:dst] = l:key
    if l:raw[l:src - 1] =~# s:task_box | let l:task_at[l:dst] = l:key | endif
  endfor
  let b:the_note_go_view = {}
  if l:show !=# the_note#call('buf_lines_raw', bufnr('%'))
    call the_note#call('go_put', bufnr('%'), l:show)
  endif
  let b:the_note_go_view = empty(l:slots) ? {} : {'slots': l:slots, 'count': len(l:raw)}
  let l:st.lay = {'yoff': the_note#call('yoff'), 'members': l:members, 'positions': l:positions, 'member_at': l:member_at, 'task_at': l:task_at}
  let l:st.tick = b:changedtick
  let l:st.stale = 0
  let l:st.opseq = undotree().seq_cur
  if get(a:cur, 'raw', '') !=# ''
    let l:to = the_note#call('find_line', l:show, l:to, a:cur.raw)
  endif
  let l:view = get(a:cur, 'view', winsaveview())
  let l:view.lnum = l:to
  let l:view.topline = max([1, l:to - a:cur.row + 1])
  call s:fold_render()
  let l:closed = foldclosed(l:to)
  if l:closed >= 0 | let l:view.lnum = l:closed | endif
  call winrestview(l:view)
  call s:after_sel()
  return 1
endfunction

function! s:member_link(text) abort
  let l:m = matchlist(a:text, '^\s*\%([-*+]\s\+\%(\[[ xX]\]\s\+\)\=\)\=\[\([^]]*\)\](\(\d\{14}\)\.md\%(#\([^)]*\)\)\=)\s*$')
  return !empty(l:m) && !the_note#call('is_group', l:m[2]) ? l:m : []
endfunction

function! s:member_key(link) abort
  return a:link[2] . '#' . the_note#call('anchor_key', a:link[3])
endfunction

function! s:member(lnum) abort
  if a:lnum <= 0 || index(get(b:the_note_go.lay, 'positions', []), a:lnum) < 0 | return [] | endif
  let l:m = s:member_link(the_note#gl(a:lnum))
  if empty(l:m) | return [] | endif
  return s:member_target(l:m)
endfunction

function! s:member_target(link) abort
  let l:m = a:link
  if l:m[3] !=# ''
    let l:want = the_note#call('anchor_key', l:m[3])
    let l:lines = the_note#call('read', l:m[2])
    for l:k in range(len(l:lines))
      let l:t = the_note#call('mark_text', l:lines[l:k])
      if l:t !=# '' && the_note#call('anchor_key', the_note#call('anchor', l:t)) ==# l:want
        return ['block', l:m[2], l:k + 1]
      endif
    endfor
    return []
  endif
  return [the_note#call('is_group', l:m[2]) ? 'group' : 'note', l:m[2], 0]
endfunction

function! s:toggle_member(kind, ...) abort
  if !s:fresh() || empty(s:member(line('.'))) | return | endif
  let l:st = b:the_note_go
  let l:key = s:member_key(s:member_link(the_note#gl(line('.'))))
  let l:thread = get(get(l:st.member_meta, l:key, {}), 'thread', '')
  let l:keys = a:0 && l:thread !=# '' ?
        \ filter(keys(l:st.lay.members), 'get(get(l:st.member_meta, v:val, {}), "thread", "") ==# l:thread') : [l:key]
  let l:have = map(filter(copy(l:st.sel), 'v:val.kind ==# a:kind'), 'v:val.link')
  let l:add = filter(copy(l:keys), 'index(l:have, v:val) < 0')
  if empty(l:add)
    call filter(l:st.sel, 'v:val.kind !=# a:kind || index(l:keys, v:val.link) < 0')
  else
    for l:key in l:add | call add(l:st.sel, {'kind': a:kind, 'link': l:key}) | endfor
  endif
  call s:after_sel()
endfunction

function! s:group_items() abort
  let l:L = b:the_note_go.lay
  let l:positions = empty(b:the_note_go.sel) ? [line('.')] :
        \ map(copy(b:the_note_go.sel), 'get(get(l:L.members, v:val.link, []), 0, 0)')
  let l:items = []
  let l:scopes = the_note#tag#scopes()
  for l:pos in uniq(sort(l:positions, 'n'))
    if l:pos <= 0 | continue | endif
    let l:link = s:member_link(the_note#gl(l:pos))
    let l:item = s:scoped_member(l:link, b:the_note_go.id, l:scopes)
    if !empty(l:item) | call add(l:items, l:item) | endif
  endfor
  return l:items
endfunction

function! s:scoped_member(link, group, scopes) abort
  if empty(a:link) | return [] | endif
  let l:item = s:member_target(a:link)
  let l:scope = get(a:scopes, s:member_key(a:link), {})
  if !empty(l:item) && l:item[0] ==# 'block' && has_key(l:scope, 'text')
        \ && index(get(l:scope, 'groups', [a:group]), a:group) >= 0
        \ && index(get(l:scope, 'whole', []), a:group) < 0
    let l:item[0] = 'line'
    call add(l:item, l:scope.text)
  endif
  return l:item
endfunction

function! s:group_at_cursor() abort
  if getline('.') =~# '^# ' | return b:the_note_go.id | endif
  let l:header = search('^\a\+:\s*$', 'bnW')
  if index(['group:', 'down:'], trim(getline(l:header))) < 0 | return '' | endif
  let l:ids = the_note#call('links_in', [the_note#gl(line('.'))])
  let l:id = get(l:ids, 0, '')
  return l:id !=# '' && l:id !=# 'index' && the_note#call('is_group', l:id) ? l:id : ''
endfunction

function! s:tasks_enabled() abort
  return the_note#call('markdown_tasks', get(b:, 'the_note_yaml', []))
        \ || the_note#call('markdown_tasks', getline(1, 30))
        \ || !empty(get(b:the_note_go.lay, 'task_at', {}))
endfunction

function! s:task_key(key) abort
  return substitute(a:key, '#$', '', '')
endfunction

function! the_note#go#tasks_refresh() abort
  if exists('b:the_note_go') | return | endif
  let l:members = {}
  let l:raw = the_note#call('buf_lines_raw', bufnr('%'))
  for l:entry in s:group_links(l:raw)
    if l:raw[l:entry.pos - 1] =~# s:task_box
      let l:members[l:entry.pos] = s:member_key(l:entry.link)
    endif
  endfor
  if !empty(l:members)
    if !exists('b:the_note_task_space_map')
      let b:the_note_task_space_map = maparg('<Space>', 'n', 0, 1)
      nnoremap <buffer><silent> <Space> <Cmd>call the_note#go#task_toggle()<CR>
    endif
  elseif exists('b:the_note_task_space_map')
    if maparg('<Space>', 'n') =~# 'the_note#go#task_toggle'
      nunmap <buffer> <Space>
      if get(b:the_note_task_space_map, 'buffer', 0)
        call mapset('n', 0, b:the_note_task_space_map)
      endif
    endif
    unlet b:the_note_task_space_map
  endif
  let b:the_note_task_members = l:members
  call s:show()
endfunction

function! the_note#go#task_toggle() abort
  call the_note#go#tasks_refresh()
  let l:key = get(b:the_note_task_members, line('.'), '')
  if l:key ==# ''
    execute "normal! \<Space>"
    return
  endif
  silent update
  if s:run_check(expand('%:t:r'), s:task_key(l:key))
    silent! checktime
    call s:reload()
    call the_note#go#tasks_refresh()
  endif
endfunction

function! s:run_check(group, key) abort
  if a:group ==# 'index' | return 0 | endif
  let l:cmd = s:py() . ' go-check ' . shellescape(the_note#call('dir')) . ' '
        \ . shellescape(a:group) . ' ' . shellescape(a:key)
  let l:out = trim(system(l:cmd))
  if l:out ==# 'confirm'
    let s:task_confirm_open = 1
    call s:hide()
    try
      redraw
      let l:answer = inputdialog('チェック済みの項目があります。外すには yes: ', '', '')
    finally
      let s:task_confirm_open = 0
      call s:show()
    endtry
    if l:answer !=# 'yes' | return 0 | endif
    let l:out = trim(system(l:cmd . ' yes'))
  endif
  return l:out ==# 'ok'
endfunction

function! s:check() abort
  if !s:fresh() | return | endif
  let l:key = s:task_key(get(b:the_note_go.lay.task_at, line('.'), ''))
  if l:key ==# '' | return | endif
  let l:keep = s:keep()
  if s:run_check(b:the_note_go.id, l:key)
    let b:the_note_go.stale = 1
    call s:changed(l:keep)
  endif
endfunction

function! s:task_mode() abort
  if !s:fresh() | return | endif
  let l:group = s:group_at_cursor()
  let l:keep = s:keep()
  if s:run_check(l:group ==# '' ? b:the_note_go.id : l:group, '')
    let b:the_note_go.stale = 1
    call s:changed(l:keep)
  endif
endfunction

function! s:group_menu() abort
  if !s:fresh() | return | endif
  let l:target = s:group_at_cursor()
  let l:items = s:group_items()
  let l:actions = []
  if !empty(l:items)
    call add(l:actions, ['このグループへの所属を解除', 'remove'])
  endif
  if l:target ==# '' | let l:target = b:the_note_go.id | endif
  call add(l:actions, ['小グループを作る', 'make'])
  if l:target !=# 'index'
    call extend(l:actions, [['名前を変える', 'rename'], ['親グループを変更', 'move'],
          \ ['別のグループに統合', 'merge'], ['グループを解体', 'dissolve']])
  endif
  call popup_menu(map(copy(l:actions), 'v:val[0]'), {
        \ 'callback': function('s:group_choice', [bufnr('%'), l:target, l:items, l:actions])})
endfunction

function! s:group_choice(buf, target, items, actions, win, choice) abort
  if a:choice <= 0 | return | endif
  let l:op = a:actions[a:choice - 1][1]
  call timer_start(0, {-> s:group_action(a:buf, a:target, a:items, l:op)})
endfunction

function! s:group_action(buf, target, items, op) abort
  if bufnr('%') != a:buf || !exists('b:the_note_go') || !s:fresh() | return | endif
  let l:from = b:the_note_go.id
  let l:keep = s:keep()
  let l:title = the_note#call('title', a:target)
  let l:args = []
  if a:op ==# 'make' || a:op ==# 'rename'
    let l:value = trim(input('名前: ', a:op ==# 'rename' ? l:title : ''))
    if l:value ==# '' || (a:op ==# 'rename' && l:value ==# l:title) | return | endif
    let l:args = [l:value]
  elseif a:op ==# 'move' || a:op ==# 'merge'
    let l:destination = the_note#tag#choose_group('グループ: ', [a:target], a:op ==# 'move')
    if l:destination ==# '' | return | endif
    let l:args = [l:destination]
  endif
  if index(['merge', 'dissolve'], a:op) >= 0
    let l:prompt = '「' . l:title . '」を' . (a:op ==# 'merge' ? '統合' : '解体') . 'しますか？'
    if confirm(l:prompt, "&はい\n&いいえ", 2) != 1 | return | endif
  endif
  if a:op ==# 'remove'
    call the_note#call('apply_result', {'after': 1}, {'op': 'remove', 'from': l:from,
          \ 'items': a:items, 'groups': [], 'tag': {'create': [], 'parent': 'index'}})
    let b:the_note_go.sel = []
  else
    let l:parent = get(the_note#call('ups_in', the_note#call('read', a:target)), 0, 'index')
    let l:token = the_note#tag#undo_snapshot()
    try
      if a:op ==# 'make'
        call the_note#call('create_tag_group', l:args[0], a:target)
      else
        let l:cmd = s:py() . ' org ' . shellescape(the_note#call('dir')) . ' ' . a:op . ' ' . shellescape(a:target)
        let l:result = trim(system(l:cmd . ' ' . join(map(l:args, 'shellescape(v:val)'), ' ')))
        echo substitute(l:result, '^\%(MSG\|ERR\) ', '', '')
      endif
    finally
      call the_note#tag#undo_seal(l:token)
    endtry
    if !the_note#call('exists', l:from)
      call the_note#call('open', a:op ==# 'merge' ? l:destination : l:parent)
      return
    endif
  endif
  let b:the_note_go.stale = 1
  call s:changed(l:keep)
endfunction

function! the_note#go#tag_current_link() abort
  let l:row = line('.')
  let l:entries = filter(s:group_links(the_note#lines()), 'v:val.pos == l:row')
  if empty(l:entries) | return | endif
  let l:id = expand('%:t:r')
  let l:item = s:scoped_member(l:entries[0].link, l:id, the_note#tag#scopes())
  if !empty(l:item) | call the_note#tag#apply([l:item], l:id) | endif
endfunction

" ---------------------------------------------------------------- 分類・分類不要

" 対象: 選んだもの。何も無ければカーソルのブロック
function! s:targets() abort
  if !s:fresh() | return [] | endif
  call s:paint()
  let l:sel = copy(b:the_note_go.sel)
  if empty(l:sel)
    let l:i = s:block_at(line('.'))
    if l:i >= 0 | call add(l:sel, {'kind': 'block', 'b': l:i}) | endif
  endif
  return l:sel
endfunction

function! the_note#go#source_rows(first, last) abort
  if empty(b:the_note_go.lay) | return [] | endif
  return map(filter(range(a:first, a:last), 's:block_at(v:val) >= 0'), 's:to_time(v:val)')
endfunction

" 分類・分類不要に渡す形: [[種類, ID, 行(, 文)]…] と、一部の行の記録
function! s:items(sel) abort
  let l:id = b:the_note_go.id
  let l:full = the_note#call('full_lines', bufnr('%'))
  let l:yoff = b:the_note_go.lay.yoff
  let [l:items, l:excl] = [[], []]
  for l:x in a:sel
    if l:x.kind ==# 'block'
      call add(l:items, ['block', l:id, b:the_note_go.lay.blocks[l:x.b].k])
      call add(l:excl, ['block', l:id, b:the_note_go.lay.blocks[l:x.b].k])
    else
      let l:t = s:line_target(l:x)
      if l:t <= 0 | continue | endif
      let l:text = get(l:full, l:t + l:yoff - 1, '')
      let l:k = the_note#tag#line_head(l:full, l:t + l:yoff)
      call add(l:items, ['line', l:id, l:k, l:text])
      call add(l:excl, ['range', l:id, l:t + l:yoff, l:text])
    endif
  endfor
  return [l:items, l:excl]
endfunction

function! the_note#go#tag() abort
  if !s:fresh() | return | endif
  if b:the_note_go.group
    let [l:items, l:from] = [s:group_items(), b:the_note_go.id]
  else
    let [l:items, l:_] = s:items(s:targets())
    let l:from = ''
  endif
  if empty(l:items) | return | endif
  let l:keep = s:keep()
  if the_note#tag#apply(l:items, l:from)
    let b:the_note_go.sel = []
    call s:changed(l:keep)
  endif
endfunction

function! the_note#go#refresh() abort
  if exists('b:the_note_go') | call s:changed(get(b:the_note_go, 'flatcur', s:keep())) | endif
endfunction

" 変える前に、カーソルの文（元の順の行）と画面の高さを覚える
function! s:keep() abort
  return {'t': s:to_time(line('.')), 'row': winline(), 'text': getline('.'), 'raw': the_note#gl(line('.')), 'view': winsaveview()}
endfunction

" ファイルを変えたあと: 読み直して並べ直す（カーソルの文は画面の同じ高さに）
function! s:changed(keep) abort
  let b:the_note_go.flatcur = a:keep
  silent! checktime
  call s:fresh(1)
endfunction

" x: 分類不要 ⇔ 戻す（行を選んでいれば行だけ、そうでなければブロックごと）
function! s:exclude() abort
  if b:the_note_go.group
    if !s:fresh() | return | endif
    let l:items = map(s:group_items(), 'v:val[0] ==# "line" ? ["range"] + v:val[1:] : v:val')
  else
    let [l:_, l:items] = s:items(s:targets())
  endif
  if empty(l:items) | return | endif
  let l:keep = s:keep()
  let l:n = str2nr(trim(system(s:py() . ' go-excl ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:items)))))
  if l:n == 0 | return | endif
  let b:the_note_go.sel = []
  call s:changed(l:keep)
  echo abs(l:n) . ' 件を' . (l:n > 0 ? '分類不要にしました' : '未分類に戻しました') . '（u で取り消し）'
endfunction

" u: 文字を直したばかりなら Vim の取り消し。そうでなければ go の操作（分類・不要）を取り消す
function! s:undo() abort
  if undotree().seq_cur > b:the_note_go.opseq
    normal! u
    return
  endif
  if !s:fresh() | return | endif
  let l:keep = s:keep()
  echo trim(system(s:py() . ' undo ' . shellescape(the_note#call('dir'))))
  call s:changed(l:keep)
endfunction

" 試験用
function! the_note#go#t(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
