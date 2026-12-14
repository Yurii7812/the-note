" gC: チェックボックス（2026-12-14）
"   範囲選択: 選んだ行を「- [ ] 」の行にする。全部がもうチェックボックスなら外す（チェック済みがあれば yes と打たないと外さない）
"   ノーマル: グループのノートなら、チェック付きのグループ ⇔ 普通（go の C と同じ）。ほかはカーソルの行だけを上と同じに
let s:box = '^\(\s*\)[-*+]\s\+\[\([ xX]\)\]\s\?'

function! the_note#check#normal() abort
  let l:id = expand('%:t:r')
  if the_note#call('is_group', l:id)
    silent update
    if the_note#go#run_check(l:id, '')
      silent edit
      echo 'チェック付きのグループを切り替えました'
    endif
    return
  endif
  call s:toggle(line('.'), line('.'))
endfunction

function! the_note#check#visual() abort
  let [l:a, l:b] = sort([line('v'), line('.')], 'n')
  execute "normal! \<Esc>"
  call s:toggle(l:a, l:b)
endfunction

" 印の行・関係の行・空行・区切りは対象にしない
function! s:skip(l) abort
  return a:l =~# '^\s*$' || a:l =~# '^###\s' || a:l =~# '^#\s' || a:l =~# '^\%(---\|-\)$'
        \ || a:l =~# '^\%(context\|from\|up\|parent\|refparent\|refgroup\|group\|down\|backlinks\):\s*$'
endfunction

function! the_note#check#range(a, b) abort
  call s:toggle(a:a, a:b)
endfunction

function! s:toggle(a, b) abort
  let l:rows = filter(range(a:a, a:b), '!s:skip(getline(v:val))')
  if empty(l:rows) | return | endif
  let l:all = empty(filter(copy(l:rows), 'getline(v:val) !~# s:box'))
  if l:all
    if !empty(filter(copy(l:rows), 'getline(v:val) =~# "^\\s*[-*+]\\s\\+\\[[xX]\\]"'))
      call the_note#keys#pause(1)
      try
        redraw
        let l:answer = exists('g:the_note_yes_answer') ? g:the_note_yes_answer : input('チェック済みの項目があります。外すには yes: ')
      finally
        call the_note#keys#pause(0)
      endtry
      redraw
      if l:answer !=# 'yes' | return | endif
    endif
    for l:n in l:rows
      call setline(l:n, substitute(getline(l:n), s:box, '\1', ''))
    endfor
  else
    for l:n in l:rows
      let l:l = getline(l:n)
      if l:l =~# s:box | continue | endif
      let l:m = matchlist(l:l, '^\(\s*\)\([-*+]\s\+\)\?\(.*\)$')
      call setline(l:n, l:m[1] . '- [ ] ' . l:m[3])
    endfor
  endif
endfunction
