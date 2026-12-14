" gh: ホーム（設定）。AI 接続・AI に許すこと・AI向けマニュアル・言語・vault・操作ガイド（2026-12-14）
" 設定は vault の .the-note/settings.json（AI の道具も同じファイルを読む）
let s:levels = ['read', 'write', 'all']
let s:level_names = {'read': '読むだけ（何も変えない）',
      \ 'write': '書くまで（AI のノート・追記だけ。分類・所属・印・改名・解体はしない）',
      \ 'all': 'すべて（分類・所属・印・改名・解体・本文の書き換えも）'}

function! s:path() abort
  return the_note#call('dir') . '/.the-note/settings.json'
endfunction

function! the_note#home#settings() abort
  let l:p = s:path()
  let l:c = filereadable(l:p) ? json_decode(join(readfile(l:p), '')) : {}
  return extend({'ai': 'write', 'manual': '', 'lang': 'ja'}, type(l:c) == v:t_dict ? l:c : {})
endfunction

function! s:save(c) abort
  call mkdir(fnamemodify(s:path(), ':h'), 'p')
  call writefile([json_encode(a:c)], s:path())
endfunction

function! s:manual_title(c) abort
  if a:c.manual !=# '' && filereadable(the_note#call('dir') . '/' . a:c.manual . '.md')
    return the_note#call('title', a:c.manual)
  endif
  return 'AI向けマニュアル（題で探す）'
endfunction

function! s:lines() abort
  let l:c = the_note#home#settings()
  return ['the-note のホーム', '',
        \ '1  操作ガイド（キーの一覧）',
        \ '2  AI 接続（つなぐ・切る・URL）',
        \ '3  AI に許すこと: ' . get(s:level_names, l:c.ai, l:c.ai),
        \ '4  AI向けマニュアル: ' . s:manual_title(l:c),
        \ '5  言語: 日本語（今は日本語だけ）',
        \ '6  vault: ' . the_note#call('dir'),
        \ '', '数字で選ぶ ・ 3 は押すたびに切り替え ・ q / Esc 閉じる']
endfunction

function! the_note#home#open() abort
  if exists('s:win') && index(popup_list(), s:win) >= 0
    call popup_close(s:win)
    return
  endif
  let s:win = popup_create(s:lines(), {'title': ' ホーム ', 'border': [], 'padding': [0, 1, 0, 1],
        \ 'minwidth': 50, 'maxwidth': &columns - 6, 'mapping': 0, 'filter': function('s:filter')})
endfunction

function! s:filter(win, key) abort
  if a:key ==# 'q' || a:key ==# "\<Esc>" || a:key ==# 'h'
    call popup_close(a:win)
  elseif a:key ==# '1'
    call popup_close(a:win)
    call timer_start(0, {-> the_note#help()})
  elseif a:key ==# '2'
    call popup_close(a:win)
    call timer_start(0, {-> the_note#mcp#screen()})
  elseif a:key ==# '3'
    call the_note#home#cycle_ai()
    call popup_settext(a:win, s:lines())
  elseif a:key ==# '4'
    call popup_close(a:win)
    call timer_start(0, {-> s:choose_manual()})
  elseif a:key ==# '6'
    call popup_close(a:win)
    call timer_start(0, {-> feedkeys(":TheNoteVault\<CR>", 'n')})
  endif
  return 1
endfunction

function! the_note#home#cycle_ai() abort
  let l:c = the_note#home#settings()
  let l:c.ai = s:levels[(index(s:levels, l:c.ai) + 1) % len(s:levels)]
  call s:save(l:c)
  return l:c.ai
endfunction

" マニュアルを選ぶ: 題に「マニュアル」があるノートと、今開いているノート
function! s:choose_manual() abort
  let l:dir = the_note#call('dir')
  let s:cands = []
  for l:p in glob(l:dir . '/*.md', 0, 1)
    let l:id = fnamemodify(l:p, ':t:r')
    if l:id =~# '^\d\{14}$'
      let l:t = the_note#call('title', l:id)
      if l:t =~# 'マニュアル' | call add(s:cands, [l:id, l:t]) | endif
    endif
  endfor
  let l:cur = expand('%:t:r')
  if l:cur =~# '^\d\{14}$' && empty(filter(copy(s:cands), 'v:val[0] ==# l:cur'))
    call add(s:cands, [l:cur, the_note#call('title', l:cur) . '（今のノート）'])
  endif
  call insert(s:cands, ['', 'いつもの（題が「AI向けマニュアル」のノート）'])
  call popup_menu(map(copy(s:cands), 'v:val[1]'), {'title': ' AI向けマニュアル ', 'callback': function('s:manual_chosen')})
endfunction

function! s:manual_chosen(win, i) abort
  if a:i <= 0 | return | endif
  let l:c = the_note#home#settings()
  let l:c.manual = s:cands[a:i - 1][0]
  call s:save(l:c)
  echo 'AI向けマニュアル: ' . s:cands[a:i - 1][1]
endfunction
