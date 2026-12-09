" the-note の大きさ（文字の大きさ・窓の大きさ）
" 保存先: ~/.config/the-note/settings（起動コマンドが読む）
"   font_size=13
"   maximized=1     （1 = 大画面で開く・0 = columns × rows で開く）
"   columns=100
"   rows=35
" 文字の大きさは、the-note の窓（Konsole）ならその場で変わる。
" 窓の大きさは次に開いたときから。

let s:min = 6
let s:max = 48
let s:defaults = {'font_size': 13, 'maximized': 1, 'columns': 100, 'rows': 35}

function! s:file() abort
  let l:base = empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME
  return l:base . '/the-note/settings'
endfunction

function! the_note#size#read() abort
  let l:d = copy(s:defaults)
  if filereadable(s:file())
    for l:line in readfile(s:file())
      let l:m = matchlist(l:line, '^\(\w\+\)=\(\d\+\)$')
      if !empty(l:m) && has_key(l:d, l:m[1])
        let l:d[l:m[1]] = str2nr(l:m[2])
      endif
    endfor
  endif
  return l:d
endfunction

function! s:write(d) abort
  call mkdir(fnamemodify(s:file(), ':h'), 'p')
  call writefile(map(['font_size', 'maximized', 'columns', 'rows'], 'v:val . "=" . a:d[v:val]'), s:file())
endfunction

function! s:dbus(method, ...) abort
  if empty($KONSOLE_DBUS_SERVICE) || empty($KONSOLE_DBUS_SESSION) | return v:null | endif
  if executable('qdbus6') || executable('qdbus')
    let l:cmd = [executable('qdbus6') ? 'qdbus6' : 'qdbus', $KONSOLE_DBUS_SERVICE,
          \ $KONSOLE_DBUS_SESSION, 'org.kde.konsole.Session.' . a:method] + a:000
  elseif executable('gdbus')
    let l:cmd = ['gdbus', 'call', '--session', '--dest', $KONSOLE_DBUS_SERVICE,
          \ '--object-path', $KONSOLE_DBUS_SESSION, '--method',
          \ 'org.kde.konsole.Session.' . a:method] + a:000
  else
    return v:null
  endif
  let l:out = system(join(map(l:cmd, 'shellescape(v:val)')) . ' 2>/dev/null')
  if v:shell_error | return v:null | endif
  return trim(substitute(l:out, '^(''\(.*\)'',)\s*$', '\1', ''))
endfunction

" 文字の大きさ: '+1' / '-1' / '16' / 'reset'（引数なしは今の大きさを出す）
function! the_note#size#font(arg) abort
  let l:d = the_note#size#read()
  if a:arg ==# ''
    echo '文字の大きさ: ' . l:d.font_size
    return
  elseif a:arg ==# 'reset'
    let l:n = s:defaults.font_size
  elseif a:arg =~# '^[+-]\d\+$'
    let l:n = l:d.font_size + str2nr(a:arg)
  elseif a:arg =~# '^\d\+$'
    let l:n = str2nr(a:arg)
  else
    echohl WarningMsg | echo '数か +1 / -1 / reset' | echohl None
    return
  endif
  let l:n = max([s:min, min([s:max, l:n])])
  let l:d.font_size = l:n
  call s:write(l:d)
  let l:want = 'TheNote-' . l:n
  let l:live = 0
  if !empty($THE_NOTE_WINDOW)
    call s:dbus('setProfile', l:want)
    let l:live = s:dbus('profile') ==# l:want
  endif
  redraw
  echo '文字の大きさ: ' . l:n . (l:live ? '' : '（次に the-note の窓を開いたときから）')
endfunction

" 窓の大きさ（文字の数）: 横 縦（引数なしは今の設定を出す）
function! the_note#size#window(...) abort
  let l:d = the_note#size#read()
  if a:0 == 0
    echo '窓の大きさ: 横 ' . l:d.columns . ' × 縦 ' . l:d.rows
    return
  endif
  if a:0 != 2 || a:1 !~# '^\d\+$' || a:2 !~# '^\d\+$'
    echohl WarningMsg | echo '使い方: :TheNoteWindow 横 縦（例 :TheNoteWindow 100 35）' | echohl None
    return
  endif
  let l:d.columns = max([20, str2nr(a:1)])
  let l:d.rows = max([5, str2nr(a:2)])
  call s:write(l:d)
  echo '窓の大きさ: 横 ' . l:d.columns . ' × 縦 ' . l:d.rows . '（次に the-note の窓を開いたときから）'
endfunction

" 今の窓の大きさをそのまま覚える
function! the_note#size#window_now() abort
  call the_note#size#window(string(&columns), string(&lines))
endfunction

" 大画面で開くか: on / off（引数なしは今の設定を出す）
function! the_note#size#maximize(arg) abort
  let l:d = the_note#size#read()
  if a:arg ==# 'on' || a:arg ==# 'off'
    let l:d.maximized = a:arg ==# 'on'
    call s:write(l:d)
  elseif a:arg !=# ''
    echohl WarningMsg | echo '使い方: :TheNoteMaximize on / off' | echohl None
    return
  endif
  echo '大画面で開く: ' . (l:d.maximized ? 'on' : 'off（横 ' . l:d.columns . ' × 縦 ' . l:d.rows . '）')
        \ . (a:arg ==# '' ? '' : '（次に the-note の窓を開いたときから）')
endfunction
