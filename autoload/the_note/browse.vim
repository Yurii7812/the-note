" gs / \l / \m の画面（Gnosis と同じ fzf。下に検索欄・右にプレビュー）。
" 中身は bin/the-note-browse が作る。fzf は Vim の端末を浮かべて動かす。
let s:root = expand('<sfile>:p:h:h:h')

function! s:py() abort
  return 'python3 -I ' . shellescape(s:root . '/bin/the-note-browse')
endfunction

" purpose: open（開く）/ link（リンクを入れる）/ visual（選んだ文字をリンクに）
" 画面が開くまでに打たれた文字を拾う（Vim に取られて消えないように、開いたあと画面へ渡す）
function! s:typeahead() abort
  let l:keys = ''
  while getchar(1)
    let l:c = getchar(0)
    let l:keys .= type(l:c) == v:t_number ? nr2char(l:c) : s:term_key(l:c)
  endwhile
  return l:keys
endfunction

" Vim の中の特別なキー（矢印・S-Tab など）を、端末（fzf）に送る文字に直す。知らないキーは捨てる
let s:term_keys = {"\<Up>": "\e[A", "\<Down>": "\e[B", "\<Right>": "\e[C", "\<Left>": "\e[D",
      \ "\<S-Tab>": "\e[Z", "\<BS>": "\x7f", "\<Del>": "\e[3~", "\<Home>": "\e[H", "\<End>": "\e[F",
      \ "\<PageUp>": "\e[5~", "\<PageDown>": "\e[6~", "\<C-Space>": "\x00"}
function! s:term_key(c) abort
  return a:c[0] ==# "\x80" ? get(s:term_keys, a:c, '') : a:c
endfunction

" fzf の一覧が出たら（最初の load）印のファイルを作る。それまでに打たれた文字は Vim が預かって、出てから渡す
" （fzf が立ち上がる前に端末へ送ると、fzf が端末の入力を捨てるので消える）
function! s:ready_bind(opts, ready) abort
  let l:touch = 'execute-silent(: > ' . shellescape(a:ready) . ')'
  let l:i = match(a:opts, '^--bind=load:')
  if l:i >= 0
    let a:opts[l:i] .= '+' . l:touch
  else
    call add(a:opts, '--bind=load:' . l:touch)
  endif
endfunction

function! the_note#browse#start(purpose, vault, scope, mode, deep, ctx) abort
  let l:pre = s:typeahead()
  if !executable('fzf')
    echohl ErrorMsg | echo 'fzf がありません' | echohl None
    return
  endif
  let l:st = tempname()
  let l:out = tempname()
  if a:purpose ==# 'blocks'
    return s:start_blocks(a:vault, a:ctx, l:st, l:out, l:pre)
  endif
  let l:group = a:purpose ==# 'groupadd'
  let l:spot = 0
  let l:multi = a:purpose ==# 'link'
  " 下準備（init）は、画面（端末）の中で fzf の前に走らせる。Vim の system() で待つと、その間に打った文字が
  " 端末の都合で消える。画面を先に開けば、打った文字は端末が受け取って fzf が起動したときに読む
  let l:init = join([s:py(), 'init', shellescape(l:st), shellescape(a:vault), shellescape(a:scope),
        \ a:mode, type(a:deep) == v:t_string ? a:deep : (a:deep ? 1 : 0), l:multi ? 1 : 0,
        \ shellescape(get(a:ctx, 'self', '')),
        \ shellescape(l:spot ? (a:purpose ==# 'spotvisual' ? 'spotlink' : a:purpose) : l:group ? a:purpose : (a:purpose ==# 'markpick' || get(a:ctx, 'only_marks', 0) ? 'ownmarks' : '')),
        \ get(a:ctx, 'flnum', 0), shellescape(get(a:ctx, 'review', '')), get(a:ctx, 'all', 0)])
  let l:py = s:py() . ' '
  let l:list = 'reload(' . l:py . 'list ' . shellescape(l:st) . ' {q})'
  let l:head = 'transform(' . l:py . 'header ' . shellescape(l:st) . ')'
  let l:Act = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+' . l:list . '+' . l:head}
  \" 中へ・上へは、検索の文字を消してから
  let l:Move = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+clear-query+' . l:list . '+' . l:head}
  let l:opts = ['--ansi', '--disabled', '--delimiter=\t', '--with-nth=4', '--print-query',
        \ '--prompt=' . (a:purpose ==# 'groupadd' ? '分類先> ' : a:purpose ==# 'markpick' ? '印> ' : a:purpose ==# 'open' ? '開く> ' : 'リンク> '),
        \ '--color=hl:red:bold,hl+:red:bold,header:italic',
        \ '--preview=' . l:py . 'preview ' . shellescape(l:st) . ' {1} {2} {3} {q}',
        \ '--preview-window=right:40%:wrap:+{3}/2', '--header-first',
        \ '--bind=start:' . l:list . '+' . l:head,
        \ '--bind=change:' . l:list,
        \ '--bind=tab:' . l:Act('mode'),
        \ '--bind=btab:' . l:Act('rel'),
        \ '--bind=ctrl-t:' . l:Act('mode'),
        \ '--bind=ctrl-d:' . l:Act('deep'),
        \ '--bind=ctrl-a:' . l:Act('all'),
        \ '--bind=right:' . l:Move('enter {2}'),
        \ '--bind=left:' . l:Move('up'),
        \ '--bind=ctrl-l:' . l:Move('enter {2}'),
        \ '--bind=load:transform(' . l:py . 'focus ' . shellescape(l:st) . ')']
  if l:spot
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\|right\\|left\\|ctrl-l\\):"')
    call extend(l:opts, ['--bind=tab:' . l:Act('spotmode'), '--bind=btab:' . l:Act('spotscope'),
          \ '--bind=ctrl-t:' . l:Act('spotmode'), '--layout=reverse-list', '--scroll-off=999',
          \ '--expect=ctrl-r,ctrl-g', '--prompt=' . (a:purpose ==# 'review' ? '整理> ' : a:purpose ==# 'spotopen' ? '開く> ' : a:purpose ==# 'spotgroup' ? '分類する印> ' : 'リンク先> ')])
  elseif l:group
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\):"')
    " Ctrl+X: 選んだグループに入れるとき、元のグループから抜く ⇔ 残す
    call add(l:opts, '--bind=ctrl-x:' . l:Act('move'))
  elseif a:purpose ==# 'markpick' || get(a:ctx, 'only_marks', 0)
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\|right\\|left\\|ctrl-l\\|load\\):"')
  endif
  if l:multi | call extend(l:opts, ['--multi', '--bind=ctrl-space:toggle+down']) | endif
  if has_key(a:ctx, 'query') | call add(l:opts, '--query=' . a:ctx.query) | endif
  let l:ready = tempname()
  call s:ready_bind(l:opts, l:ready)
  let l:cmd = l:init . ' && fzf ' . join(map(l:opts, 'shellescape(v:val)')) . ' > ' . shellescape(l:out)
  let l:ctx = extend(copy(a:ctx), {'purpose': a:purpose, 'out': l:out, 'st': l:st, 'ready': l:ready})
  call s:run(l:cmd, l:ctx, l:pre)
endfunction

" gs / gl / gc: ブロックの画面。状態は Vim が書いて渡す（ctx.state: 前の画面の続き）
function! s:start_blocks(vault, ctx, st, out, pre) abort
  let l:s = extend({'vault': a:vault, 'special': 'blocks', 'kind': 'blocks', 'rng': 'all', 'mode': 'input', 'gstack': [],
        \ 'view': 'unc', 'sel': [], 'split': v:null, 'focus': v:null, 'focus_on': v:true, 'stack': []},
        \ get(a:ctx, 'state', {}))
  call extend(l:s, {'vault': a:vault, 'special': 'blocks', 'act': a:ctx.act, 'self': get(a:ctx, 'self', ''), 'cur': get(a:ctx, 'flnum', 0)})
  let l:s.compact = a:ctx.act ==# 'go'
  call writefile([json_encode(l:s)], a:st)
  let l:py = s:py() . ' '
  let l:q = shellescape(a:st)
  let l:list = 'reload(' . l:py . 'list ' . l:q . ' {q})'
  let l:head = 'transform(' . l:py . 'header ' . l:q . ')'
  let l:Act = {a -> 'execute-silent(' . l:py . 'act ' . l:q . ' ' . a . ')+' . l:list . '+' . l:head}
  let l:Key = {k -> 'transform(' . l:py . 'key ' . l:q . ' ' . shellescape(k) . ' {1} {2} {3})'}
  " 一覧の状態の1文字のキー（入力の状態では unbind して、文字として入るように）
  let l:letters = ['j', 'k', 'h', 'l', 'space', 'r', 'u', 'b', 'q', '?', '/', 'i', 'c', 'o', 't', 'v', 'x', 'm', 'd', 'g', 'n', 's', 'a', 'f', 'p', 'w', 'y', 'z', '5', '6', '7', '8', '9', '0', '1', '2', '3', '4', 'e']
  let l:start = (get(l:s, 'mode', 'input') ==# 'input' ? 'unbind(' . join(l:letters, ',') . ')+' : '') . l:list . '+' . l:head
  let l:opts = ['--ansi', '--disabled', '--read0', '--delimiter=\t', '--with-nth=4', '--print-query',
        \ '--layout=default', '--scroll-off=999', '--gap',
        \ '--prompt=> ',
        \ '--color=hl:red:bold,hl+:red:bold,header:italic',
        \ '--preview=' . l:py . 'preview ' . l:q . ' {1} {2} {3} {q}',
        \ '--preview-window=right:40%:wrap:+{3}/2', '--header-first',
        \ '--bind=start:' . l:start,
        \ '--bind=change:' . l:list,
        \ '--bind=load:transform(' . l:py . 'focus ' . l:q . ')',
        \ '--bind=j:down', '--bind=k:up']
  if l:s.compact
    call filter(l:opts, 'v:val !=# "--gap" && v:val !~# "^--\%(preview-window\|color\)="')
    call extend(l:opts, ['--pointer=›', '--highlight-line', '--info=inline-right',
          \ '--preview-window=right:38%:wrap:+{3}/2', '--color=header:dim,info:dim,separator:dim,pointer:cyan'])
  endif
  for l:k in ['enter', 'right', 'left', 'esc', 'bspace'] + filter(copy(l:letters), 'v:val !~# "^[jk]$"')
    call add(l:opts, '--bind=' . l:k . ':' . l:Key(l:k))
  endfor
  " 範囲・種類の切り替え（Tab）は 2026-12-13 に廃止
  if a:ctx.act =~# '^\%(go\|link\)$'
    " gs・gl: Tab で このノート ⇔ 全体（2026-12-13 の gs の仕様）
    call extend(l:opts, ['--bind=tab:' . l:Key('tab'), '--bind=btab:ignore', '--bind=ctrl-q:abort'])
  else
    call extend(l:opts, ['--bind=tab:ignore', '--bind=btab:ignore', '--bind=ctrl-q:abort'])
  endif
  if has_key(l:s, 'query') && l:s.query !=# '' | call add(l:opts, '--query=' . l:s.query) | endif
  let l:ready = tempname()
  call s:ready_bind(l:opts, l:ready)
  let l:cmd = 'fzf ' . join(map(l:opts, 'shellescape(v:val)')) . ' > ' . shellescape(a:out)
  let l:ctx = extend(copy(a:ctx), {'purpose': 'blocks', 'out': a:out, 'st': a:st, 'ready': l:ready})
  call s:run(l:cmd, l:ctx, a:pre)
endfunction

function! s:run(cmd, ctx, pre) abort
  let l:cmd = a:cmd
  let l:ctx = a:ctx
  let l:pre = a:pre
  let g:the_note_browse_cmd = l:cmd
  let l:pre .= s:typeahead()
  let l:buf = term_start(['sh', '-c', l:cmd], {'hidden': 1, 'term_finish': 'close',
        \ 'exit_cb': {j, status -> timer_start(1, {-> s:done(l:ctx, status, 0)})}})
  " 検索の画面は大きく（画面いっぱい。枠だけ残す）
  let l:ctx.popup = popup_create(l:buf, {'minwidth': &columns - 2, 'maxwidth': &columns - 2,
        \ 'minheight': &lines - 2, 'maxheight': &lines - 2, 'border': [],
        \ 'borderchars': ['─', '│', '─', '│', '╭', '╮', '╯', '╰']})
  " 開いた直後（fzf の一覧が出るまで）に打たれた文字は預かって、一覧が出たら渡す（10 秒まで）
  call timer_start(20, {-> s:forward(l:buf, l:ctx.ready, l:pre, 500)})
endfunction

function! s:forward(buf, ready, keys, left) abort
  let l:keys = a:keys . s:typeahead()
  if !bufexists(a:buf) || term_getstatus(a:buf) !~# 'running' | return | endif
  if filereadable(a:ready) || a:left <= 0
    if l:keys !=# '' | call term_sendkeys(a:buf, l:keys) | endif
    return
  endif
  call timer_start(20, {-> s:forward(a:buf, a:ready, l:keys, a:left - 1)})
endfunction

function! s:done(ctx, status, tries) abort
  " 浮かべた端末がまだ閉じていなければ閉じてから（閉じる前だと、今の窓が端末のままで、ノートを直せない）
  if has_key(a:ctx, 'popup') && !empty(popup_getpos(a:ctx.popup))
    call popup_close(a:ctx.popup)
  endif
  if &buftype ==# 'terminal' && a:tries < 50
    call timer_start(20, {-> s:done(a:ctx, a:status, a:tries + 1)})
    return
  endif
  call delete(get(a:ctx, 'ready', ''))
  let l:lines = filereadable(a:ctx.out) ? readfile(a:ctx.out) : []
  if a:ctx.purpose ==# 'blocks' && filereadable(a:ctx.st)
    " 画面の続き（名前を付けたり分けたりしたあと、同じ表示で開き直す）
    let a:ctx.state = json_decode(join(readfile(a:ctx.st), ''))
  endif
  if a:ctx.purpose ==# 'groupadd' && filereadable(a:ctx.st)
    " Ctrl+X: 元のグループから抜くか
    let a:ctx.move = get(json_decode(join(readfile(a:ctx.st), '')), 'move', v:false) ? 1 : 0
  endif
  call delete(a:ctx.out)
  call delete(a:ctx.st)
  " 一覧の中の操作（u 取り消し・D 解体・グループの名前・x 除外）はファイルを直接変える。開いているノートを読み直す
  if a:ctx.purpose ==# 'blocks' | silent! checktime | endif
  if has_key(a:ctx, 'after')
    " go から開いた分類先: 決めたら分類してから、やめたらそのまま go の画面へ
    let l:ok = !(a:status == 130 || empty(l:lines))
    if l:ok
      call the_note#browse_done(a:ctx, l:lines[0], filter(map(l:lines[1:], 'split(v:val, "\t")[0:2]'), 'len(v:val) == 3'))
    endif
    call a:ctx.after(l:ok)
    return
  endif
  if a:status == 130 || empty(l:lines) | return | endif
  let l:key = ''
  if a:ctx.purpose ==# 'blocks'
    " 名前は一覧の中で付ける（ctx.state.naming と name）。押したキーの行は無い
    let a:ctx.key = ''
  endif
  let l:rows = map(l:lines[1:], 'split(v:val, "\t")[0:2]')
  call the_note#browse_done(a:ctx, l:lines[0], filter(l:rows, 'len(v:val) == 3'))
endfunction
