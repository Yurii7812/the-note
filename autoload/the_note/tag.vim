" gt とグループ内 go の参照登録で共用する Vim の候補ポップアップ。
function! s:py() abort
  return 'python3 -I ' . shellescape(the_note#call('root') . '/bin/the-note-browse')
endfunction

function! s:state_file(name) abort
  return the_note#call('dir') . '/.the-note/' . a:name . '.json'
endfunction

function! s:read_json(name, fallback) abort
  try
    let l:data = json_decode(join(readfile(s:state_file(a:name)), ''))
    if type(l:data) == type(a:fallback) | return l:data | endif
  catch /^Vim/
  endtry
  return a:fallback
endfunction

function! s:write_json(name, data) abort
  let l:path = s:state_file(a:name)
  call mkdir(fnamemodify(l:path, ':h'), 'p')
  let l:temp = l:path . '.' . getpid()
  try
    if writefile([json_encode(a:data)], l:temp) != 0 || rename(l:temp, l:path) != 0
      throw 'the-note: ' . l:path . ' を保存できません'
    endif
  finally
    if filereadable(l:temp) | call delete(l:temp) | endif
  endtry
endfunction

function! the_note#tag#scopes() abort
  return s:read_json('ranges', {})
endfunction

function! the_note#tag#save_scopes(scopes) abort
  call s:write_json('ranges', a:scopes)
endfunction

function! the_note#tag#scope(scopes, key, group, text, added) abort
  let l:entry = get(a:scopes, a:key, {})
  if a:text ==# ''
    if !empty(l:entry)
      let l:entry.whole = uniq(sort(get(l:entry, 'whole', []) + [a:group]))
    endif
  elseif a:added
    if empty(l:entry)
      let l:entry = {'text': a:text, 'col': 1, 'groups': []}
      let a:scopes[a:key] = l:entry
    endif
    if has_key(l:entry, 'groups')
      let l:entry.groups = uniq(sort(l:entry.groups + [a:group]))
    endif
  endif
endfunction

function! s:catalog() abort
  let l:out = system(s:py() . ' tag-catalog ' . shellescape(the_note#call('dir')))
  if v:shell_error | throw 'the-note: タグの候補を読み込めません' | endif
  return json_decode(l:out)
endfunction

function! s:query(text) abort
  return trim(substitute(trim(a:text), '^#', '', ''))
endfunction

function! s:new_tag(query) abort
  if a:query ==# '' || a:query =~# '^/\|/$\|//\|[[:cntrl:]#\[\]]' | return {} | endif
  let l:parts = split(a:query, '/', 1)
  if !empty(filter(copy(l:parts), 'trim(v:val) ==# "" || trim(v:val) !=# v:val')) | return {} | endif
  for l:i in range(len(l:parts) - 1, 1, -1)
    let l:path = join(l:parts[: l:i - 1], '/')
    let l:matches = filter(copy(s:picker.catalog), 'v:val.path ==# l:path')
    if !empty(l:matches)
      return {'id': '', 'path': a:query, 'parent': l:matches[0].id, 'create': l:parts[l:i :]}
    endif
  endfor
  return {'id': '', 'path': a:query, 'parent': 'index', 'create': l:parts}
endfunction

function! s:matches(path, query) abort
  let l:query = tolower(a:query)
  let l:path = tolower(a:path)
  if stridx(l:query, '/') < 0 | return stridx(l:path, l:query) >= 0 | endif
  let l:parts = split(l:query, '/', 1)
  let l:actual = split(l:path, '/', 1)
  for l:i in range(len(l:actual) - len(l:parts) + 1)
    let l:j = 0
    while l:j < len(l:parts) && stridx(l:actual[l:i + l:j], l:parts[l:j]) >= 0
      let l:j += 1
    endwhile
    if l:j == len(l:parts) | return 1 | endif
  endfor
  return 0
endfunction

function! s:refresh(force) abort
  let l:p = s:picker
  let l:query = s:query(getcmdline())
  if !a:force && l:query ==# l:p.query | return | endif
  let l:p.query = l:query
  let l:p.selected = -1
  let l:candidates = filter(copy(l:p.available), 's:matches(v:val.path, l:query)')
  if l:query ==# '' && !empty(l:p.recent)
    let l:recent = filter(copy(l:candidates), 'index(l:p.recent, v:val.id) >= 0')
    if !empty(l:recent) | let l:candidates = l:recent | endif
  endif
  let l:p.rows = l:candidates
  if l:p.create && empty(filter(copy(l:p.catalog), 'v:val.path ==# l:query'))
    let l:new = s:new_tag(l:query)
    if !empty(l:new) | call add(l:p.rows, l:new) | endif
  endif
  call s:paint()
endfunction

function! s:paint() abort
  let l:p = s:picker
  let l:height = min([8, max([1, &lines - 3])])
  let l:first = max([0, l:p.selected - l:height + 1])
  let l:text = []
  for l:i in range(l:first, min([len(l:p.rows), l:first + l:height]) - 1)
    let l:row = l:p.rows[l:i]
    call add(l:text, (l:i == l:p.selected ? '› ' : '  ') . (l:row.id ==# '' ? '作成  ' : '') . l:row.path)
  endfor
  call popup_settext(l:p.win, empty(l:text) ? ['  候補なし'] : l:text)
  redraw
endfunction

function! s:pick_key(key) abort
  let l:p = s:picker
  let l:n = len(l:p.rows)
  if a:key ==# 'Esc'
    let l:p.cancel = 1
    return "\<CR>"
  endif
  if a:key ==# 'Up' || a:key ==# 'Down'
    if l:n
      let l:p.selected = l:p.selected < 0 ? (a:key ==# 'Up' ? l:n - 1 : 0) :
            \ (l:p.selected + l:n + (a:key ==# 'Up' ? -1 : 1)) % l:n
      call s:paint()
    endif
    return ''
  endif
  let l:row = get(l:p.rows, l:p.selected < 0 ? 0 : l:p.selected, {})
  if a:key ==# 'Tab'
    return empty(l:row) ? '' : "\<C-u>" . l:row.path
  endif
  if l:p.selected < 0
    let l:query = s:query(getcmdline())
    let l:exact = filter(copy(l:p.rows), 'v:val.path ==# l:query')
    if !empty(l:exact) | let l:row = l:exact[0] | endif
  endif
  let l:p.chosen = l:row
  return "\<CR>"
endfunction

function! s:pick(prompt, exclude, create, ...) abort
  let l:catalog = s:catalog()
  if a:0 && a:1 | call add(l:catalog, {'id': 'index', 'path': 'index'}) | endif
  let l:go_bar = get(g:, 'the_note_go_pop', 0)
  let l:recent = s:read_json('recent-tags', [])
  let l:available = filter(copy(l:catalog), 'index(a:exclude, v:val.id) < 0')
  call sort(l:available, {a,b -> a.path ==# b.path ? 0 : (a.path <# b.path ? -1 : 1)})
  let l:hot = []
  for l:id in l:recent
    call extend(l:hot, filter(copy(l:available), 'v:val.id ==# l:id'))
  endfor
  call extend(l:hot, filter(copy(l:available), 'index(l:recent, v:val.id) < 0'))
  let l:win = popup_create([''], {'pos': 'botleft', 'line': &lines - 1, 'col': 1,
        \ 'maxheight': 8, 'minwidth': min([&columns, 32]), 'maxwidth': &columns,
        \ 'highlight': 'Pmenu', 'mapping': 0, 'wrap': 0})
  let s:picker = {'win': l:win, 'query': '', 'available': l:hot, 'catalog': l:catalog,
        \ 'recent': l:recent, 'create': a:create, 'selected': -1, 'chosen': {}, 'cancel': 0}
  let l:keys = ['Up', 'Down', 'Tab', 'CR', 'Esc']
  let l:saved = {}
  for l:key in l:keys
    let l:saved[l:key] = maparg('<' . l:key . '>', 'c', 0, 1)
    execute 'cnoremap <buffer><expr> <' . l:key . '> <SID>pick_key(' . string(l:key) . ')'
  endfor
  augroup the_note_tag_picker
    autocmd!
    autocmd CmdlineEnter @ call s:refresh(1)
    autocmd CmdlineChanged @ call s:refresh(0)
  augroup END
  if l:go_bar
    call popup_hide(l:go_bar)
    redraw
  endif
  try
    call input(a:prompt)
  catch /^Vim:Interrupt$/
    let s:picker.cancel = 1
  finally
    augroup the_note_tag_picker
      autocmd!
    augroup END
    for l:key in l:keys
      execute 'silent! cunmap <buffer> <' . l:key . '>'
      let l:map = l:saved[l:key]
      if !empty(l:map) && l:map.buffer | call mapset('c', 0, l:map) | endif
    endfor
    call popup_close(l:win)
    if l:go_bar | call popup_show(l:go_bar) | endif
    let l:chosen = s:picker.cancel ? {} : s:picker.chosen
    unlet s:picker
    redraw
  endtry
  return l:chosen
endfunction

function! the_note#tag#apply(items, from, ...) abort
  let l:tag = s:pick('Tag: ', [a:from], 1)
  if empty(l:tag) | return 0 | endif
  let l:res = {'op': a:from ==# '' ? 'classify' : 'move', 'from': a:from,
        \ 'items': a:items, 'names': a:0 ? a:1 : {}, 'groups': l:tag.id ==# '' ? [] : [l:tag.id],
        \ 'tag': extend({'parent': 'index', 'create': []}, l:tag)}
  let l:id = the_note#call('apply_result', {'after': 1}, l:res)
  if type(l:id) != v:t_string || l:id ==# '' | return 0 | endif
  let l:recent = [l:id] + filter(s:read_json('recent-tags', []), 'v:val !=# l:id')
  call s:write_json('recent-tags', l:recent[:19])
  return 1
endfunction

function! s:layout() abort
  if !filereadable(expand('%:p')) | return [] | endif
  let l:json = system(s:py() . ' go-order ' . shellescape(expand('%:p')))
  return v:shell_error ? [] : json_decode(l:json).blocks
endfunction

" 行の頭の印の行（ファイルの行）: その行が印のすぐ下の最初の文なら、その印の行。違えばその行
function! the_note#tag#line_head(lines, line) abort
  let l:k = a:line
  if the_note#call('mark_text', get(a:lines, l:k - 1, '')) !=# '' | return l:k | endif
  let l:j = l:k - 2
  while l:j >= 0 && (a:lines[l:j] !~# '\S' || the_note#call('in_meta', a:lines, l:j))
    if the_note#call('mark_text', a:lines[l:j]) !=# '' | return l:j + 1 | endif
    let l:j -= 1
  endwhile
  if l:j >= 0 && the_note#call('mark_text', a:lines[l:j]) !=# '' | return l:j + 1 | endif
  return l:k
endfunction

function! s:visual_items(id, blocks, lines, rows) abort
  let l:items = []
  for l:block in a:blocks
    if !l:block.k | continue | endif
    let l:end = min([l:block.hi, len(a:lines)])
    let l:selected = filter(copy(a:rows), 'l:block.lo < v:val && v:val <= l:end')
    if empty(l:selected) | continue | endif
    let l:meta = {}
    for l:i in range(l:block.lo, l:end - 1)
      if a:lines[l:i] !~# '^###\s' | continue | endif
      for l:k in range(l:i + 1, the_note#call('meta_end', a:lines, l:i))
        let l:meta[l:k + 1] = 1
      endfor
    endfor
    call filter(l:selected, '!empty(trim(a:lines[v:val - 1])) && !has_key(l:meta, v:val)')
    if empty(l:selected) | continue | endif
    let l:head = the_note#tag#line_head(a:lines, l:selected[0])
    let l:content = filter(range(l:selected[0], l:selected[-1]), '!has_key(l:meta, v:val)')
    let l:text = join(map(l:content, 'a:lines[v:val - 1]'), "\n")
    call add(l:items, ['line', a:id, l:head, l:text])
  endfor
  return l:items
endfunction

function! the_note#tag#visual() abort
  let l:id = expand('%:t:r')
  if the_note#call('is_group', l:id) | return | endif
  let l:first = min([line('v'), line('.')])
  let l:last = max([line('v'), line('.')])
  let l:go = exists('b:the_note_go')
  let l:rows = l:go ? the_note#go#source_rows(l:first, l:last) : range(l:first, l:last)
  let l:before = the_note#lines()
  let l:view = winsaveview()
  let l:text = the_note#gl(line('.'))
  execute "normal! \<Esc>"
  silent update
  let l:after = the_note#lines()
  let l:off = the_note#call('yoff')
  if l:before !=# l:after
    let l:moved = []
    for l:row in l:rows
      let l:line = get(l:before, l:row - 1, '')
      let l:to = the_note#call('find_line', l:after, l:row, l:line)
      if get(l:after, l:to - 1, v:null) ==# l:line | call add(l:moved, l:to) | endif
    endfor
    let l:rows = l:moved
  endif
  let l:full = the_note#call('full_lines', bufnr('%'))
  let l:rows = uniq(sort(map(l:rows, 'v:val + l:off'), 'n'))
  let l:items = s:visual_items(l:id, s:layout(), l:full, l:rows)
  let l:names = {}
  for l:item in l:items
    let l:first = split(l:item[3], "\n")[0]
    let l:name = strcharpart(the_note#call('default_name', l:first), 0, 40)
    if l:name !=# '' | let l:names[l:id . ':' . l:item[2]] = l:name | endif
  endfor
  if empty(l:items) || !the_note#tag#apply(l:items, '', l:names)
    normal! gv
    call winrestview(l:view)
  elseif l:go
    call the_note#go#refresh()
  else
    let l:view.lnum = the_note#call('find_line', the_note#lines(), l:view.lnum, l:text)
    call winrestview(l:view)
  endif
endfunction

function! the_note#tag#open() abort
  if exists('b:the_note_go') | return the_note#go#tag() | endif
  silent update
  let l:id = expand('%:t:r')
  if the_note#call('is_group', l:id) | return the_note#go#tag_current_link() | endif
  let l:view = winsaveview()
  let l:text = the_note#gl(line('.'))
  let l:off = the_note#call('yoff')
  let l:blocks = filter(s:layout(), 'v:val.k && v:val.lo < l:view.lnum + l:off && l:view.lnum + l:off <= v:val.hi')
  if empty(l:blocks) | return | endif
  if the_note#tag#apply([['block', l:id, l:blocks[0].k]], '')
    let l:view.lnum = the_note#call('find_line', the_note#lines(), l:view.lnum, l:text)
    call winrestview(l:view)
  endif
endfunction

function! the_note#tag#undo_snapshot() abort
  let l:token = trim(system(s:py() . ' undo-snap-token ' . shellescape(the_note#call('dir'))))
  if v:shell_error | throw 'the-note: 取り消し用の履歴を作れません' | endif
  return l:token
endfunction

function! the_note#tag#undo_seal(token) abort
  call system(s:py() . ' undo-seal ' . shellescape(the_note#call('dir')) . ' ' . shellescape(a:token))
  if v:shell_error | throw 'the-note: 取り消し用の履歴を保存できません' | endif
endfunction

function! the_note#tag#choose_group(prompt, exclude, ...) abort
  " 試験: g:the_note_group_answer にグループの ID を並べておく（'' は Esc）
  if !empty(get(g:, 'the_note_group_answer', [])) | return remove(g:the_note_group_answer, 0) | endif
  return get(s:pick(a:prompt, a:exclude, 0, a:0 && a:1), 'id', '')
endfunction

function! the_note#tag#reference() abort
  let l:id = expand('%:t:r')
  if l:id ==# 'index' || !get(get(b:, 'the_note_go', {}), 'group', 0) | return | endif
  silent update
  let l:lines = the_note#call('read', l:id)
  let l:exclude = [l:id] + the_note#call('refparents', l:lines) + the_note#call('ups_in', l:lines)
  let l:parent = the_note#tag#choose_group('Ref parent: ', l:exclude)
  if l:parent ==# '' | return | endif
  let l:token = the_note#tag#undo_snapshot()
  try
    if the_note#call('add_refparent', l:id, l:parent) | call the_note#go#refresh() | endif
  finally
    call the_note#tag#undo_seal(l:token)
  endtry
endfunction
