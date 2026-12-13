" go: 整理の状態。今のノートの画面のまま入る（文字も直せる）。もう一度 go か q で普通に戻る。
"   Tab 次・Space 選ぶ・v 続きを含むスレッド・V で行を選んで Space・Enter 分類先・x 分類不要・r 名前・u 取り消し・Esc 選択を消す
"   f 未分類 → 分類不要 → このノート・t スレッドで見る。この2つは、いくつものノートを連ねるので別の画面（読むだけ）。
"   そこで q を押すと、元のノートのその行へ（整理の状態のまま）。
" 選んだだけではノートを変えない。分類を決めたときに、名前の無い所には自動の名前で印を付ける。

highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b

let s:bar = ' Tab 次  Space 選ぶ  v スレッド  V 行  Enter 分類  x 不要  r 名前  u 戻す  f 未分類  t スレッド  Esc 選択を消す  q 出る '
let s:nkeys = ['<Tab>', '<S-Tab>', '<Space>', 'v', '<CR>', 'x', 'f', 't', 'r', 'u', '<Esc>', 'q']
let s:xkeys = ['<Space>', '<CR>']

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ---------------------------------------------------------------- 入る・出る

" ノートで go: そのノートの画面のまま整理の状態へ（もう一度 go か q で出る）
function! the_note#go#open() abort
  if exists('b:the_note_go')
    return s:quit()
  endif
  if !the_note#call('is_note', expand('%:p'))
    echo 'ノートの中で使います'
    return
  endif
  call s:enter_real({'view': 'note', 'chain': v:null, 'sel': []})
endfunction

" 今のノートのバッファで整理の状態に入る
function! s:enter_real(st) abort
  let b:the_note_go = extend(a:st, {'real': 1, 'id': expand('%:t:r'), 'tick': -1, 'opseq': undotree().seq_cur, 'items': []})
  let l:saved = {'n': {}, 'x': {}}
  for l:k in s:nkeys
    let l:saved.n[l:k] = maparg(l:k, 'n', 0, 1)
  endfor
  for l:k in s:xkeys
    let l:saved.x[l:k] = maparg(l:k, 'x', 0, 1)
  endfor
  let b:the_note_go_saved = l:saved
  let b:the_note_go_ls = &laststatus
  let b:the_note_go_stl = &l:statusline
  set laststatus=2
  call s:maps()
  augroup the_note_go_real
    autocmd! * <buffer>
    autocmd BufLeave <buffer> if !get(get(b:, 'the_note_go', {}), 'busy', 0) | call s:leave_real() | endif
    autocmd TextChanged,InsertLeave <buffer> call s:paint()
  augroup END
  call s:refresh()
endfunction

" 普通に戻す（キー・下のバー・色）
function! s:leave_real() abort
  if !exists('b:the_note_go') || !get(b:the_note_go, 'real', 0) | return | endif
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
  let &laststatus = b:the_note_go_ls
  let &l:statusline = b:the_note_go_stl
  call s:unpaint()
  augroup the_note_go_real
    autocmd! * <buffer>
  augroup END
  unlet b:the_note_go b:the_note_go_saved b:the_note_go_ls b:the_note_go_stl
endfunction

function! s:maps() abort
  nnoremap <buffer><silent><nowait> <Tab>   :call <SID>jump(1)<CR>
  nnoremap <buffer><silent><nowait> <S-Tab> :call <SID>jump(-1)<CR>
  nnoremap <buffer><silent><nowait> <Space> :call <SID>toggle()<CR>
  nnoremap <buffer><silent><nowait> v       :call <SID>chain()<CR>
  xnoremap <buffer><silent><nowait> <Space> :<C-u>call <SID>range(0)<CR>
  xnoremap <buffer><silent><nowait> <CR>    :<C-u>call <SID>range(1)<CR>
  nnoremap <buffer><silent><nowait> <CR>    :call <SID>classify()<CR>
  nnoremap <buffer><silent><nowait> x       :call <SID>exclude()<CR>
  nnoremap <buffer><silent><nowait> f       :call <SID>cycle()<CR>
  nnoremap <buffer><silent><nowait> t       :call <SID>toggle_chain()<CR>
  nnoremap <buffer><silent><nowait> r       :call <SID>name()<CR>
  nnoremap <buffer><silent><nowait> u       :call <SID>undo()<CR>
  nnoremap <buffer><silent><nowait> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent><nowait> q       :call <SID>quit()<CR>
endfunction

" 連ねた画面（未分類・分類不要・スレッド）を開く。読むだけ
function! s:open_view(st) abort
  let l:ft = &filetype
  if get(a:st, 'real', 0)
    call s:leave_real()
  endif
  silent! update
  noswapfile enew
  setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
  setlocal nonumber norelativenumber wrap linebreak breakindent
  let b:the_note_go = extend(a:st, {'real': 0})
  let b:the_note_go_ls = &laststatus
  set laststatus=2
  autocmd BufWipeout <buffer> let &laststatus = getbufvar(str2nr(expand('<abuf>')), 'the_note_go_ls', 1)
  " 色の付け方もノートと同じに
  let &l:filetype = l:ft !=# '' ? l:ft : 'markdown'
  call the_note#syntax(1)
  " ファイルの種類を決め直すと色の設定がやり直されるので、ノートと同じ色を最後にもう一度
  autocmd Syntax <buffer> call the_note#syntax(1)
  call s:maps()
  nnoremap <buffer><silent> go :call <SID>quit()<CR>
  for l:k in ['i', 'a', 'o', 'O', 'I', 'A', 'c', 'C', 's', 'S', 'd', 'D', 'p', 'P', 'R', '<C-r>', 'J', '.', 'gs']
    execute 'nnoremap <buffer><silent> ' . l:k . ' :echo "ここは読むだけです。q でノートのその行へ（そこで直せます）"<CR>'
  endfor
  call s:render({})
endfunction

" ---------------------------------------------------------------- 中身

" ノートの画面: 項目（ブロック）の位置を作り直す（直したらずれるので）
function! s:refresh() abort
  let l:st = b:the_note_go
  if !l:st.real | return s:render({}) | endif
  silent! update
  let l:out = system(s:py() . ' go ' . shellescape(the_note#call('dir')) . ' '
        \ . shellescape(json_encode({'id': l:st.id, 'view': 'note', 'chain': v:false, 'keep': 1})))
  try
    let l:r = json_decode(l:out)
  catch
    echohl ErrorMsg | echo '整理の状態を作れませんでした: ' . l:out[:200] | echohl None
    return
  endtry
  let l:yoff = the_note#call('yoff')
  let l:st.yoff = l:yoff
  let l:st.items = []
  for l:it in l:r.items
    let l:a = l:r.src[l:it.s - 1]
    let l:b = l:r.src[l:it.e - 1]
    call add(l:st.items, extend(copy(l:it), {'s': l:a[1] - l:yoff, 'e': l:b[1] - l:yoff}))
  endfor
  let l:st.tick = b:changedtick
  if l:st.chain is v:null | let l:st.chain = 0 | endif
  let l:st.tag = ''
  call s:status()
  call s:paint()
endfunction

function! s:fresh() abort
  if b:the_note_go.real && b:the_note_go.tick != b:changedtick
    call s:refresh()
  endif
endfunction

" 連ねた画面の中身を作り直す。keep: {'id', 'flnum'} の行にカーソル（無ければ今の所の元の行）
function! s:render(keep) abort
  let l:st = b:the_note_go
  let l:keep = a:keep
  let l:s0 = s:src(line('.'))
  let l:t0 = getline('.')
  if empty(l:keep) && type(l:s0) == v:t_list
    let l:keep = {'id': l:s0[0], 'flnum': l:s0[1]}
  endif
  let l:arg = {'id': l:st.id, 'view': l:st.view, 'chain': l:st.chain}
  let l:out = system(s:py() . ' go ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:arg)))
  try
    let l:r = json_decode(l:out)
  catch
    echohl ErrorMsg | echo '整理の画面を作れませんでした: ' . l:out[:200] | echohl None
    return
  endtry
  let l:st.src = l:r.src
  let l:st.items = l:r.items
  if l:st.chain is v:null | let l:st.chain = 0 | endif
  setlocal modifiable
  silent %delete _
  call setline(1, l:r.lines)
  setlocal nomodifiable nomodified
  let l:names = {'note': '', 'unc': '未分類', 'excl': '分類不要'}
  let l:st.tag = l:names[l:st.view] . (l:st.chain ? (l:st.view ==# 'note' ? '' : '・') . 'スレッド' : '')
  silent! execute 'file ' . fnameescape('整理: ［' . l:st.tag . '］' . l:r.title . ' ' . bufnr('%'))
  call s:status()
  call cursor(1, 1)
  if !empty(l:keep)
    let l:at = s:view_line(l:keep.id, l:keep.flnum)
    " 印が上に入ると、元の行は少し下へずれる。同じ文の行を近くで探す
    if l:at > 0 && getline(l:at) !=# l:t0
      for l:d in range(1, 6)
        let l:s = s:src(l:at + l:d)
        if type(l:s) == v:t_list && l:s[0] ==# l:keep.id && getline(l:at + l:d) ==# l:t0
          let l:at += l:d
          break
        endif
      endfor
    endif
    if l:at > 0
      call cursor(l:at, 1)
      normal! zz
    endif
  endif
  call s:paint()
endfunction

" 画面の行の元（ID, ファイルの行）。無ければ v:null
function! s:src(lnum) abort
  let l:st = b:the_note_go
  if l:st.real
    return [l:st.id, a:lnum + get(l:st, 'yoff', 0)]
  endif
  return get(get(l:st, 'src', []), a:lnum - 1, v:null)
endfunction

" ファイルの行（ID, 行）が出ている画面の行。無ければ、その行より前で一番近い行。それも無ければ 0
function! s:view_line(id, flnum) abort
  let l:st = b:the_note_go
  if l:st.real
    return a:id ==# l:st.id ? max([1, a:flnum - get(l:st, 'yoff', 0)]) : 0
  endif
  let l:best = 0
  for l:j in range(len(l:st.src))
    let l:s = l:st.src[l:j]
    if type(l:s) == v:t_list && l:s[0] ==# a:id
      if l:s[1] == a:flnum | return l:j + 1 | endif
      if l:s[1] < a:flnum | let l:best = l:j + 1 | endif
    endif
  endfor
  return l:best
endfunction

function! s:item_at(lnum) abort
  for l:it in b:the_note_go.items
    if l:it.s <= a:lnum && a:lnum <= l:it.e | return l:it | endif
  endfor
  return {}
endfunction

" ---------------------------------------------------------------- 動く・選ぶ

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
  if empty(l:it) | return | endif
  call cursor(l:it.s, 1)
endfunction

" 選んだもの: [{'kind': block|note|group|line, 'id', 'k'}]。同じものは二重にしない
function! s:key(x) abort
  return a:x.kind . ':' . a:x.id . ':' . a:x.k
endfunction

function! s:has(x) abort
  return index(map(copy(b:the_note_go.sel), 's:key(v:val)'), s:key(a:x)) >= 0
endfunction

function! s:add(x) abort
  if !s:has(a:x) | call add(b:the_note_go.sel, a:x) | endif
endfunction

function! s:drop(x) abort
  call filter(b:the_note_go.sel, 's:key(v:val) !=# s:key(a:x)')
endfunction

function! s:of_item(it) abort
  return {'kind': a:it.kind, 'id': a:it.id, 'k': a:it.k}
endfunction

function! s:toggle() abort
  call s:fresh()
  let l:it = s:item_at(line('.'))
  if empty(l:it) | return | endif
  let l:x = s:of_item(l:it)
  if s:has(l:x)
    call s:drop(l:x)
  else
    call s:add(l:x)
  endif
  call s:after_sel()
endfunction

" v: 続きを含むスレッド全体（ほかの日のブロックも）
function! s:chain() abort
  call s:fresh()
  let l:it = s:item_at(line('.'))
  if empty(l:it) | return | endif
  let l:xs = l:it.kind ==# 'block' ? map(copy(l:it.chain), '{"kind": "block", "id": v:val[0], "k": v:val[1]}') : [s:of_item(l:it)]
  let l:all = len(filter(copy(l:xs), 's:has(v:val)')) == len(l:xs)
  for l:x in l:xs
    if l:all | call s:drop(l:x) | else | call s:add(l:x) | endif
  endfor
  call s:after_sel()
endfunction

" V で選んだ行: 項目の全部なら項目、一部なら最初の文の行（分類のときに、そこへ印）
function! s:range(go) abort
  call s:fresh()
  let [l:a, l:b] = [line("'<"), line("'>")]
  for l:it in b:the_note_go.items
    if l:it.e < l:a || l:it.s > l:b | continue | endif
    if l:a <= l:it.s && l:it.e <= l:b
      call s:add(s:of_item(l:it))
      continue
    endif
    for l:j in range(max([l:a, l:it.s]), min([l:b, l:it.e]))
      let l:s = s:src(l:j)
      if type(l:s) == v:t_list && getline(l:j) =~# '\S' && getline(l:j) !~# '^\%(---\|-\)$'
        if l:s[1] == l:it.k
          call s:add(s:of_item(l:it))
        else
          call s:add({'kind': 'line', 'id': l:s[0], 'k': l:s[1]})
        endif
        break
      endif
    endfor
  endfor
  call s:after_sel()
  if a:go | call s:classify() | endif
endfunction

function! s:clear() abort
  let b:the_note_go.sel = []
  call s:after_sel()
endfunction

function! s:status() abort
  let l:st = b:the_note_go
  let &l:statusline = '%#Normal# 整理' . (get(l:st, 'tag', '') !=# '' ? '［' . l:st.tag . '］' : '') . ' ｜' . s:bar
        \ . (len(l:st.sel) ? '｜ 選択 ' . len(l:st.sel) . ' ' : '') . '%='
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

" 選んだ所に背景の色（項目は全部の行、行の選択はその行から項目の終わりか次の印まで）
function! s:paint() abort
  if !exists('b:the_note_go') | return | endif
  let l:st = b:the_note_go
  if l:st.real && l:st.tick != b:changedtick
    " 直したら項目の位置がずれるので、作り直してから（作り直しの中でまたここに来る）
    if mode() ==# 'n' | call s:refresh() | endif
    return
  endif
  call s:unpaint()
  let l:lines = []
  for l:x in l:st.sel
    if l:x.kind ==# 'line'
      let l:at = s:view_line(l:x.id, l:x.k)
      if l:at <= 0 | continue | endif
      let l:it = s:item_at(l:at)
      let l:end = empty(l:it) ? l:at : l:it.e
      for l:j in range(l:at, l:end)
        if l:j > l:at && getline(l:j) =~# '^###\s' | break | endif
        call add(l:lines, l:j)
      endfor
      continue
    endif
    for l:it in l:st.items
      if l:it.id ==# l:x.id && l:it.k == l:x.k && l:it.kind ==# l:x.kind
        call extend(l:lines, range(l:it.s, l:it.e))
      endif
    endfor
  endfor
  for l:j in range(0, len(l:lines) - 1, 8)
    call matchaddpos('TheNoteGoSel', l:lines[l:j : l:j + 7], 5)
  endfor
endfunction

" ---------------------------------------------------------------- 操作

function! s:targets() abort
  call s:fresh()
  let l:sel = b:the_note_go.sel
  if empty(l:sel)
    let l:it = s:item_at(line('.'))
    if empty(l:it) | return [] | endif
    let l:sel = [s:of_item(l:it)]
  endif
  " 行の選択は、分類のときに印を付ける所（名前の無い行は自動の名前）
  return map(copy(l:sel), '[v:val.kind ==# "line" ? "block" : v:val.kind, v:val.id, v:val.k]')
endfunction

" Enter: 分類先を選ぶ画面（グループを探す・階層を動く・Space で複数・新しいグループ）。決めても、やめても、この画面に戻る
function! s:classify() abort
  let l:items = s:targets()
  if empty(l:items) | return | endif
  silent! update
  let l:buf = bufnr('%')
  let b:the_note_go.busy = 1   " 分類先の画面（浮かべた端末）に移っても、整理の状態のまま
  let l:state = {'kind': 'dest', 'mode': 'input', 'act': 'group', 'sel': [],
        \ 'dest': {'op': 'classify', 'items': l:items, 'from': '', 'stack': [], 'back': v:null, 'sel': [], 'review': v:false}}
  let l:ctx = {'act': 'group', 'buf': l:buf, 'lnum': line('.'), 'flnum': line('.'), 'self': '',
        \ 'state': l:state, 'after': function('s:back', [l:buf])}
  call the_note#browse#start('blocks', the_note#call('dir'), '', 0, 0, l:ctx)
endfunction

" 分類先の画面から戻ったとき（決めたら選択を消す）
function! s:back(buf, done) abort
  let l:st = getbufvar(a:buf, 'the_note_go', {})
  if !empty(l:st) | let l:st.busy = 0 | endif
  if bufnr('%') != a:buf || !exists('b:the_note_go') | return | endif
  if a:done | let b:the_note_go.sel = [] | endif
  call s:changed()
endfunction

" ファイルを変えたあと: 作り直す
function! s:changed() abort
  if b:the_note_go.real
    silent! checktime
    call s:refresh()
    let b:the_note_go.opseq = undotree().seq_cur
  else
    call s:render({})
  endif
endfunction

function! s:exclude() abort
  let l:items = s:targets()
  if empty(l:items) | return | endif
  silent! update
  let l:n = str2nr(trim(system(s:py() . ' go-excl ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:items)))))
  if l:n == 0
    echo 'ブロックではないので、分類不要にできません'
    return
  endif
  let b:the_note_go.sel = []
  call s:changed()
  echo abs(l:n) . ' 件を' . (l:n > 0 ? '分類不要にしました' : '未分類に戻しました') . '（u で取り消し）'
endfunction

" f: 未分類 → 分類不要 → このノート
function! s:cycle() abort
  let l:st = b:the_note_go
  let l:next = {'note': 'unc', 'unc': 'excl', 'excl': 'note'}[l:st.view]
  if l:next ==# 'note' && !l:st.chain
    return s:to_note(l:st, v:null)
  endif
  let l:st.view = l:next
  if l:st.real
    return s:open_view(l:st)
  endif
  call s:render({})
  call cursor(1, 1)
endfunction

" t: スレッドで見る ⇔ 戻す（覚えておく）
function! s:toggle_chain() abort
  let l:st = b:the_note_go
  let l:s = s:src(line('.'))
  let l:st.chain = !l:st.chain
  if l:st.view ==# 'note' && !l:st.chain
    return s:to_note(l:st, l:s)
  endif
  if l:st.real
    call s:open_view(l:st)
  else
    call s:render(type(l:s) == v:t_list ? {'id': l:s[0], 'flnum': l:s[1]} : {})
  endif
endfunction

" 連ねた画面から、ノートの画面（整理の状態のまま）へ。at: [ID, ファイルの行]
function! s:to_note(st, at) abort
  let l:id = type(a:at) == v:t_list ? a:at[0] : a:st.id
  let l:sel = a:st.sel
  call the_note#call('open', l:id)
  call s:enter_real({'view': 'note', 'chain': 0, 'sel': l:sel})
  if type(a:at) == v:t_list
    call cursor(max([1, a:at[1] - the_note#call('yoff')]), 1)
    normal! zz
  endif
endfunction

" r: 名前を付ける・変える（カーソルの行。名前の無い所なら、その行に印）
function! s:name() abort
  call s:fresh()
  let l:s = s:src(line('.'))
  if type(l:s) != v:t_list | return | endif
  let l:it = s:item_at(line('.'))
  if empty(l:it) || l:it.kind !=# 'block' | return | endif
  let l:k = l:s[1] <= l:it.k ? l:it.k : l:s[1]
  silent! update
  call system(s:py() . ' undo-snap ' . shellescape(the_note#call('dir')))
  call the_note#call('block_name', l:s[0], l:k, 1)
  if b:the_note_go.real
    call s:changed()
  else
    call s:render({'id': l:s[0], 'flnum': l:k + 1})
  endif
endfunction

" u: 文字を直したばかりなら Vim の取り消し。そうでなければ整理の操作（分類・不要・名前）を取り消す
function! s:undo() abort
  let l:st = b:the_note_go
  if l:st.real && undotree().seq_cur > l:st.opseq
    normal! u
    return
  endif
  silent! update
  echo trim(system(s:py() . ' undo ' . shellescape(the_note#call('dir'))))
  call s:changed()
endfunction

" q: ノートの画面なら普通に戻る。連ねた画面なら、ノートのその行へ（整理の状態のまま）
function! s:quit() abort
  let l:st = b:the_note_go
  if l:st.real
    call s:leave_real()
    echo ''
    return
  endif
  let l:s = s:src(line('.'))
  let l:st.view = 'note'
  let l:st.chain = 0
  call s:to_note(l:st, l:s)
endfunction

" 試験用: go の中の部品を呼ぶ
function! the_note#go#t(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
