" the-note: up と down だけの、ごく小さなノート
if exists('g:loaded_the_note') | finish | endif
let g:loaded_the_note = 1

" vault（ノートを置くフォルダ）: ~/.config/the-note/vaults の1行目。無ければ ~/notes
if !exists('g:the_note_dir')
  let g:the_note_dir = the_note#vault#current()
endif

command! TheNoteIndex   call the_note#index()
command! TheNoteDiary   call the_note#diary()
command! TheNoteRebuild call the_note#rebuild()

augroup the_note
  autocmd!
  autocmd BufRead,BufNewFile *.md call the_note#setup()
  autocmd BufEnter *.md call the_note#panel_refresh()
  " いちばん下の行に、そのとき使えるキーを常に出す（autoload/the_note/keys.vim）
  if has('popupwin')
    autocmd BufEnter *.md call the_note#keys#show()
  endif
augroup END

" gj と gi はどこからでも
command! TheNoteManual call the_note#manual()
nnoremap <silent> gj :call the_note#journal()<CR>
nnoremap <silent> gi :TheNoteIndex<CR>
" gh: ホーム（設定・AI・ヘルプ）。gC はノートの中でチェックボックス（AI 接続は gh から）
nnoremap <silent> gh :call the_note#home#open()<CR>
nnoremap <silent> g+ :call the_note#size#font('+1')<CR>
nnoremap <silent> g- :call the_note#size#font('-1')<CR>
nnoremap <silent> g= :call the_note#size#font('reset')<CR>

" 大きさ（Gnosis と同じ \+ \- \=）
command! -nargs=? TheNoteFontSize call the_note#size#font(<q-args>)
command! -nargs=* TheNoteWindow   call the_note#size#window(<f-args>)
command! -nargs=0 TheNoteWindowNow call the_note#size#window_now()
command! -nargs=? -complete=customlist,s:onoff TheNoteMaximize call the_note#size#maximize(<q-args>)
function! s:onoff(...) abort
  return ['on', 'off']
endfunction

" vault を選ぶ・切り替える
command! -nargs=? -complete=dir TheNoteVault call the_note#vault#choose(<q-args>)

" gm 指定のアプリで開く（:TheNoteOpenApp で決める。default で既定のアプリ）
command! -nargs=? TheNoteOpenApp call the_note#open#set(<q-args>)

" ほかの AI がノートを読み書きできる入口（MCP）。the-note として起動したときだけ動く
command! TheNoteMcp call the_note#mcp#info()
command! TheNoteAi call the_note#mcp#screen()
command! TheNoteMcpStart call the_note#mcp#start()
command! TheNoteMcpStop call the_note#mcp#stop()
