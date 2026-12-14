" 区切り（--- と -）と tag の操作（形式 3・2026-12-14）: gt・ga・タイトルの選び方（gs の l / r と共用）。
" ブロックの解析は bin/thenote.py の parse_blocks だけを使う（the_note#py）。

" 今のバッファの元の行（YAML を含む）と、カーソルの行（0 から）
function! s:here() abort
  let l:full = the_note#call('full_lines', bufnr('%'))
  return [l:full, line('.') - 1 + the_note#call('yoff')]
endfunction

function! s:block(lines, k) abort
  return the_note#py('_tn.block_info(_A(1), _A(2))', a:lines, a:k)
endfunction

function! s:auto(lines, k) abort
  return the_note#py('_tn.auto_at(_A(1), _A(2))', a:lines, a:k)
endfunction

function! s:titles(lines, k) abort
  return the_note#py('_tn.titles_at(_A(1), _A(2))', a:lines, a:k)
endfunction

" 試験: g:the_note_pick に答え（番号。-1 は Esc）を並べておく
function! s:menu(title, items) abort
  if !empty(get(g:, 'the_note_pick', [])) | return remove(g:the_note_pick, 0) | endif
  let s:menu_choice = -1
  let l:win = popup_menu(a:items, {'title': ' ' . a:title . ' ', 'padding': [0, 1, 0, 1],
        \ 'callback': {id, r -> execute('let s:menu_choice = ' . (r > 0 ? r - 1 : -1))}})
  while popup_getpos(l:win) != {}
    redraw
    let l:c = getcharstr()
    call popup_filter_menu(l:win, l:c)
  endwhile
  return s:menu_choice
endfunction

" タイトルを決める: 既にあるタイトル・新しく書く・自動。Esc なら v:none
function! the_note#blocks#ask_title(titles, auto) abort
  if empty(a:titles)
    let l:t = the_note#call('ask_name', 'タイトル（空なら自動）: ', a:auto)
    return l:t is v:none ? v:none : (l:t ==# '' ? a:auto : l:t)
  endif
  let l:items = copy(a:titles) + ['新しく書く…', '自動: ' . a:auto]
  let l:n = s:menu('タイトル', l:items)
  if l:n < 0 | return v:none | endif
  if l:n < len(a:titles) | return a:titles[l:n] | endif
  if l:n == len(a:titles)
    let l:t = the_note#call('ask_name', 'タイトル: ', '')
    return l:t is v:none ? v:none : (l:t ==# '' ? a:auto : l:t)
  endif
  return a:auto
endfunction

" gs の l / r: 相手のブロックのタイトル。0 個は自動・1 個はそのまま・2 個以上だけ選ぶ（同じ名前は1つ）
function! the_note#blocks#link_title(lines, k) abort
  let l:titles = s:titles(a:lines, a:k)
  if empty(l:titles) | return s:auto(a:lines, a:k) | endif
  if len(l:titles) == 1 | return l:titles[0] | endif
  let l:n = s:menu('タイトル', l:titles)
  return l:n < 0 ? v:none : l:titles[l:n]
endfunction

function! s:apply(full, view) abort
  call the_note#call('set_buffer', bufnr('%'), a:full)
  call winrestview(a:view)
  silent write
endfunction

" gt: カーソルのある区切り（大か小）に tag を足す。題の所ならノート全体の所属
function! the_note#blocks#tag(...) abort
  let [l:full, l:k] = s:here()
  let l:view = winsaveview()
  if a:0
    " 範囲選択: その範囲を - で区切って小ブロックにしてから
    let l:r = the_note#py('_tn.split_range(_A(1), int(_A(2)), int(_A(3)))', l:full, a:1, a:2)
    let [l:full, l:k] = [l:r[0], l:r[1]]
  endif
  let l:b = s:block(l:full, l:k)
  let l:group = the_note#tag#choose_group('Tag: ', [expand('%:t:r')])
  if l:group ==# '' | return | endif
  let l:path = the_note#py('_tn.file_paths(_A(1))["fwd"].get(_A(2), "")', the_note#call('dir'), l:group)
  if l:path ==# ''
    echohl WarningMsg | echomsg 'the-note: そのグループのパスが分かりません' | echohl None
    return
  endif
  if l:b.kind ==# 'head'
    " ノート全体の所属（題の下の tag:）は今までの親の仕組みで
    call the_note#call('add_up_here', l:group)
    return
  endif
  let l:title = the_note#blocks#ask_title(s:titles(l:full, l:k), s:auto(l:full, l:k))
  if l:title is v:none | return | endif
  let l:r = the_note#py('_tn.add_tag_at(_A(1), _A(2), _A(3), _A(4), _A(5))', l:full, l:k, l:path, l:title, expand('%:t:r'))
  if !l:r[1]
    echomsg 'the-note: 同じ tag がもうあります'
    return
  endif
  call s:apply(l:r[0], l:view)
endfunction

function! the_note#blocks#tag_visual() abort
  let l:a = min([line('v'), line('.')]) - 1 + the_note#call('yoff')
  let l:b = max([line('v'), line('.')]) - 1 + the_note#call('yoff')
  execute "normal! \<Esc>"
  call the_note#blocks#tag(l:a, l:b)
endfunction

" ga: カーソルのあるブロックの tag のタイトルを変える（Space で複数・Enter で決める・Esc でやめる）
function! the_note#blocks#rename() abort
  let [l:full, l:k] = s:here()
  let l:b = s:block(l:full, l:k)
  if empty(l:b.tags)
    echomsg 'the-note: このブロックに tag はありません'
    return
  endif
  let l:picks = s:choose_tags(l:b.tags, l:k)
  if empty(l:picks) | return | endif
  let l:old = get(l:b.tags[l:picks[0]], 'title', '')
  let l:title = the_note#call('ask_name', 'タイトル: ', l:old)
  if l:title is v:none | return | endif
  let l:r = the_note#py('_tn.rename_at(_A(1), _A(2), _A(3), _A(4))', l:full, l:k, l:picks, l:title)
  if !empty(l:r[1])
    echohl WarningMsg | echomsg 'the-note: 同じグループに同じタイトルの tag ができるので変えませんでした（' . len(l:r[1]) . ' 件）' | echohl None
  endif
  if l:r[0] !=# l:full | call s:apply(l:r[0], winsaveview()) | endif
endfunction

" tag を選ぶ（j/k・↑↓ で動く・Space で選ぶ／外す・Enter で決める・Esc でやめる）。選ばずに Enter ならカーソルの所
" 試験: g:the_note_tag_keys に押すキーを並べておく
function! s:choose_tags(tags, k) abort
  let l:rows = map(copy(a:tags), 'get(v:val, "path", "") !=# "" ? v:val.path . "(" . get(v:val, "title", "") . ")" : v:val.label')
  let l:cur = 0
  for l:i in range(len(a:tags))
    if a:tags[l:i].line == a:k | let l:cur = l:i | endif
  endfor
  let l:sel = {}
  let l:keys = get(g:, 'the_note_tag_keys', [])
  let l:win = empty(l:keys) ? popup_create([], {'title': ' tag のタイトルを変える ', 'padding': [0, 1, 0, 1], 'border': []}) : 0
  try
    while 1
      if l:win
        call popup_settext(l:win, map(range(len(l:rows)), '(v:val == l:cur ? "› " : "  ") . (has_key(l:sel, v:val) ? "[x] " : "[ ] ") . l:rows[v:val]'))
        redraw
      endif
      let l:c = empty(l:keys) ? getcharstr() : remove(l:keys, 0)
      if l:c ==# "\<Esc>" || l:c ==# 'q' | return [] | endif
      if l:c ==# 'j' || l:c ==# "\<Down>" | let l:cur = (l:cur + 1) % len(l:rows) | endif
      if l:c ==# 'k' || l:c ==# "\<Up>" | let l:cur = (l:cur + len(l:rows) - 1) % len(l:rows) | endif
      if l:c ==# ' '
        if has_key(l:sel, l:cur) | call remove(l:sel, l:cur) | else | let l:sel[l:cur] = 1 | endif
      endif
      if l:c ==# "\<CR>"
        return empty(l:sel) ? [l:cur] : sort(map(keys(l:sel), 'str2nr(v:val)'), 'n')
      endif
    endwhile
  finally
    if l:win | call popup_close(l:win) | endif
  endtry
endfunction
