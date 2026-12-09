" 使い方: NOTES=仮のフォルダ vim -Nu NONE -i NONE -es -S test/run.vim
set nocompatible hidden
let &rtp = fnamemodify(expand('<sfile>:p:h'), ':h') . ',' . &rtp
let g:the_note_dir = $NOTES
runtime plugin/the_note.vim
let g:fail = []
function! Ok(cond, msg) abort
  if !a:cond | call add(g:fail, a:msg) | endif
endfunction
function! Body(id) abort
  return readfile(g:the_note_dir . '/' . a:id . '.md')
endfunction

" 1. 日記
TheNoteDiary
let s:day = expand('%:t:r')
call Ok(getline(1) ==# '# ' . strftime('%Y-%m-%d'), '日記の題')
call Ok(getline(2) ==# 'up:', '日記の up')
let s:group = matchstr(getline(3), '\d\{14}')
call Ok(index(Body(s:group), '[' . strftime('%Y-%m-%d') . '](' . s:day . '.md)') >= 0, '日記の down')
TheNoteDiary
call Ok(expand('%:t:r') ==# s:day, '同じ日の日記を開く')
call Ok(Body(s:group)[1:2] ==# ['up:', '[index](index.md)'], '日記の up は index: ' . string(Body(s:group)))
call Ok(Body('index')[-2:] ==# ['down:', '[日記](' . s:group . '.md)'], 'index の down: ' . string(Body('index')))
TheNoteIndex
call Ok(expand('%:t') ==# 'index.md', 'index を開く')
TheNoteDiary

" 2. \h: 子を作り、直下にリンク
call setline(5, '本文の行')
call cursor(5, 1)
call the_note#new_child(1, '子A')
stopinsert
let s:a = expand('%:t:r')
call Ok(s:a !=# s:day, '\h で子へ移る')
call Ok(getline(1) ==# '# 子A', '子の題')
let s:dl = Body(s:day)
call Ok(s:dl[5] ==# '[子A](' . s:a . '.md)', '直下にリンク: ' . string(s:dl))
call Ok(s:dl[-2:] ==# ['down:', '[子A](' . s:a . '.md)'], '親の down: ' . string(s:dl))

" 3. 題を変えて保存 → 親の down の名前が追従
call setline(1, '# 子A改')
write
call Ok(Body(s:day)[-1] ==# '[子A改](' . s:a . '.md)', '題の追従: ' . string(Body(s:day)))

" 4. up を外す → 親の down から消える
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call the_note#new_child(0, '子B')
stopinsert
let s:b = expand('%:t:r')
call Ok(Body(s:day)[-2:] ==# ['[子A改](' . s:a . '.md)', '[子B](' . s:b . '.md)'], '\n の down: ' . string(Body(s:day)))
call deletebufline('%', 2, 3)
write
call Ok(Body(s:day)[-1] ==# '[子A改](' . s:a . '.md)', 'up を外す: ' . string(Body(s:day)))

" 5. up を B に付け替え → B に down ができる
execute 'edit' fnameescape(g:the_note_dir . '/' . s:a . '.md')
call setline(3, '[x](' . s:b . '.md)')
write
call Ok(getline(3) ==# '[子B](' . s:b . '.md)', 'up の名前の追従: ' . getline(3))
call Ok(Body(s:b)[-2:] ==# ['down:', '[子A改](' . s:a . '.md)'], 'B の down: ' . string(Body(s:b)))
call Ok(index(Body(s:day), 'down:') < 0, '子がいなくなれば down: も消える: ' . string(Body(s:day)))

" 6. バックリンク: 日記の本文に A へのリンクがある（up/down ではない）
call the_note#backlinks()
let s:ll = getloclist(0)
call Ok(len(s:ll) == 1 && bufname(s:ll[0].bufnr) =~# s:day, 'バックリンク: ' . string(s:ll))
lclose

" 7. 窓
call the_note#panel_toggle()
let s:pt = getbufline(bufnr('the-note-panel'), 1, '$')
call Ok(s:pt ==# ['↑ 子B', '◎ 子A改'], '窓: ' . string(s:pt))

" 8. Enter でリンク先へ
call cursor(3, 2)
call the_note#follow()
call Ok(expand('%:t:r') ==# s:b, 'Enter で開く')

" 8b. ⌫ 戻る・\. 戻るを戻す・_ 往復・Tab で次のリンク
call the_note#go_back()
call Ok(expand('%:t:r') ==# s:a, '⌫ で戻る: ' . expand('%:t:r'))
call the_note#go_forward()
call Ok(expand('%:t:r') ==# s:b, '\. で進む: ' . expand('%:t:r'))
call the_note#go_previous()
call Ok(expand('%:t:r') ==# s:a, '_ で往復 1')
call the_note#go_previous()
call Ok(expand('%:t:r') ==# s:b, '_ で往復 2')
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call cursor(1, 1)
call the_note#jump_link(1)
call Ok(line('.') == 3 && col('.') == 1, 'Tab 1: ' . line('.'))
call the_note#jump_link(1)
call Ok(getline('.') =~# s:a, 'Tab 2: ' . getline('.'))
call the_note#jump_link(0)
call Ok(line('.') == 3, 'Shift+Tab: ' . line('.'))

" 9. 作り直し: 壊した down を直す
call writefile(['# 子B', '', 'down:', '[ゴミ](00000000000000.md)'], g:the_note_dir . '/' . s:b . '.md')
bufdo set nomodified
%bwipeout!
TheNoteRebuild
call Ok(Body(s:b)[-1] ==# '[子A改](' . s:a . '.md)', '作り直し: ' . string(Body(s:b)))

if empty(g:fail)
  call writefile(['ok'], $NOTES . '/../result')
else
  call writefile(g:fail, $NOTES . '/../result')
endif
qall!
