" the-note: up と down だけの、ごく小さなノート
if exists('g:loaded_the_note') | finish | endif
let g:loaded_the_note = 1

if !exists('g:the_note_dir')
  let g:the_note_dir = expand('~/notes')
endif

command! TheNoteIndex   call the_note#index()
command! TheNoteDiary   call the_note#diary()
command! TheNoteFind    call the_note#find()
command! TheNoteRebuild call the_note#rebuild()

augroup the_note
  autocmd!
  autocmd BufRead,BufNewFile *.md call the_note#setup()
  autocmd BufEnter *.md call the_note#panel_refresh()
augroup END

" \i と \d はどこからでも
nnoremap <silent> <Leader>i :TheNoteIndex<CR>
nnoremap <silent> <Leader>d :TheNoteDiary<CR>
