" go: 整理モード。押しても画面は何も変わらない（全文・カーソル・スクロール・編集もそのまま）。もう一度 go で普通に戻る。
" ほかのノートへ移っても go のまま（選んだものは持ち越さない）。下に「go ｜ 時系列」。
"   Tab / Shift+Tab ブロックを移る・Space ブロックを選ぶ ⇔ 外す・v / V で選んで Space（選んだ所に足す）
"   c 分類（選んだもの、v / V の範囲、何も無ければカーソルのブロック）・x 分類不要 ⇔ 戻す・Esc 選択を消す・u 取り消し
"   名前は今までの ga。インサートモードは何も変えない。
" 一部の範囲を分類したときは、範囲の頭の行に印を付け（本文は分けない・改行しない）、
" 範囲の文と開始の文字の位置を .the-note/ranges.json に残す（行番号でなく文で探し直す）。

highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b

let s:bar = 'Tab 移動 Space 選ぶ v→Space 足す c 分類 x 不要 Esc 解除 u 戻す ga 名前 go 終了'
let s:nkeys = ['<Tab>', '<S-Tab>', '<Space>', 'c', 'x', '<Esc>', 'u']
let s:xkeys = ['<Space>', 'c', 'x']

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ---------------------------------------------------------------- 入る・出る

" go: 整理モードの開始 ⇔ 終了（全部のノートで）
function! the_note#go#open() abort
  if get(g:, 'the_note_go_on', 0)
    let g:the_note_go_on = 0
    for l:b in range(1, bufnr('$'))
      if bufexists(l:b) && !empty(getbufvar(l:b, 'the_note_go', {}))
        if l:b == bufnr('%') | call s:detach() | endif
      endif
    endfor
    augroup the_note_go
      autocmd!
    augroup END
    call s:hide()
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
    autocmd BufLeave *.md if exists('b:the_note_go') && !get(b:the_note_go, 'busy', 0) | call s:detach() | endif
    autocmd VimResized * if exists('b:the_note_go') | call s:show() | endif
  augroup END
  call s:attach()
endfunction

" 今のノートに go のキーと下の表示を付ける（画面はそのまま）
function! s:attach() abort
  if exists('b:the_note_go') | return | endif
  let b:the_note_go = {'id': expand('%:t:r'), 'sel': [], 'items': [], 'tick': -1, 'busy': 0,
        \ 'opseq': undotree().seq_cur, 'order': get(g:, 'the_note_go_order', 'time')}
  let l:saved = {'n': {}, 'x': {}}
  for l:k in s:nkeys
    let l:saved.n[l:k] = maparg(l:k, 'n', 0, 1)
  endfor
  for l:k in s:xkeys
    let l:saved.x[l:k] = maparg(l:k, 'x', 0, 1)
  endfor
  let b:the_note_go_saved = l:saved
  nnoremap <buffer><silent><nowait> <Tab>   :call <SID>jump(1)<CR>
  nnoremap <buffer><silent><nowait> <S-Tab> :call <SID>jump(-1)<CR>
  nnoremap <buffer><silent><nowait> <Space> :call <SID>toggle()<CR>
  nnoremap <buffer><silent><nowait> c       :call <SID>classify(0)<CR>
  nnoremap <buffer><silent><nowait> x       :call <SID>exclude(0)<CR>
  nnoremap <buffer><silent><nowait> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent><nowait> u       :call <SID>undo()<CR>
  xnoremap <buffer><silent><nowait> <Space> :<C-u>call <SID>add_range()<CR>
  xnoremap <buffer><silent><nowait> c       :<C-u>call <SID>classify(1)<CR>
  xnoremap <buffer><silent><nowait> x       :<C-u>call <SID>exclude(1)<CR>
  augroup the_note_go_buf
    autocmd! * <buffer>
    autocmd TextChanged,InsertLeave <buffer> call s:paint()
  augroup END
  call s:status()
endfunction

" キーと下の表示を元に戻す（選んだものは捨てる）
function! s:detach() abort
  if !exists('b:the_note_go') | return | endif
  for l:k in s:nkeys
    silent! execute 'nunmap <buffer> ' . l:k
    let l:m = get(b:the_note_go_saved.n, l:k, {})
    if !empty(l:m) && get(l:m, 'buffer', 0) | call mapset('n', 0, l:m) | endif
  endfor
  for l:k in s:xkeys
    silent! execute 'xunmap <buffer> ' . l:k
    let l:m = get(b:the_note_go_saved.x, l:k, {})
    if !empty(l:m) && get(l:m, 'buffer', 0) | call mapset('x', 0, l:m) | endif
  endfor
  call s:unpaint()
  call s:hide()
  augroup the_note_go_buf
    autocmd! * <buffer>
  augroup END
  unlet b:the_note_go b:the_note_go_saved
endfunction

" いちばん下のコマンドの行の左に出す（窓の高さは変わらない。ほかの知らせのあとは、少し止まると戻る）
" いちばん下の行に、ポップアップの窓で出す（メッセージや画面の書き直しで消えない。go の間ずっと）
function! s:show() abort
  if !exists('b:the_note_go') | return | endif
  let l:t = get(b:the_note_go, 'bar', '')
  let l:opt = {'line': &lines, 'col': 1, 'minwidth': &columns, 'maxwidth': &columns, 'highlight': 'Normal', 'zindex': 1}
  if get(g:, 'the_note_go_pop', 0) && !empty(popup_getpos(g:the_note_go_pop))
    call popup_settext(g:the_note_go_pop, l:t)
    call popup_move(g:the_note_go_pop, l:opt)
  else
    let g:the_note_go_pop = popup_create(l:t, l:opt)
  endif
endfunction

function! s:hide() abort
  if get(g:, 'the_note_go_pop', 0) | call popup_close(g:the_note_go_pop) | endif
  let g:the_note_go_pop = 0
endfunction

function! s:status() abort
  let l:st = b:the_note_go
  let l:n = len(l:st.sel)
  let l:t = 'go｜' . (l:st.order ==# 'thread' ? 'スレッド優先' : '時系列') . (l:n ? '｜選択 ' . l:n : '') . '｜' . s:bar
  let b:the_note_go.bar = l:t
  call s:show()
endfunction

" ---------------------------------------------------------------- ブロックの位置（直したら作り直す）

function! s:refresh() abort
  let l:st = b:the_note_go
  silent! update
  let l:out = system(s:py() . ' go ' . shellescape(the_note#call('dir')) . ' '
        \ . shellescape(json_encode({'id': l:st.id, 'view': 'note', 'chain': v:false})))
  try
    let l:r = json_decode(l:out)
  catch
    return
  endtry
  let l:yoff = the_note#call('yoff')
  let l:st.items = []
  for l:it in l:r.items
    let l:a = l:r.src[l:it.s - 1]
    let l:b = l:r.src[l:it.e - 1]
    call add(l:st.items, {'s': l:a[1] - l:yoff, 'e': l:b[1] - l:yoff, 'id': l:it.id, 'k': l:it.k})
  endfor
  let l:st.yoff = l:yoff
  let l:st.tick = b:changedtick
endfunction

function! s:fresh() abort
  if b:the_note_go.tick != b:changedtick | call s:refresh() | endif
endfunction

function! s:item_at(lnum) abort
  for l:it in b:the_note_go.items
    if l:it.s <= a:lnum && a:lnum <= l:it.e | return l:it | endif
  endfor
  return {}
endfunction

" ---------------------------------------------------------------- 動く・選ぶ

" Tab / Shift+Tab: 次・前のブロックの頭へ
function! s:jump(dir) abort
  call s:fresh()
  let l:items = b:the_note_go.items
  if empty(l:items) | return | endif
  let l:cur = line('.')
  if a:dir > 0
    let l:to = filter(copy(l:items), 'v:val.s > l:cur')
    let l:it = empty(l:to) ? {} : l:to[0]
  else
    let l:here = s:item_at(l:cur)
    let l:to = filter(copy(l:items), 'v:val.s < (empty(l:here) ? l:cur : l:here.s)')
    let l:it = empty(l:to) ? {} : l:to[-1]
  endif
  if !empty(l:it) | call cursor(l:it.s, 1) | endif
endfunction

" 選んだもの: ブロック {'kind': 'block', 's', 'e', 'k'} か範囲 {'kind': 'range', 'l1', 'c1', 'l2', 'c2', 'text'}（行は画面の行・桁はバイト 1 から）
" Space: カーソルのブロックを選ぶ ⇔ 外す
function! s:toggle() abort
  call s:fresh()
  let l:it = s:item_at(line('.'))
  if empty(l:it) | return | endif
  let l:sel = b:the_note_go.sel
  let l:i = index(map(copy(l:sel), 'v:val.kind ==# "block" ? v:val.k : -1'), l:it.k)
  if l:i >= 0
    call remove(l:sel, l:i)
  else
    call add(l:sel, {'kind': 'block', 's': l:it.s, 'e': l:it.e, 'k': l:it.k})
  endif
  call s:after_sel()
endfunction

" 今の v / V の範囲
function! s:vrange() abort
  let [l:l1, l:c1] = [line("'<"), col("'<")]
  let [l:l2, l:c2] = [line("'>"), col("'>")]
  if visualmode() ==# 'V'
    let [l:c1, l:c2] = [1, max([1, len(getline(l:l2))])]
  else
    let l:c2 = min([l:c2 + len(matchstr(getline(l:l2)[l:c2 - 1 :], '^.')) - 1, len(getline(l:l2))])
  endif
  let l:lines = getline(l:l1, l:l2)
  if empty(l:lines) | return {} | endif
  let l:lines[-1] = strpart(l:lines[-1], 0, l:c2)
  let l:lines[0] = strpart(l:lines[0], l:c1 - 1)
  let l:text = join(l:lines, "\n")
  if l:text !~# '\S' | return {} | endif
  return {'kind': 'range', 'l1': l:l1, 'c1': l:c1, 'l2': l:l2, 'c2': l:c2, 'text': l:text}
endfunction

" v / V の中で Space: 範囲を選んだものに足して、普通のカーソルに戻る
function! s:add_range() abort
  let l:r = s:vrange()
  if empty(l:r) | return | endif
  call add(b:the_note_go.sel, l:r)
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
    if l:m.group ==# 'TheNoteGoSel' | call matchdelete(l:m.id) | endif
  endfor
endfunction

" 選んだ所に背景の色（ブロックは全部の行、範囲は選んだ文字だけ）
function! s:paint() abort
  if !exists('b:the_note_go') | return | endif
  call s:unpaint()
  let l:pos = []
  for l:x in b:the_note_go.sel
    if l:x.kind ==# 'block'
      call extend(l:pos, range(l:x.s, l:x.e))
      continue
    endif
    for l:l in range(l:x.l1, l:x.l2)
      let l:a = l:l == l:x.l1 ? l:x.c1 : 1
      let l:b = l:l == l:x.l2 ? l:x.c2 : len(getline(l:l))
      if l:b >= l:a | call add(l:pos, [l:l, l:a, l:b - l:a + 1]) | endif
    endfor
  endfor
  for l:j in range(0, len(l:pos) - 1, 8)
    call matchaddpos('TheNoteGoSel', l:pos[l:j : l:j + 7], 5)
  endfor
endfunction

" ---------------------------------------------------------------- 分類・分類不要

" 対象: 選んだもの＋今の v / V の範囲。何も無ければカーソルのブロック
function! s:targets(visual) abort
  call s:fresh()
  let l:sel = copy(b:the_note_go.sel)
  if a:visual
    let l:r = s:vrange()
    if !empty(l:r) | call add(l:sel, l:r) | endif
  endif
  if empty(l:sel)
    let l:it = s:item_at(line('.'))
    if !empty(l:it) | call add(l:sel, {'kind': 'block', 's': l:it.s, 'e': l:it.e, 'k': l:it.k}) | endif
  endif
  return l:sel
endfunction

" 範囲の頭の行（ファイルの行）: 文の無い行は飛ばす。その行が印のすぐ下の最初の文なら、その印の行
function! s:range_head(x) abort
  let l:yoff = b:the_note_go.yoff
  let l:lines = the_note#lines()
  let l:l = a:x.l1
  while l:l < a:x.l2 && get(l:lines, l:l - 1 + 0, '') !~# '\S'
    let l:l += 1
  endwhile
  let l:full = the_note#call('full_lines', bufnr('%'))
  let l:k = l:l + l:yoff
  if the_note#call('mark_text', get(l:full, l:k - 1, '')) !=# '' | return l:k | endif
  let l:j = l:k - 2
  while l:j >= 0 && (l:full[l:j] !~# '\S' || the_note#call('in_meta', l:full, l:j))
    if the_note#call('mark_text', l:full[l:j]) !=# '' | return l:j + 1 | endif
    let l:j -= 1
  endwhile
  if l:j >= 0 && the_note#call('mark_text', l:full[l:j]) !=# '' | return l:j + 1 | endif
  return l:k
endfunction

" c: 分類先へ（既存の分類先の画面）。決めたら選択を消して go に戻る、やめたら選択はそのまま
function! s:classify(visual) abort
  let l:sel = s:targets(a:visual)
  if empty(l:sel) | return | endif
  silent! update
  let l:id = b:the_note_go.id
  let l:items = []
  let l:ranges = []
  for l:x in l:sel
    if l:x.kind ==# 'block'
      call add(l:items, ['block', l:id, l:x.k])
    else
      let l:k = s:range_head(l:x)
      call add(l:items, ['block', l:id, l:k])
      call add(l:ranges, {'head': get(the_note#call('full_lines', bufnr('%')), l:k - 1, ''), 'k': l:k, 'text': l:x.text, 'col': l:x.c1})
    endif
  endfor
  let l:buf = bufnr('%')
  let b:the_note_go.busy = 1   " 分類先（浮かべた端末）に移っても、go のまま
  let l:state = {'kind': 'dest', 'mode': 'input', 'act': 'group', 'sel': [],
        \ 'dest': {'op': 'classify', 'items': l:items, 'from': '', 'stack': [], 'back': v:null, 'sel': [], 'review': v:false}}
  let l:ctx = {'act': 'group', 'buf': l:buf, 'lnum': line('.'), 'flnum': line('.'), 'self': '',
        \ 'state': l:state, 'after': function('s:back', [l:buf, l:id, l:ranges, s:keep()])}
  call the_note#browse#start('blocks', the_note#call('dir'), '', 0, 0, l:ctx)
endfunction

" 分類先から戻ったとき
function! s:back(buf, id, ranges, view, done) abort
  let l:st = getbufvar(a:buf, 'the_note_go', {})
  if !empty(l:st) | let l:st.busy = 0 | endif
  if bufnr('%') != a:buf || !exists('b:the_note_go') | return | endif
  if a:done
    call s:save_ranges(a:id, a:ranges)
    let b:the_note_go.sel = []
  endif
  call s:changed(a:view)
endfunction

" 一部の範囲を分類したとき: 頭の印の名前ごとに、範囲の文と開始の桁を残す
function! s:save_ranges(id, ranges) abort
  if empty(a:ranges) | return | endif
  let l:full = the_note#call('read', a:id)
  let l:p = the_note#call('dir') . '/.the-note/ranges.json'
  try
    let l:all = json_decode(join(readfile(l:p), ''))
  catch
    let l:all = {}
  endtry
  if type(l:all) != v:t_dict | let l:all = {} | endif
  for l:r in a:ranges
    " 頭の行は、印が入って少しずれている。文で探し直し、そのすぐ上の印を使う
    let l:k = the_note#call('find_line', l:full, l:r.k, l:r.head)
    let l:name = the_note#call('mark_text', get(l:full, l:k - 1, ''))
    let l:j = l:k - 2
    while l:name ==# '' && l:j >= 0
      let l:name = the_note#call('mark_text', l:full[l:j])
      if l:full[l:j] =~# '\S' && !the_note#call('in_meta', l:full, l:j) && l:name ==# '' | break | endif
      let l:j -= 1
    endwhile
    if l:name ==# '' | continue | endif
    let l:all[a:id . '#' . the_note#call('anchor_key', l:name)] = {'text': l:r.text, 'col': l:r.col}
  endfor
  call mkdir(fnamemodify(l:p, ':h'), 'p')
  call writefile([json_encode(l:all)], l:p)
endfunction

" 今の位置と、カーソルの文・画面の一番上の文（変える前に覚える）
function! s:keep() abort
  let l:v = winsaveview()
  return extend(l:v, {'text': getline(l:v.lnum), 'toptext': getline(l:v.topline)})
endfunction

" ファイルを変えたあと: 読み直す（画面の位置はそのまま）
function! s:changed(...) abort
  let l:view = a:0 ? a:1 : s:keep()
  let l:text = remove(l:view, 'text')
  call remove(l:view, 'toptext')
  silent! checktime
  " 印が入ると、同じ文は少し下へずれる。カーソルの文と、画面の一番上の文を探し直す
  let l:all = getline(1, '$')
  let l:to = the_note#call('find_line', l:all, l:view.lnum, l:text)
  " カーソルの文が画面の同じ高さに見えるように、一番上もカーソルと同じだけずらす
  let l:view.topline = max([1, l:view.topline + l:to - l:view.lnum])
  let l:view.lnum = l:to
  call winrestview(l:view)
  call s:refresh()
  let b:the_note_go.opseq = undotree().seq_cur
  call s:after_sel()
endfunction

" x: 分類不要 ⇔ 戻す（範囲を選んでいれば範囲だけ、そうでなければブロックごと）
function! s:exclude(visual) abort
  let l:sel = s:targets(a:visual)
  if empty(l:sel) | return | endif
  silent! update
  let l:id = b:the_note_go.id
  let l:items = map(copy(l:sel), 'v:val.kind ==# "block" ? ["block", l:id, v:val.k] : ["range", l:id, v:val.l1 + b:the_note_go.yoff, v:val.text]')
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
  silent! update
  let l:keep = s:keep()
  echo trim(system(s:py() . ' undo ' . shellescape(the_note#call('dir'))))
  call s:changed(l:keep)
endfunction

" 試験用
function! the_note#go#t(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
