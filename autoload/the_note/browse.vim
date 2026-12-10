" gs / \l / \m の画面（Gnosis と同じ fzf。下に検索欄・右にプレビュー）。
" 中身は bin/the-note-browse が作る。fzf は Vim の端末を浮かべて動かす。
let s:root = expand('<sfile>:p:h:h:h')

function! s:py() abort
  return 'python3 -I ' . shellescape(s:root . '/bin/the-note-browse')
endfunction

" purpose: open（開く）/ link（リンクを入れる）/ visual（選んだ文字をリンクに）
function! the_note#browse#start(purpose, vault, scope, mode, deep, ctx) abort
  if !executable('fzf')
    echohl ErrorMsg | echo 'fzf がありません' | echohl None
    return
  endif
  let l:st = tempname()
  let l:out = tempname()
  let l:group = index(['groupadd', 'grouporg'], a:purpose) >= 0
  let l:multi = a:purpose ==# 'link'
  call system(join([s:py(), 'init', shellescape(l:st), shellescape(a:vault), shellescape(a:scope),
        \ a:mode, type(a:deep) == v:t_string ? a:deep : (a:deep ? 1 : 0), l:multi ? 1 : 0,
        \ shellescape(get(a:ctx, 'self', '')),
        \ shellescape(l:group ? a:purpose : (a:purpose ==# 'markpick' || get(a:ctx, 'only_marks', 0) ? 'ownmarks' : ''))]))
  let l:py = s:py() . ' '
  let l:list = 'reload(' . l:py . 'list ' . shellescape(l:st) . ' {q})'
  let l:head = 'transform-header(' . l:py . 'header ' . shellescape(l:st) . ')'
  let l:Act = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+' . l:list . '+' . l:head}
  \" 中へ・上へは、検索の文字を消してから
  let l:Move = {a -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' ' . a . ')+clear-query+' . l:list . '+' . l:head}
  let l:opts = ['--ansi', '--disabled', '--delimiter=\t', '--with-nth=4', '--print-query',
        \ '--prompt=' . (a:purpose ==# 'groupadd' ? '分類先> ' : a:purpose ==# 'grouporg' ? '整理> ' : a:purpose ==# 'markpick' ? '印> ' : a:purpose ==# 'open' ? '開く> ' : 'リンク> '),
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
  if l:group
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\):"')
  elseif a:purpose ==# 'markpick' || get(a:ctx, 'only_marks', 0)
    call filter(l:opts, 'v:val !~# "^--bind=\\%(tab\\|btab\\|ctrl-t\\|ctrl-d\\|ctrl-a\\|right\\|left\\|ctrl-l\\|load\\):"')
  endif
  if a:purpose ==# 'grouporg'
    " 整理の画面: 選ぶ・操作はこの画面の中のキーで（Enter / Esc は状態を見て python が決める）
    let l:Toggle = 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' toggle {2})+' . l:list . '+' . l:head
    let l:End = {op -> 'execute-silent(' . l:py . 'act ' . shellescape(l:st) . ' opend ' . op . ' {2} {q})+accept'}
    call extend(l:opts, [
          \ '--bind=tab:' . l:Toggle, '--bind=ctrl-space:' . l:Toggle,
          \ '--bind=ctrl-o:' . l:Move('opstart move {2}'), '--bind=ctrl-g:' . l:Move('opstart merge {2}'),
          \ '--bind=ctrl-n:' . l:End('make'), '--bind=ctrl-r:' . l:End('rename'),
          \ '--bind=ctrl-x:' . l:End('dissolve'), '--bind=ctrl-u:' . l:End('root'),
          \ '--bind=enter:transform(' . l:py . 'key ' . shellescape(l:st) . ' enter {1} {2} {q})',
          \ '--bind=esc:transform(' . l:py . 'key ' . shellescape(l:st) . ' esc)'])
  endif
  if l:multi | call extend(l:opts, ['--multi', '--bind=ctrl-space:toggle+down']) | endif
  if has_key(a:ctx, 'query') | call add(l:opts, '--query=' . a:ctx.query) | endif
  let l:cmd = 'fzf ' . join(map(l:opts, 'shellescape(v:val)')) . ' > ' . shellescape(l:out)
  let g:the_note_browse_cmd = l:cmd
  let l:ctx = extend(copy(a:ctx), {'purpose': a:purpose, 'out': l:out, 'st': l:st})
  let l:buf = term_start(['sh', '-c', l:cmd], {'hidden': 1, 'term_finish': 'close',
        \ 'exit_cb': {j, status -> timer_start(20, {-> s:done(l:ctx, status)})}})
  call popup_create(l:buf, {'minwidth': &columns * 9 / 10, 'maxwidth': &columns * 9 / 10,
        \ 'minheight': &lines * 8 / 10, 'maxheight': &lines * 8 / 10, 'border': [],
        \ 'borderchars': ['─', '│', '─', '│', '╭', '╮', '╯', '╰']})
endfunction

function! s:done(ctx, status) abort
  let l:lines = filereadable(a:ctx.out) ? readfile(a:ctx.out) : []
  call delete(a:ctx.out)
  " 整理の画面は、python が決めた操作の結果を状態から受け取る
  if get(a:ctx, 'purpose', '') ==# 'grouporg' && filereadable(a:ctx.st)
    try
      let a:ctx.result = get(json_decode(join(readfile(a:ctx.st), '')), 'result', v:null)
    catch
    endtry
  endif
  call delete(a:ctx.st)
  if a:status == 130 || empty(l:lines) | return | endif
  let l:rows = map(l:lines[1:], 'split(v:val, "\t")[0:2]')
  call the_note#browse_done(a:ctx, l:lines[0], filter(l:rows, 'len(v:val) == 3'))
endfunction
