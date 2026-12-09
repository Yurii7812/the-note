" vault（ノートを置くフォルダ）
" ~/.config/the-note/vaults に1行に1つ。1行目が今の vault（新しく使ったものほど上）

function! s:file() abort
  let l:base = empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME
  return l:base . '/the-note/vaults'
endfunction

function! the_note#vault#list() abort
  let l:list = filereadable(s:file()) ? readfile(s:file()) : []
  return filter(map(l:list, 'trim(v:val)'), 'v:val !=# ""')
endfunction

function! the_note#vault#current() abort
  let l:list = the_note#vault#list()
  return empty(l:list) ? expand('~/notes') : expand(l:list[0])
endfunction

function! s:remember(dir) abort
  let l:list = filter(the_note#vault#list(), 'expand(v:val) !=# a:dir')
  call mkdir(fnamemodify(s:file(), ':h'), 'p')
  call writefile([a:dir] + l:list, s:file())
endfunction

function! s:switch(dir) abort
  let l:dir = substitute(fnamemodify(expand(a:dir), ':p'), '/$', '', '')
  if l:dir ==# '' | return | endif
  if !isdirectory(l:dir)
    if confirm(l:dir . ' はありません。作りますか？', "&Yes\n&No", 2) != 1
      return
    endif
    call mkdir(l:dir, 'p')
  endif
  call s:remember(l:dir)
  let g:the_note_dir = l:dir
  call the_note#index()
  redraw
  echo 'vault: ' . l:dir
endfunction

" 引数があればそのフォルダへ。無ければ覚えている一覧から選ぶ
function! the_note#vault#choose(arg) abort
  if a:arg !=# ''
    call s:switch(a:arg)
    return
  endif
  let l:list = the_note#vault#list()
  if empty(l:list) | let l:list = [g:the_note_dir] | endif
  let l:menu = ['vault を選ぶ（今: ' . g:the_note_dir . '）']
  for l:i in range(len(l:list))
    call add(l:menu, (l:i + 1) . '. ' . l:list[l:i])
  endfor
  call add(l:menu, (len(l:list) + 1) . '. 別のフォルダを入力する')
  let l:n = inputlist(l:menu)
  if l:n >= 1 && l:n <= len(l:list)
    call s:switch(l:list[l:n - 1])
  elseif l:n == len(l:list) + 1
    let l:dir = input('フォルダ: ', '', 'dir')
    redraw
    if l:dir !=# '' | call s:switch(l:dir) | endif
  endif
endfunction
