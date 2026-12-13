" go: 整理モード。押しても画面は何も変わらない（全文・カーソル・スクロール・編集もそのまま）。もう一度 go で普通に戻る。
" ほかのノートへ移っても go のまま（選んだものは持ち越さない）。いちばん下に「go｜時系列｜操作」。
"   Tab / Shift+Tab ブロックを移る・Space ブロックを選ぶ ⇔ 外す・v 行を選ぶ ⇔ 外す・V スレッドを選ぶ
"   o スレッド優先 ⇔ 時系列・s 類似 ⇔ 戻す（まとまりを上に。スレッドの中は「-」、類似の中は「~」）
"   c 分類（選んだもの。何も無ければカーソルのブロック）・x 分類不要 ⇔ 戻す・Esc 選択を消す・u 取り消し・名前は ga
" 並べ替えた中身はバッファにそのまま入れる。直してもよい。保存（とほかの処理）は区切りでブロックに分けて元の順に戻す
" （b:the_note_go_view があるとき、the-note の s:buf_lines が the_note#go#unorder を通す）。区切りの数が合わなければ保存しない。

highlight default TheNoteGoSel ctermbg=238 guibg=#3a3f4b
highlight default TheNoteGoThread ctermfg=211 guifg=#ff87af
highlight default TheNoteGoSim ctermfg=114 guifg=#87d787

let s:bar = 'Tab 移動 Space ブロック v 行 V スレッド o スレッド順 s 類似 m 未分類だけ c 分類 x 不要 Esc 解除 u 戻す ga 名前 go 終了'
" グループのノート: 中のリンク（ノート・印・グループ）や、グループ自体（題の行）を選んで、移す・ここにも残して足す
let s:gbar = 'Tab 移動 v/Space 選ぶ（題の行はこのグループ） c 移す + ほかにも入れる Esc 解除 u 戻す go 終了'
let s:nkeys = ['<Tab>', '<S-Tab>', '<Space>', 'v', 'V', 'o', 's', 'm', 'c', '+', 'x', '<Esc>', 'u']
let s:seps = ['-', '~', '---']

function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

" ---------------------------------------------------------------- 入る・出る

" go: 整理モードの開始 ⇔ 終了（全部のノートで）
function! the_note#go#open() abort
  if get(g:, 'the_note_go_on', 0)
    let g:the_note_go_on = 0
    if exists('b:the_note_go') | call s:detach() | endif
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
  let b:the_note_go = {'id': expand('%:t:r'), 'sel': [], 'tick': -1, 'busy': 0, 'stale': 0, 'lay': {},
        \ 'opseq': undotree().seq_cur, 'thread': 0, 'sim': 0, 'unc': 0,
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
  nnoremap <buffer><silent><nowait> c       :call <SID>classify('move')<CR>
  nnoremap <buffer><silent><nowait> +       :call <SID>classify('add')<CR>
  nnoremap <buffer><silent><nowait> x       :call <SID>exclude()<CR>
  nnoremap <buffer><silent><nowait> <Esc>   :call <SID>clear()<CR>
  nnoremap <buffer><silent><nowait> u       :call <SID>undo()<CR>
  augroup the_note_go_buf
    autocmd! * <buffer>
    autocmd TextChanged,InsertLeave <buffer> call s:sync()
    autocmd BufWritePost <buffer> call timer_start(0, {-> s:sync()})
  augroup END
  call s:status()
endfunction

" キーと下の表示を元に戻す（選んだものは捨てる。並べ替えていたら元の順に）
function! s:detach() abort
  if !exists('b:the_note_go') | return | endif
  if !empty(get(b:, 'the_note_go_view', {}))
    let b:the_note_go.thread = 0
    let b:the_note_go.sim = 0
    let b:the_note_go.unc = 0
    call s:fresh(2)
  endif
  for l:k in s:nkeys
    silent! execute 'nunmap <buffer> ' . l:k
    let l:m = get(b:the_note_go_saved, l:k, {})
    if !empty(l:m) && get(l:m, 'buffer', 0) | call mapset('n', 0, l:m) | endif
  endfor
  call s:unpaint()
  call s:hide()
  augroup the_note_go_buf
    autocmd! * <buffer>
  augroup END
  unlet b:the_note_go b:the_note_go_saved
  let b:the_note_go_view = {}
endfunction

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

function! s:order_name() abort
  let l:st = b:the_note_go
  if l:st.group | return 'グループ' | endif
  return (l:st.thread && l:st.sim ? 'スレッド＋類似' : l:st.thread ? 'スレッド優先' : l:st.sim ? '類似' : '時系列') . (l:st.unc ? '・未分類だけ' : '')
endfunction

function! s:status() abort
  let l:n = len(b:the_note_go.sel)
  let b:the_note_go.bar = 'go｜' . s:order_name() . (l:n ? '｜選択 ' . l:n : '') . '｜' . (b:the_note_go.group ? s:gbar : s:bar)
  call s:show()
endfunction

" ---------------------------------------------------------------- 並べ替え（表示だけ。保存は元の順）

" 区切りでブロックに分ける: [[始め, 終わり]…]（バッファの行 1 から）。数が合わなければ []
function! s:split(lines, view) abort
  let l:parts = []
  let l:s = a:view.h + 1
  let l:last = len(a:lines) - a:view.t
  for l:l in range(a:view.h + 1, l:last)
    if index(s:seps, a:lines[l:l - 1]) >= 0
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
  let l:parts = s:split(a:lines, l:v)
  if empty(l:parts)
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
    if l:i && l:v.glue[l:i] ==# '---' | call add(l:out, '---') | endif
    call extend(l:out, l:by[l:i])
  endfor
  return l:out + (l:v.t ? a:lines[len(a:lines) - l:v.t :] : [])
endfunction

" the-note がバッファを書き換える前（印を付けた・外で書き換えた）: 元の順に戻す。go があとで並べ直す
function! the_note#go#flatten(buf) abort
  let l:st = getbufvar(a:buf, 'the_note_go', {})
  if !empty(l:st) && a:buf == bufnr('%')
    let l:st.flatcur = {'t': s:to_time(line('.')), 'row': winline(), 'text': getline('.')}
  endif
  if !empty(l:st) | let l:st.stale = 1 | endif
  call setbufvar(a:buf, 'the_note_go_view', {})
endfunction

" 画面の行 → 元の順の行（バッファの行 1 から）
function! s:to_time(lnum) abort
  let l:v = get(b:, 'the_note_go_view', {})
  if empty(l:v) | return a:lnum | endif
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
    if a:lnum >= l:a - 1 && a:lnum <= l:b
      let l:i = l:v.perm[l:j]
      let l:t = l:v.h + 1
      for l:x in range(l:i) | let l:t += l:len[l:x] + (l:v.glue[l:x + 1] ==# '---') | endfor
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
function! s:fresh(...) abort
  let l:st = b:the_note_go
  if !a:0 && l:st.tick == b:changedtick && !l:st.stale && !empty(l:st.lay) | return 1 | endif
  let l:cur = get(l:st, 'flatcur', {})
  if empty(l:cur) | let l:cur = {'t': s:to_time(line('.')), 'row': winline(), 'text': getline('.')} | endif
  if has_key(l:st, 'flatcur') | call remove(l:st, 'flatcur') | endif
  try
    silent update
  catch
    echohl ErrorMsg | echo v:exception | echohl None
    return 0
  endtry
  if l:st.group
    let l:st.lay = {'yoff': the_note#call('yoff'), 'n': 0, 'dpos': [], 'len': [], 'vis': [], 'perm': [], 'syms': [], 'blocks': [], 'tpos': []}
    let l:st.tick = b:changedtick
    let l:st.stale = 0
    let l:st.opseq = undotree().seq_cur
    let l:to = get(l:cur, 'text', '') =~# '\S' ? the_note#call('find_line', getline(1, '$'), l:cur.t, l:cur.text) : l:cur.t
    if l:to != line('.') | call cursor(l:to, 1) | endif
    call s:status()
    call s:paint()
    return 1
  endif
  " 外（分類・取り消しなど）でファイルが変わったのに、まだ読み直していなければ、ファイルの中身を入れる
  " （ずれた中身で並べると、文がまざる）
  let l:disk = readfile(expand('%:p'))
  if !&modified && l:disk !=# the_note#call('full_lines', bufnr('%'))
    call the_note#call('set_buffer', bufnr('%'), l:disk)
    setlocal nomodified
    let b:the_note_base = l:disk
  endif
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
  if (a:0 && a:1 == 2) || empty(l:old) || len(l:old.blocks) != l:n
    let [l:perm, l:syms] = s:arrange(l:lay)
  else
    let [l:perm, l:syms] = [l:old.perm, l:old.syms]
  endif
  " 元の順の中のブロックの位置（バッファの行 1 から）
  let l:h = l:lay.blocks[0].lo - l:yoff
  " ファイルの終わりの改行のぶん、最後のブロックが1行はみ出すことがある
  let l:lay.blocks[-1].hi = min([l:lay.blocks[-1].hi, len(l:time) + l:yoff])
  let l:tail = len(l:time) - (l:lay.blocks[-1].hi - l:yoff)
  let l:blk = map(copy(l:lay.blocks), 'l:time[v:val.lo - l:yoff : v:val.hi - l:yoff - 1]')
  let l:show = l:h ? l:time[: l:h - 1] : []
  let l:dpos = repeat([0], l:n)
  let l:vis = repeat([0], l:n)
  let l:glue = map(copy(l:lay.blocks), 'get(v:val, "glue", v:key ? "---" : "")')
  " 区切りで分けて見せる。元で続いている単位（同じブロックの中で、前の単位のすぐ次）は区切らずにつなげる
  let l:heads = []
  for l:j in range(len(l:perm))
    let l:u = l:perm[l:j]
    let l:join = l:j && l:u == l:perm[l:j - 1] + 1 && l:glue[l:u] ==# ''
    if l:j && !l:join | call add(l:show, l:syms[l:j]) | endif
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
        \ {'h': l:h, 't': l:tail, 'n': len(l:heads), 'all': l:n, 'perm': l:heads, 'hidden': l:hidden, 'glue': l:glue}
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
    let l:t += len(l:blk[l:i]) + (l:i + 1 < l:n && l:glue[l:i + 1] ==# '---')
  endfor
  let l:st.lay = {'yoff': l:yoff, 'h': l:h, 'n': l:n, 'blocks': l:lay.blocks, 'dpos': l:dpos, 'tpos': l:tpos,
        \ 'len': map(copy(l:blk), 'len(v:val)'), 'vis': l:vis, 'perm': l:perm, 'syms': l:syms, 'total': len(l:show)}
  " 印が上に入ると、同じ文は少し下へずれる。同じ文を近くで探し直す
  let l:to = s:to_show(l:cur.t)
  if get(l:cur, 'text', '') =~# '\S'
    let l:to = the_note#call('find_line', getline(1, '$'), l:to, l:cur.text)
  endif
  if l:to != line('.')
    call cursor(l:to, 1)
    call winrestview({'topline': max([1, l:to - l:cur.row + 1])})
  endif
  let l:st.tick = b:changedtick
  let l:st.stale = 0
  let l:st.opseq = undotree().seq_cur
  call s:status()
  call s:paint()
  return 1
endfunction

" 元の順の行 → 見せている行
function! s:to_show(t) abort
  let l:L = b:the_note_go.lay
  for l:i in range(l:L.n)
    if a:t >= l:L.tpos[l:i] - 1 && a:t < l:L.tpos[l:i] + l:L.len[l:i]
      if !l:L.vis[l:i]
        " 隠したブロックの中なら、次に見えているブロックの頭へ
        let l:nx = filter(range(l:i, l:L.n - 1), 'l:L.vis[v:val]')
        return empty(l:nx) ? line('$') : l:L.dpos[l:nx[0]]
      endif
      return l:L.dpos[l:i] + max([0, a:t - l:L.tpos[l:i]])
    endif
  endfor
  return a:t
endfunction

" 直したあと（並べ替えの最中に the-note が元の順に戻したら、並べ直す）
function! s:sync() abort
  if !exists('b:the_note_go') | return | endif
  if b:the_note_go.stale || !empty(b:the_note_go.sel) || !empty(get(b:, 'the_note_go_view', {}))
    call s:fresh()
  endif
  call s:paint()
endfunction

" o / s: スレッド優先 ⇔ 時系列、類似 ⇔ 戻す。カーソルの文は同じ文に
function! s:set_order(which) abort
  if b:the_note_go.group | echo 'グループのノートでは使いません' | return | endif
  let b:the_note_go[a:which] = !b:the_note_go[a:which]
  call s:fresh(2)
endfunction

" カーソルのブロック（元の順の番号）。無ければ -1
function! s:block_at(lnum) abort
  let l:L = b:the_note_go.lay
  for l:i in range(l:L.n)
    if l:L.vis[l:i] && a:lnum >= l:L.dpos[l:i] && a:lnum < l:L.dpos[l:i] + l:L.len[l:i] | return l:i | endif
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
  let l:tops = map(copy(l:L.perm), 's:block_top(v:val)')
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
  if b:the_note_go.group | return s:toggle_line() | endif
  if !s:fresh() | return | endif
  let l:i = s:block_at(line('.'))
  if l:i < 0 | return | endif
  call s:flip([l:i])
endfunction

" V: カーソルのブロックのスレッドを全部選ぶ ⇔ 外す（スレッドでなければブロックだけ）
function! s:toggle_thread() abort
  if b:the_note_go.group | return | endif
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
  if b:the_note_go.group && empty(s:member(line('.'))) | echo 'ここは選べません（中のリンクか、題の行）' | return | endif
  if !s:fresh() | return | endif
  let l:t = s:to_time(line('.'))
  let l:sel = b:the_note_go.sel
  let l:i = index(map(copy(l:sel), 'v:val.kind ==# "line" ? v:val.t : -1'), l:t)
  if l:i >= 0
    call remove(l:sel, l:i)
  else
    call add(l:sel, {'kind': 'line', 't': l:t, 'show': getline('.')})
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
  let l:pos = []
  for l:x in b:the_note_go.sel
    if l:x.kind ==# 'block'
      if l:x.b < l:L.n && l:L.vis[l:x.b]
        call extend(l:pos, filter(range(l:L.dpos[l:x.b], l:L.dpos[l:x.b] + l:L.len[l:x.b] - 1), 'getline(v:val) =~# ''\S'''))
      endif
    else
      " 行の位置は直すとずれる。同じ文を近くで探し直す
      let l:l = the_note#call('find_line', getline(1, '$'), s:to_show(l:x.t), l:x.show)
      let l:x.t = s:to_time(l:l)
      call add(l:pos, l:l)
    endif
  endfor
  for l:j in range(0, len(l:pos) - 1, 8)
    call matchaddpos('TheNoteGoSel', l:pos[l:j : l:j + 7], 5)
  endfor
endfunction

" ---------------------------------------------------------------- グループのノート

" 選べる行か: 題の行なら、このグループ自体。中のリンク（ノート・印・グループ）ならそれ。
" 親（up:）・逆リンク（backlinks:）などの行は選べない。[種類, ID, 行(印のときは相手のノートの印の行)] か []
function! s:member(lnum) abort
  let l:id = b:the_note_go.id
  if getline(a:lnum) =~# '^# ' | return ['group', l:id, 0] | endif
  let l:line = the_note#gl(a:lnum)
  let l:m = matchlist(l:line, '\[\([^\]]*\)\](\(\d\{14}\|index\)\.md\%(#\([^)]*\)\)\=)')
  if empty(l:m) || l:m[2] ==# l:id || l:m[2] ==# 'index' | return [] | endif
  let l:j = a:lnum - 1
  while l:j >= 1
    let l:h = getline(l:j)
    if l:h =~# '^\(up\|backlinks\|context\|from\):\s*$' | return [] | endif
    if l:h =~# '^\(group\|note\|down\):\s*$' || l:h !~# '\S' || l:h =~# '^#' | break | endif
    let l:j -= 1
  endwhile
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

" c（移す）/ +（ここにも残して、ほかにも入れる）: 選んだもの（無ければカーソルの行）
function! s:group_dest(op) abort
  let l:sel = copy(b:the_note_go.sel)
  if empty(l:sel) && !empty(s:member(line('.')))
    let l:sel = [{'kind': 'line', 't': line('.'), 'show': getline('.')}]
  endif
  call s:paint()
  let l:items = []
  for l:x in l:sel
    let l:it = s:member(the_note#call('find_line', getline(1, '$'), l:x.t, l:x.show))
    if !empty(l:it) | call add(l:items, l:it[2] ? l:it : l:it[: 1] + [1]) | endif
  endfor
  if empty(l:items) | echo '中のリンクか、題の行を選んでください' | return | endif
  let l:id = b:the_note_go.id
  " このグループ自体を動かすときは、その親から
  let l:self = !empty(filter(copy(l:items), 'v:val[1] ==# l:id'))
  let l:from = l:self ? get(the_note#call('ups_in', the_note#call('read', l:id)), 0, '') : l:id
  if l:self && len(l:items) > 1
    echo 'このグループ自体は、ほかと別に動かしてください'
    return
  endif
  call s:open_dest(a:op, l:items, l:from, [])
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

" 行の頭の印の行（ファイルの行）: その行が印のすぐ下の最初の文なら、その印の行。違えばその行
function! s:range_head(t) abort
  let l:full = the_note#call('full_lines', bufnr('%'))
  let l:k = a:t + b:the_note_go.lay.yoff
  if the_note#call('mark_text', get(l:full, l:k - 1, '')) !=# '' | return l:k | endif
  let l:j = l:k - 2
  while l:j >= 0 && (l:full[l:j] !~# '\S' || the_note#call('in_meta', l:full, l:j))
    if the_note#call('mark_text', l:full[l:j]) !=# '' | return l:j + 1 | endif
    let l:j -= 1
  endwhile
  if l:j >= 0 && the_note#call('mark_text', l:full[l:j]) !=# '' | return l:j + 1 | endif
  return l:k
endfunction

" 分類・分類不要に渡す形: [[種類, ID, 行(, 文)]…] と、一部の行の記録
function! s:items(sel) abort
  let l:id = b:the_note_go.id
  let l:full = the_note#call('full_lines', bufnr('%'))
  let l:yoff = b:the_note_go.lay.yoff
  let [l:items, l:ranges, l:excl] = [[], [], []]
  for l:x in a:sel
    if l:x.kind ==# 'block'
      call add(l:items, ['block', l:id, b:the_note_go.lay.blocks[l:x.b].k])
      call add(l:excl, ['block', l:id, b:the_note_go.lay.blocks[l:x.b].k])
    else
      let l:text = get(l:full, l:x.t + l:yoff - 1, '')
      let l:k = s:range_head(l:x.t)
      call add(l:items, ['block', l:id, l:k])
      call add(l:ranges, {'head': get(l:full, l:k - 1, ''), 'k': l:k, 'text': l:text, 'col': 1})
      call add(l:excl, ['range', l:id, l:x.t + l:yoff, l:text])
    endif
  endfor
  return [l:items, l:ranges, l:excl]
endfunction

" c: 分類先へ（既存の分類先の画面）。決めたら選択を消して go に戻る、やめたら選択はそのまま
" ふつうのノートでは c も + も分類（入れる）。グループのノートでは c は移す、+ はほかにも入れる
function! s:classify(op) abort
  if b:the_note_go.group | return s:group_dest(a:op) | endif
  let l:sel = s:targets()
  if empty(l:sel) | return | endif
  let [l:items, l:ranges, l:_] = s:items(l:sel)
  call s:open_dest('classify', l:items, '', l:ranges)
endfunction

" 既存の行き先の画面（トピックインデックス）を開く
function! s:open_dest(op, items, from, ranges) abort
  let l:buf = bufnr('%')
  let b:the_note_go.busy = 1   " 行き先（浮かべた端末）に移っても、go のまま
  let l:state = {'kind': 'dest', 'mode': 'input', 'act': 'group', 'sel': [],
        \ 'dest': {'op': a:op, 'items': a:items, 'from': a:from, 'stack': [], 'back': v:null, 'sel': [], 'review': v:false}}
  let l:ctx = {'act': 'group', 'buf': l:buf, 'lnum': line('.'), 'flnum': line('.'), 'self': '',
        \ 'state': l:state, 'after': function('s:back', [l:buf, b:the_note_go.id, a:ranges, s:keep()])}
  call the_note#browse#start('blocks', the_note#call('dir'), '', 0, 0, l:ctx)
endfunction

" 分類先から戻ったとき
function! s:back(buf, id, ranges, keep, done) abort
  let l:st = getbufvar(a:buf, 'the_note_go', {})
  if !empty(l:st) | let l:st.busy = 0 | endif
  if bufnr('%') != a:buf || !exists('b:the_note_go') | return | endif
  if a:done
    call s:save_ranges(a:id, a:ranges)
    let b:the_note_go.sel = []
  endif
  call s:changed(a:keep)
endfunction

" 一部の行を分類したとき: 頭の印の名前ごとに、その行の文を残す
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

" 変える前に、カーソルの文（元の順の行）と画面の高さを覚える
function! s:keep() abort
  return {'t': s:to_time(line('.')), 'row': winline(), 'text': getline('.')}
endfunction

" ファイルを変えたあと: 読み直して並べ直す（カーソルの文は画面の同じ高さに）
function! s:changed(keep) abort
  silent! checktime
  let b:the_note_go.flatcur = a:keep
  call s:fresh(1)
endfunction

" x: 分類不要 ⇔ 戻す（行を選んでいれば行だけ、そうでなければブロックごと）
function! s:exclude() abort
  if b:the_note_go.group | return | endif
  let l:sel = s:targets()
  if empty(l:sel) | return | endif
  let [l:_, l:__, l:items] = s:items(l:sel)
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
