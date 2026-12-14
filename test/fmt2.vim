" 新しい保存の形（2026-12-14）の試験: 印は <a id> と 🔖 表示名、関係はアイコン。
" 使い方: NOTES=仮のフォルダ vim -Nu NONE -i NONE -n -es -S test/fmt2.vim
set nocompatible hidden
let &rtp = fnamemodify(expand('<sfile>:p:h'), ':h') . ',' . &rtp
call mkdir($NOTES . '/.the-note', 'p')
call writefile(['2'], $NOTES . '/.the-note/format')
let g:the_note_dir = $NOTES
runtime plugin/the_note.vim
let g:fail = []
function! Ok(cond, msg) abort
  if !a:cond | call add(g:fail, a:msg) | endif
  if $GOLOG !=# '' | call writefile([(a:cond ? 'ok ' : 'NG ') . a:msg[:1500]], $GOLOG, 'a') | endif
endfunction
function! Raw(id) abort
  return readfile(g:the_note_dir . '/' . a:id . '.md')
endfunction

try
  " 日記と、普通の見出し
  let s:d = '20010110230000'
  call writefile(['---', 'diary: 2001-01-10', '---', '# 2001-01-10', '', '### 普通の見出し', '',
        \ '理解することと暗記することは違う。自分の言葉で説明できることが重要だと思う。', '', '---', '', '二つ目の話。'], g:the_note_dir . '/' . s:d . '.md')
  let s:g = the_note#create_group('学習方法', 'index')
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:d . '.md')
  call Ok(search('^###\%u200b 普通の見出し$', 'nw') > 0, '普通の見出しは印にしない（中では ###+U+200B）: ' . string(getline(1, '$')))

  " 分類すると ID の印が付き、名前は本文の先頭から
  let s:k = index(Raw(s:d), '理解することと暗記することは違う。自分の言葉で説明できることが重要だと思う。') + 1
  call the_note#items_into_group(s:g, [['block', s:d, s:k]], 0)
  let s:r = Raw(s:d)
  let s:a = match(s:r, '^<a id="m-[0-9a-z]\+"></a>$')
  call Ok(s:a > 0 && s:r[s:a + 1] ==# '' && s:r[s:a + 2] ==# '🔖 理解することと暗記することは違う。自分の言葉で説明できることが重要だと思う。  '
        \ && s:r[s:a + 3] ==# '🏷️ [学習方法](' . s:g . '.md)', '分類で印: アンカー・🔖 表示名・🏷️ 所属: ' . string(s:r))
  call Ok(index(s:r, '### 普通の見出し') > 0, 'ファイルの普通の見出しはそのまま')
  call Ok(index(s:r, '理解することと暗記することは違う。自分の言葉で説明できることが重要だと思う。') > s:a, '本文は印の下にそのまま')
  let s:mid = matchstr(s:r[s:a], 'm-[0-9a-z]\+')
  let s:gl = Raw(s:g)
  call Ok(index(s:gl, '[理解することと暗記することは違う。自分の言葉で説明できることが重要だと思う。](' . s:d . '.md#' . s:mid . ')') >= 0, 'グループには表示名で ID へのリンク: ' . string(s:gl))
  call Ok(s:gl[4] =~# '^⏫\|^🏷️' || index(s:gl, '🏷️ [index](index.md)') >= 0 || match(s:gl, '^⏫ \[index\]') >= 0, 'グループの親もアイコン: ' . string(s:gl))

  " 本文を直すと自動の名前も変わる（ID・リンク先は同じ）
  %bwipeout!
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:d . '.md')
  let s:b = search('^理解することと暗記', 'nw')
  call setline(s:b, '覚えることと分かることは別の話。続きの文章がここにあって、四十文字を超えるように長くしてある。')
  silent write
  call the_note#rebuild()
  let s:r = Raw(s:d)
  call Ok(index(s:r, '<a id="' . s:mid . '"></a>') >= 0 && index(s:r, '🔖 覚えることと分かることは別の話。  ') >= 0, '自動の名前は本文に合わせて変わる（ID は同じ）: ' . string(s:r))
  call Ok(index(Raw(s:g), '[覚えることと分かることは別の話。](' . s:d . '.md#' . s:mid . ')') >= 0, 'グループのリンクの表示名も変わる: ' . string(Raw(s:g)))

  " ga: 今の名前の入った欄から直す → 自分で付けた名前（本文を直しても変わらない）
  %bwipeout!
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:d . '.md')
  call cursor(search('^覚えること', 'nw'), 1)
  let g:the_note_ga_answer = '理解と暗記'
  call the_note#name_block()
  let s:r = Raw(s:d)
  call Ok(index(s:r, '<a id="' . s:mid . '" data-name="manual"></a>') >= 0 && index(s:r, '🔖 理解と暗記  ') >= 0, 'ga: 自分で付けた名前（data-name="manual"）: ' . string(s:r))
  call setline(search('^覚えること', 'nw'), '全く別の文章に変えた。')
  silent write
  call the_note#rebuild()
  call Ok(index(Raw(s:d), '🔖 理解と暗記  ') >= 0, 'ga の名前は本文を直しても変わらない')
  " Esc でやめると何も変えない
  %bwipeout!
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:d . '.md')
  call cursor(search('^全く別の', 'nw'), 1)
  let s:before = Raw(s:d)
  let g:the_note_ga_answer = "\x01"
  call the_note#name_block()
  call Ok(Raw(s:d) ==# s:before, 'ga: Esc では何も変えない')
  " 空で決めると自動の名前に戻る
  let g:the_note_ga_answer = ''
  call the_note#name_block()
  unlet g:the_note_ga_answer
  call the_note#rebuild()
  let s:r = Raw(s:d)
  call Ok(index(s:r, '<a id="' . s:mid . '"></a>') >= 0 && index(s:r, '🔖 全く別の文章に変えた。  ') >= 0, 'ga: 空で自動の名前に戻る: ' . string(s:r))
  " 印の無い所で ga は印を作らない
  %bwipeout!
  let s:p = '20010111000000'
  call writefile(['# 印なし', '', '本文だけ'], g:the_note_dir . '/' . s:p . '.md')
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:p . '.md')
  call cursor(3, 1)
  call the_note#name_block()
  call Ok(Raw(s:p) ==# ['# 印なし', '', '本文だけ'], 'ga: 印が無ければ作らない')

  " 画面: 中の形で開き、ID は隠して左端に印を表示する。ファイルの形は出さない
  %bwipeout!
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:d . '.md')
  call Ok(search('^### ' . s:mid, 'nw') > 0 && search('<a id=', 'nw') == 0 && !&modified, '開くと中の形（アンカーの行は出ない）: ' . string(getline(1, '$')))
  syntax on
  call the_note#syntax()
  let s:ml = search('^### ' . s:mid, 'nw')
  call Ok(&l:signcolumn ==# 'yes', '印の有無に関わらず左端の欄を確保')
  call Ok(synIDattr(synID(s:ml, 1, 0), 'name') ==# 'TheNoteBook' && synconcealed(s:ml, 1)[1] ==# '', '印の ID はアイコンを入れずに隠す')
  let s:signs = sign_getplaced(bufnr('%'), {'group': 'the_note_marks'})[0].signs
  call Ok(len(filter(copy(s:signs), 'v:val.lnum == s:ml && v:val.name ==# "TheNoteBookmark"')) == 1, '印の名前の行の左端に sign を置く')
  call Ok(!&modified, '表示のためにバッファを変更しない')
  " 保存しても形は同じ（何度でも）
  let s:r1 = Raw(s:d)
  silent write!
  call the_note#rebuild()
  call Ok(Raw(s:d) ==# s:r1, '保存と作り直しで形が変わらない')
catch
  call Ok(0, '例外: ' . v:exception . ' ' . v:throwpoint)
endtry

if empty(g:fail)
  call writefile(['ok'], $NOTES . '/../result')
else
  call writefile(g:fail, $NOTES . '/../result')
endif
qall!
