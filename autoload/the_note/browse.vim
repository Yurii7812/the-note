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
    let l:keys .= type(l:c) == v:t_number ? nr2char(l:c) : l:c
  endwhile
  return l:keys
endfunction

function! the_note#browse#start(purpose, vault, scope, mode, deep, ctx) abort
  let l:pre = s:typeahead()
  if !executable('fzf')
    echohl ErrorMsg | echo 'fzf がありません' | echohl None
    return
  endif
  let l:st = tempname()
  let l:out = tempname()
  let l:group = a:purpose ==# 'groupadd'
  " gl / gc / gr: 印 ⇔ 本文の行（Tab）・このノート ⇔ 全部（S-Tab）
  let l:spot = a:purpose =~# '^spot\|^review$'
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
  let l:head = 'transform-header(' . l:py . 'header ' . shellescape(l:st) . ')'
  let l:Act = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+' . l:list . '+' . l:head}
  \" 中へ・上へは、検索の文字を消してから
  let l:Move = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+clear-query+' . l:list . '+' . l:head}
  let l:opts = ['--ansi', '--disabled', '--delimiter=\t', '--with-nth=4', '--print-query',
        \ '--prompt=' . (a:purpose ==# 'groupadd' ? '分類先> ' : a:purpose ==# 'markpick' ? '印> ' : a:purpose ==# 'open' ? '開く> ' : 'リンク> '),
        \ '--color=hl:red:bold,hl+:red:bold,header:italic',
        \ '--preview=' . l:py . 'preview ' . shellescape(l:st) . ' {1} {2} {3} {q}',
        \ '--preview-window=right:50%:wrap:+{3}/2',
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
  elseif a:purpose ==# 'markpick' || get(a:ctx, 'only_marks', 0)
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\|right\\|left\\|ctrl-l\\|load\\):"')
  endif
  if l:multi | call extend(l:opts, ['--multi', '--bind=ctrl-space:toggle+down']) | endif
  if has_key(a:ctx, 'query') | call add(l:opts, '--query=' . a:ctx.query) | endif
  let l:cmd = l:init . ' && fzf ' . join(map(l:opts, 'shellescape(v:val)')) . ' > ' . shellescape(l:out)
  let g:the_note_browse_cmd = l:cmd
  let l:pre .= s:typeahead()
  let l:ctx = extend(copy(a:ctx), {'purpose': a:purpose, 'out': l:out, 'st': l:st})
  let l:buf = term_start(['sh', '-c', l:cmd], {'hidden': 1, 'term_finish': 'close',
        \ 'exit_cb': {j, status -> timer_start(1, {-> s:done(l:ctx, status)})}})
  call popup_create(l:buf, {'minwidth': &columns * 9 / 10, 'maxwidth': &columns * 9 / 10,
        \ 'minheight': &lines * 8 / 10, 'maxheight': &lines * 8 / 10, 'border': [],
        \ 'borderchars': ['─', '│', '─', '│', '╭', '╮', '╯', '╰']})
  let l:pre .= s:typeahead()
  if l:pre !=# '' | call term_sendkeys(l:buf, l:pre) | endif
  " 開いた直後（fzf が立ち上がるまで）に打たれた文字も、拾って渡す
  call timer_start(20, {-> s:forward(l:buf, 60)})
endfunction

function! s:forward(buf, left) abort
  let l:k = s:typeahead()
  if l:k !=# '' && bufexists(a:buf) && term_getstatus(a:buf) =~# 'running' | call term_sendkeys(a:buf, l:k) | endif
  if a:left > 0 && bufexists(a:buf) && term_getstatus(a:buf) =~# 'running'
    call timer_start(20, {-> s:forward(a:buf, a:left - 1)})
  endif
endfunction

function! s:done(ctx, status) abort
  let l:lines = filereadable(a:ctx.out) ? readfile(a:ctx.out) : []
  if a:ctx.purpose =~# '^spot\|^review$' && filereadable(a:ctx.st)
    " Tab・S-Tab で変えた表示（gr を開き直すとき、同じ表示で開く）
    let l:st = json_decode(join(readfile(a:ctx.st), ''))
    let a:ctx.review = get(l:st, 'review', '')
    let a:ctx.all = get(l:st, 'spot_all', v:false) ? 1 : 0
  endif
  call delete(a:ctx.out)
  call delete(a:ctx.st)
  if a:status == 130 || empty(l:lines) | return | endif
  let l:key = ''
  if a:ctx.purpose =~# '^spot\|^review$'
    " --expect: 2行目は押したキー（Enter なら空）
    let l:key = get(l:lines, 1, '')
    if len(l:lines) > 1 | call remove(l:lines, 1) | endif
    let a:ctx.key = l:key
  endif
  let l:rows = map(l:lines[1:], 'split(v:val, "\t")[0:2]')
  call the_note#browse_done(a:ctx, l:lines[0], filter(l:rows, 'len(v:val) == 3'))
endfunction
