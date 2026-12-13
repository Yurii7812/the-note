" go: 今のノートを縮めた一覧（読み返す画面）。本文は1ブロック4行まで（残りは「+12行」）。スレッドは名前と件数の下に。
"   ↑↓ 文章を移る・→ 全文・← 4行に戻す・z 全部を全文 ⇔ 4行・o 時系列 ⇔ スレッド優先・Enter 元の文章の所へ・q 閉じる
" 元のノートは変えない。並び順と4行の設定は覚えておく。

let s:bar = ' ↑↓ 移動  ←→ 開閉  z 全文  o 並び順  Space 選ぶ  c 分類  x 不要  r 名前  u 戻す  Enter 元の所へ  q 閉じる '
highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ノートで go
function! the_note#go#open() abort
  if exists('b:the_note_go')
    return s:quit()
  endif
  if !the_note#call('is_note', expand('%:p'))
    echo 'ノートの中で使います'
    return
  endif
  silent! update
  let l:id = expand('%:t:r')
  let l:from = {'buf': bufnr('%'), 'flnum': line('.') + the_note#call('yoff'), 'view': winsaveview()}
  let l:ft = &filetype
  noswapfile enew
  setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile nomodifiable
  setlocal nonumber norelativenumber wrap linebreak breakindent
  let b:the_note_go = {'id': l:id, 'from': l:from, 'opened': {}, 'entries': [], 'sel': []}
  let b:the_note_go_ls = &laststatus
  set laststatus=2
  autocmd BufWipeout <buffer> let &laststatus = getbufvar(str2nr(expand('<abuf>')), 'the_note_go_ls', 1)
  " 色の付け方はノートと同じ
  let &l:filetype = l:ft !=# '' ? l:ft : 'markdown'
  call the_note#syntax(1)
  autocmd Syntax <buffer> call the_note#syntax(1)
  nnoremap <buffer><silent><nowait> <Down>  :call <SID>move(1)<CR>
  nnoremap <buffer><silent><nowait> <Up>    :call <SID>move(-1)<CR>
  nnoremap <buffer><silent><nowait> j       :call <SID>move(1)<CR>
  nnoremap <buffer><silent><nowait> k       :call <SID>move(-1)<CR>
  nnoremap <buffer><silent><nowait> <Right> :call <SID>open(1)<CR>
  nnoremap <buffer><silent><nowait> <Left>  :call <SID>open(0)<CR>
  nnoremap <buffer><silent><nowait> l       :call <SID>open(1)<CR>
  nnoremap <buffer><silent><nowait> h       :call <SID>open(0)<CR>
  nnoremap <buffer><silent><nowait> z       :call <SID>all()<CR>
  nnoremap <buffer><silent><nowait> o       :call <SID>order()<CR>
  nnoremap <buffer><silent><nowait> <CR>    :call <SID>jump()<CR>
  nnoremap <buffer><silent><nowait> <Space> :call <SID>toggle()<CR>
  nnoremap <buffer><silent><nowait> c       :call <SID>classify()<CR>
  nnoremap <buffer><silent><nowait> x       :call <SID>exclude()<CR>
  nnoremap <buffer><silent><nowait> r       :call <SID>name()<CR>
  nnoremap <buffer><silent><nowait> u       :call <SID>undo()<CR>
  nnoremap <buffer><silent><nowait> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent><nowait> q       :call <SID>quit()<CR>
  nnoremap <buffer><silent><nowait> go      :call <SID>quit()<CR>
  call s:render({}, l:from.flnum)
endfunction

" 一覧を作り直す。opt: 並び順・4行の切り替え。at: このファイルの行の文章を選ぶ（無ければ今の文章のまま）
function! s:render(opt, ...) abort
  let l:st = b:the_note_go
  let l:cur = a:0 ? {} : s:entry_at(line('.'))
  let l:arg = extend({'id': l:st.id, 'opened': keys(l:st.opened)}, a:opt)
  let l:out = system(s:py() . ' go-list ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:arg)))
  try
    let l:r = json_decode(l:out)
  catch
    echohl ErrorMsg | echo 'go を作れませんでした: ' . l:out[:200] | echohl None
    return
  endtry
  let l:st.entries = l:r.entries
  let l:st.order = l:r.order
  let l:st.limit = l:r.limit
  setlocal modifiable
  silent %delete _
  call setline(1, ['go｜' . (l:r.order ==# 'thread' ? 'スレッド優先' : '時系列') . (l:r.limit ? '' : '・全文'), ''] + l:r.lines)
  setlocal nomodifiable nomodified
  let l:st.top = 2
  silent! execute 'file ' . fnameescape('go: ' . l:r.title . ' ' . bufnr('%'))
  call s:status()
  " 選ぶ文章: 開いたときはカーソルの所の文章、切り替えたときは同じ文章
  let l:e = {}
  if a:0
    for l:x in l:st.entries
      if l:x.k <= a:1 | let l:e = l:x | endif
    endfor
  elseif !empty(l:cur)
    let l:e = get(filter(copy(l:st.entries), 'v:val.id ==# l:cur.id && v:val.k == l:cur.k'), 0, {})
  endif
  if empty(l:e) && !empty(l:st.entries) | let l:e = l:st.entries[0] | endif
  if !empty(l:e)
    call cursor(l:e.s + l:st.top, 1)
    if a:0
      normal! zz
    endif
  endif
  call s:paint()
endfunction

function! s:status() abort
  let l:n = len(b:the_note_go.sel)
  let &l:statusline = '%#Normal#' . s:bar . (l:n ? '｜ 選択 ' . l:n . ' ' : '') . '%='
endfunction

" ---------------------------------------------------------------- 分類（選ぶ・分類先・不要・名前・取り消し）

function! s:skey(e) abort
  return a:e.id . ':' . a:e.k
endfunction

" Space: 選ぶ ⇔ 外す（離れた所もいくつでも）
function! s:toggle() abort
  let l:e = s:entry_at(line('.'))
  if empty(l:e) | return | endif
  let l:sel = b:the_note_go.sel
  let l:i = index(l:sel, s:skey(l:e))
  if l:i >= 0
    call remove(l:sel, l:i)
  else
    call add(l:sel, s:skey(l:e))
  endif
  call s:status()
  call s:paint()
endfunction

function! s:clear() abort
  let b:the_note_go.sel = []
  call s:status()
  call s:paint()
endfunction

" 選んだ文章に背景の色
function! s:paint() abort
  for l:m in getmatches()
    if l:m.group ==# 'TheNoteGoSel' | call matchdelete(l:m.id) | endif
  endfor
  let l:st = b:the_note_go
  let l:lines = []
  for l:e in l:st.entries
    if index(l:st.sel, s:skey(l:e)) >= 0
      call extend(l:lines, range(l:e.s + l:st.top, l:e.e + l:st.top))
    endif
  endfor
  for l:j in range(0, len(l:lines) - 1, 8)
    call matchaddpos('TheNoteGoSel', l:lines[l:j : l:j + 7], 5)
  endfor
endfunction

" 選んだもの（無ければ今の文章）: [['block', ID, 行]]
function! s:targets() abort
  let l:sel = copy(b:the_note_go.sel)
  if empty(l:sel)
    let l:e = s:entry_at(line('.'))
    if empty(l:e) | return [] | endif
    let l:sel = [s:skey(l:e)]
  endif
  return map(l:sel, '["block", split(v:val, ":")[0], str2nr(split(v:val, ":")[1])]')
endfunction

" c: 分類先へ（グループを探す・階層を動く・Space で複数・新しいグループ）。名前の無い所は自動の名前で印。決めてもやめても go に戻る
function! s:classify() abort
  let l:items = s:targets()
  if empty(l:items) | return | endif
  let l:buf = bufnr('%')
  let l:state = {'kind': 'dest', 'mode': 'input', 'act': 'group', 'sel': [],
        \ 'dest': {'op': 'classify', 'items': l:items, 'from': '', 'stack': [], 'back': v:null, 'sel': [], 'review': v:false}}
  let l:ctx = {'act': 'group', 'buf': l:buf, 'lnum': line('.'), 'flnum': line('.'), 'self': '',
        \ 'state': l:state, 'after': function('s:back', [l:buf])}
  call the_note#browse#start('blocks', the_note#call('dir'), '', 0, 0, l:ctx)
endfunction

function! s:back(buf, done) abort
  if bufnr('%') != a:buf || !exists('b:the_note_go') | return | endif
  if a:done | let b:the_note_go.sel = [] | endif
  call s:changed()
endfunction

" ファイルを変えたあと: 読み直して作り直す
function! s:changed() abort
  silent! checktime
  call s:render({})
endfunction

" x: 分類不要 ⇔ 戻す（ブロックごと）
function! s:exclude() abort
  let l:items = s:targets()
  if empty(l:items) | return | endif
  let l:n = str2nr(trim(system(s:py() . ' go-excl ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:items)))))
  if l:n == 0 | return | endif
  let b:the_note_go.sel = []
  call s:changed()
  echo abs(l:n) . ' 件を' . (l:n > 0 ? '分類不要にしました' : '未分類に戻しました') . '（u で取り消し）'
endfunction

" r: 名前を付ける・変える
function! s:name() abort
  let l:e = s:entry_at(line('.'))
  if empty(l:e) | return | endif
  call system(s:py() . ' undo-snap ' . shellescape(the_note#call('dir')))
  call the_note#call('block_name', l:e.id, l:e.k, 1)
  call s:changed()
endfunction

" u: 分類・不要・名前を取り消す（何回でも）
function! s:undo() abort
  echo trim(system(s:py() . ' undo ' . shellescape(the_note#call('dir'))))
  call s:changed()
endfunction

function! s:entry_at(lnum) abort
  let l:st = b:the_note_go
  let l:n = a:lnum - get(l:st, 'top', 2)
  for l:e in l:st.entries
    if l:e.s <= l:n && l:n <= l:e.e | return l:e | endif
  endfor
  return {}
endfunction

" ↑↓: 前・次の文章の頭へ
function! s:move(dir) abort
  let l:st = b:the_note_go
  let l:n = line('.') - l:st.top
  let l:here = s:entry_at(line('.'))
  if a:dir > 0
    let l:to = filter(copy(l:st.entries), 'v:val.s > l:n')
    let l:e = empty(l:to) ? {} : l:to[0]
  else
    let l:to = filter(copy(l:st.entries), 'v:val.s < (empty(l:here) ? l:n : l:here.s)')
    let l:e = empty(l:to) ? {} : l:to[-1]
  endif
  if !empty(l:e) | call cursor(l:e.s + l:st.top, 1) | endif
endfunction

" → 全文・← 4行に戻す（今の文章だけ）
function! s:open(on) abort
  let l:e = s:entry_at(line('.'))
  if empty(l:e) | return | endif
  let l:key = l:e.id . ':' . l:e.k
  if a:on
    let b:the_note_go.opened[l:key] = 1
  else
    silent! call remove(b:the_note_go.opened, l:key)
  endif
  call s:render({})
endfunction

" z: 全部の文章を全文 ⇔ 4行まで（覚えておく）
function! s:all() abort
  let b:the_note_go.opened = {}
  call s:render({'limit': b:the_note_go.limit ? v:false : v:true})
endfunction

" o: 時系列 ⇔ スレッド優先（覚えておく）
function! s:order() abort
  call s:render({'order': b:the_note_go.order ==# 'thread' ? 'time' : 'thread'})
endfunction

" Enter: 元のノートの、その文章の所へ
function! s:jump() abort
  let l:e = s:entry_at(line('.'))
  let l:st = b:the_note_go
  if empty(l:e) | return s:quit() | endif
  let l:buf = l:st.from.buf
  if bufexists(l:buf)
    execute 'buffer ' . l:buf
  else
    call the_note#call('open', l:st.id)
  endif
  call cursor(max([1, l:e.jump - the_note#call('yoff')]), 1)
  normal! zz
endfunction

" q: 元のノートの、開く前の所へ
function! s:quit() abort
  let l:from = b:the_note_go.from
  if bufexists(l:from.buf)
    execute 'buffer ' . l:from.buf
    call winrestview(l:from.view)
  else
    call the_note#call('open', b:the_note_go.id)
  endif
endfunction

" 試験用
function! the_note#go#t(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
