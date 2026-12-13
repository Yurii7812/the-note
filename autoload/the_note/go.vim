" go: 整理の画面。見た目はノートと同じで、読むだけ（直すのは元のノート）。
" 選んで（Space・v・V）Enter で分類先へ。x 分類不要、f 未分類 → 分類不要 → このノート、t 続きをまとめる、u 取り消し、q で出る。
" 選んだだけではノートを変えない。分類を決めたときに、名前の無い所には自動の名前で印を付ける。

highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b
highlight default link TheNoteGoBar StatusLine

let s:bar = ' Tab 次  Space 選ぶ  v まとまり  V 行  Enter 分類  x 不要  f 未分類  t まとめ  r 名前  u 戻す  q 出る '

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ノートから go
function! the_note#go#open() abort
  let l:p = expand('%:p')
  if !the_note#call('is_note', l:p)
    echo 'ノートの中で使います'
    return
  endif
  silent! update
  let l:id = expand('%:t:r')
  let l:from = {'buf': bufnr('%'), 'id': l:id, 'flnum': line('.') + the_note#call('yoff'), 'view': winsaveview()}
  let l:check = 0
  let l:st = {'id': l:id, 'view': 'note', 'chain': v:null, 'sel': [], 'from': l:from}
  noswapfile enew
  setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile
  setlocal nonumber norelativenumber wrap linebreak breakindent
  let b:the_note_go = l:st
  " 下のバー（操作の説明）をいつも出す。出たら元に戻す
  let b:the_note_go_ls = &laststatus
  set laststatus=2
  autocmd BufWipeout,BufHidden <buffer> let &laststatus = get(g:, 'the_note_go_ls', 1)
  let g:the_note_go_ls = b:the_note_go_ls
  call the_note#syntax()
  call s:maps()
  call s:render({'flnum': l:from.flnum, 'id': l:id})
endfunction

function! s:maps() abort
  nnoremap <buffer><silent> <Tab>   :call <SID>jump(1)<CR>
  nnoremap <buffer><silent> <S-Tab> :call <SID>jump(-1)<CR>
  nnoremap <buffer><silent> <Space> :call <SID>toggle()<CR>
  nnoremap <buffer><silent> v       :call <SID>chain()<CR>
  xnoremap <buffer><silent> <Space> :<C-u>call <SID>range(0)<CR>
  xnoremap <buffer><silent> <CR>    :<C-u>call <SID>range(1)<CR>
  nnoremap <buffer><silent> <CR>    :call <SID>classify()<CR>
  nnoremap <buffer><silent> x       :call <SID>exclude()<CR>
  nnoremap <buffer><silent> f       :call <SID>cycle()<CR>
  nnoremap <buffer><silent> t       :call <SID>toggle_chain()<CR>
  nnoremap <buffer><silent> r       :call <SID>name()<CR>
  nnoremap <buffer><silent> u       :call <SID>undo()<CR>
  nnoremap <buffer><silent> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent> q       :call <SID>quit()<CR>
  " 書き換えるキーは効かない（読むだけ）
  for l:k in ['i', 'a', 'o', 'O', 'I', 'A', 'c', 'C', 's', 'S', 'd', 'D', 'p', 'P', 'R', '<C-r>', 'J', '.', 'gw', 'gs', 'go']
    execute 'nnoremap <buffer><silent> ' . l:k . ' <Nop>'
  endfor
endfunction

" 中身を作り直す。keep: {'id', 'flnum'} の行にカーソル（無ければ今の画面の位置のまま）
function! s:render(...) abort
  let l:st = b:the_note_go
  let l:view = winsaveview()
  " 行が増えても同じ所に戻れるように、カーソルの行の元（ID, 行）を覚えておく
  let l:keep = a:0 && type(a:1) == v:t_dict ? a:1 : {}
  let l:s0 = get(get(l:st, 'src', []), line('.') - 1, v:null)
  let l:t0 = getline('.')
  if empty(l:keep) && type(l:s0) == v:t_list
    let l:keep = {'id': l:s0[0], 'flnum': l:s0[1], 'row': winline()}
  endif
  let l:arg = {'id': l:st.id, 'view': l:st.view, 'chain': l:st.chain}
  let l:out = system(s:py() . ' go ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:arg)))
  try
    let l:r = json_decode(l:out)
  catch
    echohl ErrorMsg | echo '整理の画面を作れませんでした: ' . l:out[:200] | echohl None
    return
  endtry
  let l:st.lines = l:r.lines
  let l:st.src = l:r.src
  let l:st.items = l:r.items
  if l:st.chain is v:null
    let l:st.chain = 0
  endif
  setlocal modifiable
  silent %delete _
  call setline(1, l:r.lines)
  setlocal nomodifiable nomodified
  let l:names = {'note': '', 'unc': '未分類', 'excl': '分類不要'}
  let l:tag = l:names[l:st.view] . (l:st.chain ? (l:st.view ==# 'note' ? '' : '・') . 'まとめ' : '')
  silent! execute 'file ' . fnameescape('整理: ' . (l:tag !=# '' ? '［' . l:tag . '］' : '') . l:r.title . ' ' . bufnr('%'))
  let l:st.tag = l:tag
  call s:status()
  call winrestview(l:view)
  if !empty(l:keep)
    let l:at = s:view_line(l:keep.id, l:keep.flnum)
    " 印が上に入ると、元の行は 1〜2 行下へずれる。同じ文の行を近くで探す
    if l:at > 0 && type(l:s0) == v:t_list && get(l:st.lines, l:at - 1, '') !=# l:t0
      for l:d in range(1, 6)
        let l:s = get(l:st.src, l:at - 1 + l:d, v:null)
        if type(l:s) == v:t_list && l:s[0] ==# l:keep.id && get(l:st.lines, l:at - 1 + l:d, '') ==# l:t0
          let l:at += l:d
          break
        endif
      endfor
    endif
    if l:at > 0
      call cursor(l:at, 1)
      if has_key(l:keep, 'row')
        execute 'normal! zt'
        let l:up = l:keep.row - 1
        if l:up > 0 | execute 'normal! ' . l:up . "\<C-y>" | endif
      else
        normal! zz
      endif
    endif
  endif
  call s:paint()
endfunction

" ファイルの行（ID, 行）が出ている画面の行。無ければ、その行を含む項目の先頭。それも無ければ 0
function! s:view_line(id, flnum) abort
  let l:st = b:the_note_go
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

function! s:jump(dir) abort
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

" 選んだもの: [{'kind': block|note|group|line, 'id', 'k'}]。同じブロックと、その中の行は二重にしない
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

" v: 続きを含むまとまり全体（ほかの日のブロックも）
function! s:chain() abort
  let l:it = s:item_at(line('.'))
  if empty(l:it) | return | endif
  let l:xs = map(copy(l:it.chain), '{"kind": "block", "id": v:val[0], "k": v:val[1]}')
  if l:it.kind !=# 'block' | let l:xs = [s:of_item(l:it)] | endif
  let l:all = len(filter(copy(l:xs), 's:has(v:val)')) == len(l:xs)
  for l:x in l:xs
    if l:all | call s:drop(l:x) | else | call s:add(l:x) | endif
  endfor
  call s:after_sel()
endfunction

" V で選んだ行: 項目の全部なら項目、一部なら最初の文の行（分類のときに、そこへ印）
function! s:range(go) abort
  let [l:a, l:b] = [line("'<"), line("'>")]
  for l:it in b:the_note_go.items
    if l:it.e < l:a || l:it.s > l:b | continue | endif
    if l:a <= l:it.s && l:it.e <= l:b
      call s:add(s:of_item(l:it))
      continue
    endif
    for l:j in range(max([l:a, l:it.s]), min([l:b, l:it.e]))
      let l:s = b:the_note_go.src[l:j - 1]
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
  let &l:statusline = '%#TheNoteGoBar# 整理' . (get(l:st, 'tag', '') !=# '' ? '［' . l:st.tag . '］' : '') . ' ｜' . s:bar
        \ . (len(l:st.sel) ? '｜ 選択 ' . len(l:st.sel) . ' ' : '') . '%='
endfunction

function! s:after_sel() abort
  call s:status()
  call s:paint()
endfunction

" 選んだ所に背景の色（項目は全部の行、行の選択はその行から項目の終わりか次の印まで）
function! s:paint() abort
  call clearmatches()
  let l:st = b:the_note_go
  let l:lines = []
  for l:x in l:st.sel
    if l:x.kind ==# 'line'
      let l:at = s:view_line(l:x.id, l:x.k)
      let l:it = s:item_at(l:at)
      if l:at <= 0 | continue | endif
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

function! s:targets() abort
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
  let l:buf = bufnr('%')
  let l:state = {'kind': 'dest', 'mode': 'input', 'act': 'group', 'sel': [],
        \ 'dest': {'op': 'classify', 'items': l:items, 'from': '', 'stack': [], 'back': v:null, 'sel': [], 'review': v:false}}
  let l:ctx = {'act': 'group', 'buf': l:buf, 'lnum': line('.'), 'flnum': line('.'), 'self': '',
        \ 'state': l:state, 'after': function('s:back', [l:buf])}
  call the_note#browse#start('blocks', the_note#call('dir'), '', 0, 0, l:ctx)
endfunction

" 分類先の画面から戻ったとき（決めたら選択を消す）
function! s:back(buf, done) abort
  if bufnr('%') != a:buf || !exists('b:the_note_go') | return | endif
  if a:done | let b:the_note_go.sel = [] | endif
  call s:render()
endfunction

function! s:exclude() abort
  let l:items = s:targets()
  if empty(l:items) | return | endif
  let l:n = str2nr(trim(system(s:py() . ' go-excl ' . shellescape(the_note#call('dir')) . ' ' . shellescape(json_encode(l:items)))))
  if l:n == 0
    echo 'ブロックではないので、分類不要にできません'
    return
  endif
  let b:the_note_go.sel = []
  call s:render()
  echo abs(l:n) . ' 件を' . (l:n > 0 ? '分類不要にしました' : '未分類に戻しました') . '（u で取り消し）'
endfunction

function! s:cycle() abort
  let l:st = b:the_note_go
  let l:next = {'note': 'unc', 'unc': 'excl', 'excl': 'note'}
  let l:st.view = l:next[l:st.view]
  call s:render()
  call cursor(1, 1)
endfunction

function! s:toggle_chain() abort
  let l:st = b:the_note_go
  let l:s = get(l:st.src, line('.') - 1, v:null)
  let l:st.chain = !l:st.chain
  call s:render(type(l:s) == v:t_list ? {'id': l:s[0], 'flnum': l:s[1]} : 0)
endfunction

" r: 名前を付ける・変える（カーソルの行。名前の無い所なら、その行に印）
function! s:name() abort
  let l:s = get(b:the_note_go.src, line('.') - 1, v:null)
  if type(l:s) != v:t_list | return | endif
  let l:it = s:item_at(line('.'))
  let l:k = !empty(l:it) && l:it.kind ==# 'block' && l:s[1] <= l:it.k ? l:it.k : l:s[1]
  if !empty(l:it) && l:it.kind !=# 'block' | return | endif
  call system(s:py() . ' undo-snap ' . shellescape(the_note#call('dir')))
  call the_note#call('block_name', l:s[0], l:k, 1)
  call s:render({'id': l:s[0], 'flnum': l:k + 1})
endfunction

function! s:undo() abort
  echo trim(system(s:py() . ' undo ' . shellescape(the_note#call('dir'))))
  silent! checktime
  call s:render()
endfunction

" q: 元のノートの、カーソルの所へ
function! s:quit() abort
  let l:st = b:the_note_go
  let l:s = get(l:st.src, line('.') - 1, v:null)
  let l:from = l:st.from
  if type(l:s) == v:t_list
    call the_note#call('open', l:s[0])
    call cursor(max([1, l:s[1] - the_note#call('yoff')]), 1)
    normal! zz
  elseif bufexists(l:from.buf)
    execute 'buffer ' . l:from.buf
    call winrestview(l:from.view)
  endif
endfunction

" 試験用: go の中の部品を呼ぶ
function! the_note#go#t(f, ...) abort
  return call('s:' . a:f, a:000)
endfunction
