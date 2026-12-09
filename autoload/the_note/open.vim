" gm  今のノートを指定のアプリで開く
" アプリは ~/.config/the-note/open_app の1行目（コマンド。例: typora / code / obsidian）。
" 無ければ既定のアプリ（xdg-open）。:TheNoteOpenApp コマンド で決める（引数なしで今の設定を出す）

function! s:file() abort
  let l:base = empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME
  return l:base . '/the-note/open_app'
endfunction

function! the_note#open#app() abort
  let l:app = filereadable(s:file()) ? trim(get(readfile(s:file(), '', 1), 0, '')) : ''
  return l:app ==# '' ? 'xdg-open' : l:app
endfunction

function! the_note#open#set(app) abort
  if a:app ==# ''
    echo '開くアプリ: ' . the_note#open#app()
    return
  endif
  call mkdir(fnamemodify(s:file(), ':h'), 'p')
  call writefile([a:app ==# 'default' ? '' : a:app], s:file())
  echo '開くアプリ: ' . the_note#open#app()
endfunction

function! the_note#open#current() abort
  let l:file = expand('%:p')
  if l:file ==# '' | return | endif
  if &modified | silent update | endif
  let l:app = the_note#open#app()
  if !executable(split(l:app)[0])
    echohl WarningMsg | echo 'アプリが見つかりません: ' . l:app . '（:TheNoteOpenApp で決める）' | echohl None
    return
  endif
  call system('setsid -f ' . l:app . ' ' . shellescape(l:file) . ' >/dev/null 2>&1 </dev/null')
  echo l:app . ' で開きました'
endfunction
