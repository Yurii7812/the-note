" 画面のいちばん下の行に、そのとき使えるキーを常に出す（2026-12-13）。
" 説明はここの表（と go の表 the_note#go#keys()）だけから作る。割り当てが無いキーは出さない（廃止したキーが残らない）。
" メッセージは下から2行目に出る（the-note の vimrc は cmdheight=2）。cmdheight が 1 のときは : の入力中だけ隠す。

" 画面と同じ背景に、控えめなグレーの文字（白い帯・反転・太字にしない）。明るい背景ならやや濃いグレー
function! s:colors() abort
  if &background ==# 'light'
    highlight TheNoteKeysBar ctermfg=244 ctermbg=NONE cterm=NONE guifg=#6c7078 guibg=NONE gui=NONE
  else
    highlight TheNoteKeysBar ctermfg=245 ctermbg=NONE cterm=NONE guifg=#80858D guibg=NONE gui=NONE
  endif
endfunction
call s:colors()

" [キー, 説明, モード（割り当てを確かめる。'' は Vim の標準なので確かめない）]
" 説明するのは the-note だけのキーと、分かりにくいキーだけ（hjkl・Enter・Esc などは出さない。2026-12-13）
let s:tables = {
      \ 'normal': [['gj', '日記', 'n'], ['gi', 'Index', 'n'], ['gs', '探す', 'n'], ['go', '整理', 'n'],
      \            ['gt', '分類', 'n'], ['gl', 'リンク', 'n'], ['gn', '新しいノート', 'n'], ['ga', '印の名前', 'n'],
      \            ['gr', '題', 'n'], ['gC', 'チェック', 'n'], ['<C-j>', '新しいブロック', 'n'], ['<C-k>', '小ブロック', 'n'], ['gh', 'ホーム', 'n']],
      \ 'insert': [['<C-j>', '新しいブロック', 'i'], ['<C-k>', '小ブロック', 'i'], ['<C-l>', 'ここで分ける', 'i'], ['<C-v>', '貼る', 'i'],
      \            ['<C-t>', '時刻', 'i'], ['<C-d>', '日付', 'i']],
      \ 'visual': [['gt', '分類', 'x'], ['gC', 'チェック', 'x'], ['gl', 'リンクにする', 'x'], ['gn', '子ノートにする', 'x']],
      \ 'check':  [['<Space>', 'チェック切替', 'n']],
      \ }

let s:names = {'<CR>': 'Enter', '<BS>': '⌫', '<Esc>': 'Esc', '<Space>': 'Space', '<Tab>': 'Tab',
      \ '<S-Tab>': 'Shift+Tab', '<Left>': '←', '<Right>': '→'}

" キーの見せ方（<C-j> → Ctrl+J）
function! the_note#keys#name(k) abort
  if has_key(s:names, a:k) | return s:names[a:k] | endif
  let l:m = matchlist(a:k, '^<C-\(.\)>$')
  return empty(l:m) ? a:k : 'Ctrl+' . toupper(l:m[1])
endfunction

function! s:mapped(k, mode) abort
  return a:mode ==# '' || maparg(a:k, a:mode) !=# ''
endfunction

" 表 → 「キー 説明」の並び（割り当てのあるものだけ）
function! the_note#keys#items(table) abort
  return map(filter(copy(a:table), 's:mapped(v:val[0], v:val[2])'),
        \ 'the_note#keys#name(v:val[0]) . " " . v:val[1]')
endfunction

" 1行に収める。入らない分は落とし、最後の tail（? 全部 など）は必ず残す
function! the_note#keys#line(head, items, tail) abort
  let l:t = a:head
  let l:end = a:tail ==# '' ? '' : '  ' . a:tail
  for l:i in a:items
    let l:next = (l:t ==# '' ? '' : l:t . '  ') . l:i
    if strdisplaywidth(l:next . l:end) > &columns - 1 | break | endif
    let l:t = l:next
  endfor
  return l:t . l:end
endfunction

function! s:text() abort
  if exists('b:the_note_go')
    return the_note#go#bar()
  endif
  if !the_note#call('is_note', expand('%:p')) | return '' | endif
  let l:m = mode()
  if l:m =~# '^[iR]'
    return the_note#keys#line('入力', the_note#keys#items(s:tables.insert), '')
  elseif l:m =~# "^[vV\<C-v>]"
    return the_note#keys#line('選択', the_note#keys#items(s:tables.visual), '')
  endif
  let l:items = the_note#keys#items(s:tables.normal)
  if !empty(get(b:, 'the_note_task_members', {}))
    let l:items = the_note#keys#items(s:tables.check) + l:items
  endif
  return the_note#keys#line('', l:items, '')
endfunction

" 出す・中身を今の状態に合わせる
function! the_note#keys#show() abort
  " ポップアップの中（探す画面の端末など）にいる間は何もしない（触ると E863）
  if win_gettype() ==# 'popup' || !empty(filter(popup_list(), 'v:val != get(g:, "the_note_go_pop", 0) && getbufvar(winbufnr(v:val), "&buftype") ==# "terminal"'))
    return
  endif
  if get(s:, 'off', 0) || &buftype ==# 'terminal' || mode() =~# '^[t!r]'
        \ || (mode() =~# '^c' && &cmdheight < 2)
    call s:hide()
    return
  endif
  try
    call s:put(s:text())
  catch
    " 画面を変えられない時（入力の途中など）は出さない。エラーを出してキーを止めない
  endtry
endfunction

function! s:put(t) abort
  let l:t = a:t
  " ほかのポップアップ（探す画面の端末・一覧など）が出ている間は、触らない
  let l:me = get(g:, 'the_note_go_pop', 0)
  if !empty(filter(popup_list(), 'v:val != l:me && get(popup_getpos(v:val), "visible", 0)'))
    return
  endif
  if l:t ==# '' | call s:hide() | return | endif
  let l:opt = {'line': &lines, 'col': 1, 'minwidth': &columns, 'maxwidth': &columns, 'wrap': 0,
        \ 'highlight': 'TheNoteKeysBar', 'zindex': 1}
  if get(g:, 'the_note_go_pop', 0) && !empty(popup_getpos(g:the_note_go_pop))
    call popup_settext(g:the_note_go_pop, l:t)
    call popup_move(g:the_note_go_pop, l:opt)
    call popup_show(g:the_note_go_pop)
  else
    let g:the_note_go_pop = popup_create(l:t, l:opt)
  endif
endfunction

function! s:hide() abort
  if get(g:, 'the_note_go_pop', 0) | call popup_hide(g:the_note_go_pop) | endif
endfunction

" 確認の入力などで一時的に隠す（1）・戻す（0）
function! the_note#keys#pause(on) abort
  let s:off = a:on
  if a:on | call s:hide() | else | call the_note#keys#show() | endif
endfunction

function! s:later() abort
  if get(s:, 'timer', -1) >= 0 | return | endif
  let s:timer = timer_start(0, {-> [execute('let s:timer = -1'), the_note#keys#show()]})
endfunction

function! the_note#keys#text() abort
  return s:text()
endfunction

augroup the_note_keys
  autocmd!
  autocmd BufEnter,WinEnter,VimResized,CmdlineLeave * call the_note#keys#show()
  autocmd ColorScheme,OptionSet background * call s:colors()
  " モードの切り替えの途中では画面を触らず、落ち着いてから出す
  autocmd ModeChanged * call s:later()
  autocmd CmdlineEnter * if &cmdheight < 2 | call s:hide() | endif
augroup END
