" 形式 3（区切りと tag・2026-12-14）の試験。
" 使い方: NOTES=仮のフォルダ vim -Nu NONE -i NONE -n -es -S test/blocks.vim
set nocompatible hidden
let &rtp = fnamemodify(expand('<sfile>:p:h'), ':h') . ',' . &rtp
call mkdir($NOTES . '/.the-note', 'p')
call writefile(['3'], $NOTES . '/.the-note/format')
let g:the_note_dir = $NOTES
runtime plugin/the_note.vim
let g:fail = []
function! Ok(cond, msg) abort
  if !a:cond | call add(g:fail, a:msg) | endif
endfunction
function! Raw(id) abort
  return readfile(g:the_note_dir . '/' . a:id . '.md')
endfunction
function! Row(text) abort
  return index(the_note#lines(), a:text) + 1
endfunction

try
  let s:pkm = the_note#create_group('PKM', 'index')
  let s:paper = the_note#create_group('紙のPKM', s:pkm)
  let s:study = the_note#create_group('勉強法', 'index')
  let s:n = '20010110230000'
  call writefile(['---', 'created: "2001-01-10T23:00:00+09:00"', '---', '# 書いたこと', '',
        \ '---', '', '文章A。紙のノートでは分類を考えずに書ける。', '',
        \ '-', '', '文章B', '',
        \ '-', '', '文章C', '', '---', '', '今日は散歩に行った。', '- 箇条書きは区切りではない'], g:the_note_dir . '/' . s:n . '.md')
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:n . '.md')

  " 1. tag の無い大・小ブロックを書ける（何も足さない）
  call Ok(Raw(s:n)[5] ==# '---' && index(Raw(s:n), '-') > 0, 'tag の無いブロックはそのまま')
  call Ok(maparg('gt', 'n') =~# 'blocks#tag' && maparg('ga', 'n') =~# 'blocks#rename', '形式 3 の gt / ga')

  " 2. 大ブロックに gt（自動のタイトル）・3. 同じグループに別のタイトルでもう1件
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_group_answer = [s:paper]
  let g:the_note_ask = ['']
  call the_note#blocks#tag()
  let s:r = Raw(s:n)
  let s:div = index(s:r, '---', 4)
  call Ok(s:r[s:div + 1] =~# '^<a id="b-[0-9a-z]\+"></a>$' && s:r[s:div + 2] ==# 'tag: PKM/紙のPKM(文章A。紙のノートでは分類を考えずに書ける。)', 'gt: 区切りの直下に ID と tag（自動のタイトル）: ' . string(s:r[s:div : s:div + 4]))
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_group_answer = [s:paper]
  let g:the_note_pick = [1]
  let g:the_note_ask = ['分類と執筆の分離']
  call the_note#blocks#tag()
  let s:r = Raw(s:n)
  call Ok(s:r[s:div + 3] ==# 'tag: PKM/紙のPKM(分類と執筆の分離)', '同じグループに別のタイトルで2件目: ' . string(s:r[s:div : s:div + 4]))

  " 5. gt で既存のタイトルを再利用（別のグループ）
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_group_answer = [s:study]
  let g:the_note_pick = [1]
  call the_note#blocks#tag()
  call Ok(index(Raw(s:n), 'tag: 勉強法(分類と執筆の分離)') > 0, 'gt: 既存のタイトルを選んで使える')

  " 4. グループにそれぞれのタイトルが出る（グループの一覧は tag から作る）
  let s:g = Raw(s:paper)
  let s:bid = matchstr(Raw(s:n)[s:div + 1], 'b-[0-9a-z]\+')
  call Ok(index(s:g, '[文章A。紙のノートでは分類を考えずに書ける。](' . s:n . '.md#' . s:bid . ')') >= 0
        \ && index(s:g, '[分類と執筆の分離](' . s:n . '.md#' . s:bid . ')') >= 0, 'グループに2つのタイトル: ' . string(s:g))

  " 2. 小ブロックは独立して分類（大ブロックの tag は小ブロックに付かない）
  call cursor(Row('文章C'), 1)
  let g:the_note_group_answer = [s:study]
  let g:the_note_ask = ['集中について']
  call the_note#blocks#tag()
  let s:r = Raw(s:n)
  let s:c = index(s:r, '文章C')
  call Ok(s:r[s:c - 2] ==# 'tag: 勉強法(集中について)' && s:r[s:c - 3] =~# '^<a id="b-' && s:r[s:c - 4] ==# '-', '小ブロックに tag: ' . string(s:r[s:c - 5 : s:c]))
  call Ok(the_note#py('_tn.block_info(_A(1), _A(2))["tags"]', Raw(s:n), index(Raw(s:n), '文章B')) == [], '文章B（小）は未分類のまま')

  " 6・7. ga で一つ・Space で複数を一括で改名。重なるものは知らせて変えない
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_tag_keys = ["\<CR>"]
  let g:the_note_ask = ['紙の自由度']
  call the_note#blocks#rename()
  call Ok(index(Raw(s:n), 'tag: PKM/紙のPKM(紙の自由度)') > 0 && index(Raw(s:n), 'tag: PKM/紙のPKM(分類と執筆の分離)') > 0, 'ga: カーソルの所（最初）の tag だけ改名: ' . string(Raw(s:n)[s:div : s:div + 5]))
  call Ok(index(Raw(s:paper), '[紙の自由度](' . s:n . '.md#' . s:bid . ')') >= 0, 'ga: グループの表示名も変わる')
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_tag_keys = ['j', ' ', 'j', ' ', "\<CR>"]
  let g:the_note_ask = ['書くことに集中']
  call the_note#blocks#rename()
  call Ok(index(Raw(s:n), 'tag: PKM/紙のPKM(書くことに集中)') > 0 && index(Raw(s:n), 'tag: 勉強法(書くことに集中)') > 0 && index(Raw(s:n), 'tag: PKM/紙のPKM(紙の自由度)') > 0, 'ga: Space で2つ選んで一括で改名: ' . string(Raw(s:n)[s:div : s:div + 5]))
  call cursor(Row('文章A。紙のノートでは分類を考えずに書ける。'), 1)
  let g:the_note_tag_keys = ["\<CR>"]
  let g:the_note_ask = ['書くことに集中']
  let s:before = Raw(s:n)
  call the_note#blocks#rename()
  call Ok(Raw(s:n) ==# s:before, 'ga: 同じ tag ができるなら変えない（黙って消さない）')
  call cursor(Row('文章B'), 1)
  let s:before = Raw(s:n)
  call the_note#blocks#rename()
  call Ok(Raw(s:n) ==# s:before, 'ga: tag が無ければ何もしない（作らない）')

  " 15. タイトルを変えてもリンクは切れない（リンクは ID を指す）
  call Ok(the_note#py('_tn.find_anchor(_A(1), _A(2))', Raw(s:n), s:bid) == s:div, 'ID でブロックが見つかる')

  " 範囲選択の gt は、その範囲を - で区切る
  call cursor(Row('今日は散歩に行った。'), 1)
  let g:the_note_group_answer = [s:study]
  let g:the_note_ask = ['散歩']
  let s:k = Row('今日は散歩に行った。') - 1 + the_note#call('yoff')
  call the_note#blocks#tag(s:k, s:k)
  let s:r = Raw(s:n)
  let s:w = index(s:r, '今日は散歩に行った。')
  call Ok(s:r[s:w - 2] ==# 'tag: 勉強法(散歩)' && s:r[s:w - 4] ==# '---' && s:r[s:w + 2] ==# '-' && s:r[s:w + 4] ==# '- 箇条書きは区切りではない', '範囲の gt: 選んだ所だけを分類し、続きの文は - で分ける: ' . string(s:r[s:w - 5 :]))
  " 文の途中からの範囲は、上にも - を入れる
  call cursor(Row('文章B'), 1)
  call append(Row('文章B'), ['文章Bの続き'])
  let g:the_note_group_answer = [s:study]
  let g:the_note_ask = ['続き']
  let s:k = Row('文章Bの続き') - 1 + the_note#call('yoff')
  call the_note#blocks#tag(s:k, s:k)
  let s:r = Raw(s:n)
  let s:w = index(s:r, '文章Bの続き')
  call Ok(s:r[s:w - 2] ==# 'tag: 勉強法(続き)' && s:r[s:w - 1] ==# '' && s:r[s:w - 4] ==# '-' && s:r[s:w - 5] ==# '' && s:r[s:w - 6] ==# '文章B', '途中からの範囲は上下を - で区切る: ' . string(s:r[s:w - 7 : s:w + 2]))

  " 17. 空のアンカーをバックリンクに出さない・18. 左の欄が無い・19. アイコン
  call Ok(empty(filter(Raw(s:paper) + Raw(s:study), 'v:val =~# "\\[<a id"')), '空のアンカーのリンクが無い')
  call Ok(&l:signcolumn !=# 'yes' && empty(sign_getplaced(bufnr('%'))[0].signs), '左の欄を出さない')
  syntax on
  call the_note#syntax()
  let s:t = Row('tag: 勉強法(散歩)')
  call Ok(synIDattr(synID(s:t, 1, 0), 'name') ==# 'TheNoteTagKey' && synconcealed(s:t, 1)[1] ==# "", 'tag: は Nerd Font のタグの形: ' . string(synconcealed(s:t, 1)))
  call Ok(synconcealed(s:t - 1, 1)[0] && synconcealed(s:t - 1, 1)[1] ==# '', 'ID の行は見せない')

  " 9・10. gs の l / r: タイトルが1つなら選ぶ画面を出さない・2つ以上なら出す・0 なら自動
  let s:o = '20010111230000'
  call writefile(['---', 'created: "2001-01-11T23:00:00+09:00"', '---', '# 返信を書く', '', '---', '', 'ここに書く。', '', '-', '', '小さい所'], g:the_note_dir . '/' . s:o . '.md')
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:o . '.md')
  let s:ctx = {'lnum': Row('ここに書く。'), 'visual': 0}
  let g:the_note_pick = [99]
  call the_note#call('link_block3', s:ctx, s:n, index(Raw(s:n), '文章C') + 1, 'link', {}, {})
  call Ok(g:the_note_pick == [99] && index(the_note#lines(), '[集中について](' . s:n . '.md#' . matchstr(join(Raw(s:n), "\n"), 'b-[0-9a-z]\+\ze"></a>\ntag: 勉強法(集中について)') . ')') >= 0, 'l: タイトルが1つなら選ばずにそのタイトル: ' . string(the_note#lines()))
  let g:the_note_pick = [1]
  call the_note#call('link_block3', s:ctx, s:n, index(Raw(s:n), '文章A。紙のノートでは分類を考えずに書ける。') + 1, 'link', {}, {})
  call Ok(g:the_note_pick == [] && index(the_note#lines(), '[書くことに集中](' . s:n . '.md#' . s:bid . ')') >= 0, 'l: タイトルが2つ以上なら選ぶ（同じ名前は1つに）')
  let g:the_note_pick = [99]
  call the_note#call('link_block3', s:ctx, s:n, index(Raw(s:n), '文章B') + 1, 'link', {}, {})
  call Ok(g:the_note_pick == [99] && !empty(filter(the_note#lines(), 'v:val =~# "^\\[文章B\\](' . s:n . '.md#b-"')), 'l: タイトルが無ければ自動（選ぶ画面なし）')
  call Ok(the_note#py('_tn.block_info(_A(1), _A(2))["tags"]', Raw(s:n), index(Raw(s:n), '文章B')) == [], 'リンクを作っても tag は作らない')
  let s:ctx = {'lnum': Row('小さい所'), 'visual': 0}
  let g:the_note_pick = [99]
  call the_note#call('link_block3', s:ctx, s:n, index(Raw(s:n), '文章C') + 1, 'link', {'reply': 1}, {})
  let s:r = Raw(s:o)
  call Ok(s:r[index(s:r, '小さい所') - 2] =~# '^from: \[集中について\](' . s:n . '.md#b-', 'r: gs を押したブロックの区切りの直下に from:: ' . string(s:r))

  " 16. リンクを開くと、相手のページの自分への対応リンク（無ければ指す区切り）へ
  let g:the_note_pick = []
  call cursor(Row('小さい所') - 2, 1)
  let s:fl = Row('小さい所') - 2
  call the_note#follow()
  call Ok(expand('%:t:r') ==# s:n && the_note#gl('.') ==# '-' && the_note#gl(line('.') + 2) ==# 'tag: 勉強法(集中について)', 'from のリンクから相手の区切りへ: ' . the_note#gl('.') . ' @' . line('.'))

  " 11〜14. go: 未分類（大の tag で小を隠さない）・x で分類不要・X で一覧・x で戻す・u
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:n . '.md')
  call the_note#go#open()
  let s:shown = getline(1, '$')
  call Ok(index(s:shown, '文章B') >= 0 && index(s:shown, '文章A。紙のノートでは分類を考えずに書ける。') < 0 && index(s:shown, '文章C') < 0, 'm: 未分類だけ（大の tag があっても小の 文章B は出る）: ' . string(s:shown))
  call Ok(b:the_note_go.bar ==# 'GO | 未分類', '下は状態だけ: ' . b:the_note_go.bar)
  call cursor(index(s:shown, '文章B') + 1, 1)
  call the_note#go#t('exclude')
  call Ok(index(getline(1, '$'), '文章B') < 0, 'x: 分類不要にすると未分類から消える')
  call Ok(!empty(filter(copy(readfile(g:the_note_dir . '/.the-note/excluded.json')), 'v:val =~# "' . s:n . '#b-"')), 'x: ID を付けて記録')
  call the_note#go#t('skip_view')
  call Ok(b:the_note_go.bar ==# 'GO | 分類不要' && index(getline(1, '$'), '文章B') >= 0 && index(getline(1, '$'), '文章C') < 0, 'X: 分類不要の一覧: ' . string(getline(1, '$')))
  call cursor(index(getline(1, '$'), '文章B') + 1, 1)
  call the_note#go#t('exclude')
  call Ok(index(getline(1, '$'), '文章B') < 0, '一覧で x を押すと分類不要を外す')
  call the_note#go#t('skip_view')
  call Ok(index(getline(1, '$'), '文章B') >= 0, 'X をもう一度で未分類に戻り、文章B がまた出る')
  call the_note#go#t('undo')
  call Ok(index(getline(1, '$'), '文章B') < 0, 'u: 分類不要の解除を取り消す')
  " 21. 絞り込みのまま保存しても、隠した本文は消えない
  silent write
  call Ok(index(Raw(s:n), '文章C') >= 0 && index(Raw(s:n), '文章A。紙のノートでは分類を考えずに書ける。') >= 0, '絞り込み中の保存で隠した本文を失わない')
  call the_note#go#open()
  " 20. 通常の画面の下は空
  call Ok(the_note#keys#text() ==# '', '通常の画面の下には何も出さない: ' . the_note#keys#text())
catch
  call add(g:fail, v:exception . ' @ ' . v:throwpoint)
endtry
call writefile(empty(g:fail) ? ['ok'] : g:fail, $NOTES . '/../result')
qa!
