" 使い方: NOTES=仮のフォルダ vim -Nu NONE -i NONE -es -S test/run.vim
set nocompatible hidden
let &rtp = fnamemodify(expand('<sfile>:p:h'), ':h') . ',' . &rtp
let g:the_note_dir = $NOTES
runtime plugin/the_note.vim
let g:fail = []
function! Ok(cond, msg) abort
  if !a:cond | call add(g:fail, a:msg) | endif
  if $GOLOG !=# "" | call writefile([(a:cond ? "ok " : "NG ") . a:msg[:1500]], $GOLOG, "a") | endif
endfunction
function! s:ups_in_test(lines) abort
  return filter(copy(a:lines), 'v:val =~# "^\\(up\\|context\\|from\\|group\\):$"')
endfunction
" 下の行のキーの説明（いつも出ている）を除いたポップアップ
function! Pops() abort
  return filter(popup_list(), 'v:val != get(g:, "the_note_go_pop", 0)')
endfunction
function! Body(id) abort
  return readfile(g:the_note_dir . '/' . a:id . '.md')
endfunction
function! BodyN(id) abort
  return NoCreated(Body(a:id))
endfunction
" 作成日時（YAML の created:）は試験の比べる対象から外す（別の試験で確かめる）
function! NoCreated(lines) abort
  let l:l = copy(a:lines)
  if get(l:l, 0, '') ==# '---'
    let l:e = index(l:l, '---', 1)
    if l:e > 0
      call filter(l:l, 'v:key > l:e || v:val !~# "^created:"')
      if get(l:l, 1, '') ==# '---' | call remove(l:l, 0, 1) | endif
    endif
  endif
  return l:l
endfunction

" 1. 日記
TheNoteDiary
let s:day = expand('%:t:r')
call Ok(the_note#gl(1) ==# '# ' . strftime('%Y-%m-%d'), '日記の題')
call Ok(the_note#gl(2) ==# 'up:', '日記の親は up:')
let s:group = matchstr(the_note#gl(3), '\d\{14}')
call Ok(index(Body(s:group), '[' . strftime('%Y-%m-%d') . '](' . s:day . '.md)') >= 0, '日記の down')
TheNoteDiary
call Ok(expand('%:t:r') ==# s:day, '同じ日の日記を開く')
call Ok(BodyN(s:day)[0:2] ==# ['---', 'diary: ' . strftime('%Y-%m-%d'), '---'] && readfile(g:the_note_dir . '/' . s:day . '.md')[1] ==# 'created: "' . strftime('%Y-%m-%dT') . s:day[8:9] . ':' . s:day[10:11] . ':' . s:day[12:13] . strftime('%z')[0:2] . ':' . strftime('%z')[3:4] . '"', '日記の YAML に diary: 日付と作成日時 created:')
" 題を変えても、同じ日の日記を開く
call writefile(map(readfile(g:the_note_dir . '/' . s:day . '.md'), {_, l -> l ==# '# ' . strftime('%Y-%m-%d') ? '# 題を変えた日記' : l}), g:the_note_dir . '/' . s:day . '.md')
silent edit!
TheNoteIndex
TheNoteDiary
call Ok(expand('%:t:r') ==# s:day && the_note#gl(1) ==# '# 題を変えた日記', '題を変えても同じ日の日記: ' . expand('%:t:r') . ' ' . the_note#gl(1))
call writefile(map(readfile(g:the_note_dir . '/' . s:day . '.md'), {_, l -> l ==# '# 題を変えた日記' ? '# ' . strftime('%Y-%m-%d') : l}), g:the_note_dir . '/' . s:day . '.md')
silent edit!
call Ok(BodyN(s:group)[0:5] ==# ['---', 'type: group', '---', '# 日記', 'up:', '[index](index.md)'], '日記はグループで index の下: ' . string(BodyN(s:group)))
call Ok(Body('index')[-2:] ==# ['group:', '[日記](' . s:group . '.md)'], 'index の group: ' . string(Body('index')))
TheNoteIndex
call Ok(expand('%:t') ==# 'index.md', 'index を開く')
TheNoteDiary

" 2. \h: 子を作り、直下にリンク
call setline(5, '本文の行')
call cursor(5, 1)
call the_note#new_child(1, '子A')
stopinsert
let s:a = expand('%:t:r')
call Ok(s:a !=# s:day, '\h で子へ移る')
call Ok(the_note#gl(1) ==# '# 子A', '子の題')
let s:dl = Body(s:day)
call Ok(s:dl[index(s:dl, '本文の行') + 1] ==# '[子A](' . s:a . '.md)', '直下にリンク: ' . string(s:dl))
call Ok(index(s:dl, 'backlinks:') < 0, 'from: の子は親のバックリンクに出さない: ' . string(s:dl))

" 3. 題を変えて保存 → 親の down の名前が追従
call setline(1, '# 子A改')
write
call Ok(Body(s:day)[-1] ==# '[子A改](' . s:a . '.md)', '題の追従: ' . string(Body(s:day)))
call Ok(Body(s:day)[index(Body(s:day), '本文の行') + 1] ==# '[子A改](' . s:a . '.md)', '本文のリンクも追従: ' . string(Body(s:day)))

" 4. up を外す → 親の down から消える
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call the_note#new_child(0, '子B')
stopinsert
let s:b = expand('%:t:r')
call Ok(index(Body(s:day), '[子B](' . s:b . '.md)') < 0 && index(Body(s:day), 'backlinks:') < 0, '\n の子も親のバックリンクには出さない: ' . string(Body(s:day)))
call deletebufline('%', 2, 3)
write
call Ok(Body(s:day)[-1] ==# '[子A改](' . s:a . '.md)', 'up を外す: ' . string(Body(s:day)))

" 5. up を B に付け替え → B に down ができる
execute 'edit' fnameescape(g:the_note_dir . '/' . s:a . '.md')
call setline(3, '[x](' . s:b . '.md)')
write
call Ok(the_note#gl(3) ==# '[子B](' . s:b . '.md)', 'up の名前の追従: ' . the_note#gl(3))
call Ok(index(Body(s:b), 'backlinks:') < 0, 'B のバックリンクにも from: の子は出さない: ' . string(Body(s:b)))
call Ok(index(Body(s:day), 'down:') < 0, '子がいなくなれば down: も消える: ' . string(Body(s:day)))

" 6. バックリンク: 日記の本文に A へのリンクがある（up/down ではない）
call the_note#backlinks()
let s:ll = getloclist(0)
call Ok(len(s:ll) == 1 && bufname(s:ll[0].bufnr) =~# s:day, 'バックリンク: ' . string(s:ll))
lclose

" 7. 窓
call the_note#panel_toggle()
let s:pt = getbufline(bufnr('the-note-panel'), 1, '$')
call Ok(s:pt ==# ['↑ 子B', '◎ 子A改'], '窓: ' . string(s:pt))

" 8. Enter でリンク先へ
call cursor(3, 2)
call the_note#follow()
call Ok(expand('%:t:r') ==# s:b, 'Enter で開く')

" 8b. ⌫ 戻る・\. 戻るを戻す・_ 往復・Tab で次のリンク
call the_note#go_back()
call Ok(expand('%:t:r') ==# s:a, '⌫ で戻る: ' . expand('%:t:r'))
call the_note#go_forward()
call Ok(expand('%:t:r') ==# s:b, '\. で進む: ' . expand('%:t:r'))
call the_note#go_previous()
call Ok(expand('%:t:r') ==# s:a, '_ で往復 1')
call the_note#go_previous()
call Ok(expand('%:t:r') ==# s:b, '_ で往復 2')
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call cursor(1, 1)
call the_note#jump_link(1)
call Ok(line('.') == 3 && col('.') == 1, 'Tab 1: ' . line('.'))
call the_note#jump_link(1)
call Ok(the_note#gl('.') =~# s:a, 'Tab 2: ' . the_note#gl('.'))
call the_note#jump_link(0)
call Ok(line('.') == 3, 'Shift+Tab: ' . line('.'))
normal! G
let s:lastpos = line('.')
call the_note#jump_link(1)
let s:p1 = line('.')
call the_note#jump_link(1)
call Ok(line('.') == s:p1 && s:p1 >= 3, 'Tab は最後で止まる ' . s:p1 . ' ' . line('.') . ' ' . the_note#gl('.'))

" 8c. 題なしで作り、あとで付ける
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call cursor(5, 1)
call the_note#new_child(1, '', 'd')
stopinsert
let s:c = expand('%:t:r')
call Ok(the_note#gl(1) ==# '# ', '題なしで作る: ' . the_note#gl(1))
call Ok(Body(s:day)[index(Body(s:day), '本文の行') + 1] ==# '[' . s:c . '](' . s:c . '.md)', '題なしのリンクは id: ' . string(Body(s:day)))
call the_note#set_title('あとで付けた題')
call Ok(the_note#gl(1) ==# '# あとで付けた題', 'set_title')
let s:dl = Body(s:day)
call Ok(s:dl[index(s:dl, '本文の行') + 1] ==# '[あとで付けた題](' . s:c . '.md)', '本文のリンクの名前: ' . string(s:dl))
call Ok(index(s:dl, 'backlinks:') < 0, 'バックリンクに子は出ない: ' . string(s:dl))

" 8e. index より前に作った「日記」は \d で index の下に入る
call writefile(['---', 'type: group', '---', '# 日記', '', 'note:', '[' . strftime('%Y-%m-%d') . '](' . s:day . '.md)'], g:the_note_dir . '/' . s:group . '.md')
call writefile(['# index', ''], g:the_note_dir . '/index.md')
%bwipeout!
TheNoteDiary
call Ok(Body(s:group)[4:5] ==# ['up:', '[index](index.md)'], '古い日記を index の下に: ' . string(Body(s:group)))
call Ok(index(Body('index'), '[日記](' . s:group . '.md)') > 0, 'index の down に日記: ' . string(Body('index')))

" 8f. 番号・未所属・全文検索・gw・mx・Enter・zl・スワップなし
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call Ok(!&swapfile, 'スワップを作らない')
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call setline(search('^本文の行$', 'nw'), '本文の行 りんご')
write
" 全文検索は input を使うので -es では読めない。中の rg だけ確かめる
let s:rg = systemlist('rg -l -F りんご ' . shellescape(g:the_note_dir))
call Ok(len(s:rg) == 1, '全文検索の rg: ' . string(s:rg))
call the_note#write_at_end()
stopinsert
let s:dl = the_note#lines()
call Ok(line('.') == len(s:dl) && s:dl[-2] ==# '' && s:dl[-3] !=# '', '本文の一番下から書く: ' . line('.') . ' ' . string(s:dl))
call setline('.', '')
write

" 8g. 見た目: リンクは隠す
execute 'edit' fnameescape(g:the_note_dir . '/' . s:day . '.md')
call Ok(&l:conceallevel == 2 && &l:concealcursor ==# 'nvc', 'conceal: ' . &l:conceallevel . &l:concealcursor)
call Ok(getline(3) !~# '](' && the_note#gl(3) =~# '^\[.*\](\d\{14}\.md)$', 'リンク先は行に無い（折り返しの幅を取らない）: ' . getline(3))
call Ok(get(get(prop_list(3), 0, {}), 'type', '') ==# 'the_note_link' && prop_list(3)[0].col == 1 && prop_list(3)[0].length == len(getline(3)), 'リンクの題に印: ' . string(prop_list(3)))

" 8h. \h で関係 u（作ったノートが親）
execute 'edit' fnameescape(g:the_note_dir . '/' . s:a . '.md')
call the_note#new_child(1, '親になる', 'u')
stopinsert
let s:p = expand('%:t:r')
call Ok(BodyN(s:p)[0:1] ==# ['# 親になる', 'backlinks:'], '\h u の新しいノートに up は無い: ' . string(BodyN(s:p)))
call Ok(index(Body(s:a), '[親になる](' . s:p . '.md)') >= 0 && index(Body(s:a), '[親になる](' . s:p . '.md)') < index(Body(s:a), ''), '\h u で自分の up に: ' . string(Body(s:a)))
call Ok(Body(s:p)[-2:] ==# ['backlinks:', '[子A改](' . s:a . '.md)'], '\h u で新しいノートのバックリンクに自分: ' . string(Body(s:p)))

" 8i. down は手の並びのまま・新しい子は一番下のかたまりの先頭
TheNoteIndex
let s:g = the_note#create_group('G', 'index')
execute 'edit' fnameescape(g:the_note_dir . '/' . s:g . '.md')
let s:idsn = []
for s:t in ['まとめ一覧', '小グループ', 'ノート1', 'ノート2']
  silent update
  execute 'edit' fnameescape(g:the_note_dir . '/' . s:g . '.md')
  call the_note#new_child(0, s:t)
  stopinsert
  call add(s:idsn, expand('%:t:r'))
endfor
silent update
" 手で並べる: まとめ一覧 / 空行 / 小グループ / 空行 / ノート2 ノート1
execute 'edit' fnameescape(g:the_note_dir . '/' . s:g . '.md')
function! L(i) abort
  return '[' . ['まとめ一覧', '小グループ', 'ノート1', 'ノート2'][a:i] . '](' . s:idsn[a:i] . '.md)'
endfunction
let s:d0 = index(the_note#lines(), 'note:')
call deletebufline('%', s:d0 + 2, '$')
call append(s:d0 + 1, [L(0), '', L(1), '', L(3), L(2)])
write
call Ok(the_note#lines()[s:d0 :] ==# ['note:', L(0), '', L(1), '', L(2), L(3)], 'かたまりは保ち、中は古い順（2026-12-13）: ' . string(the_note#lines()))
call the_note#new_child(0, 'ノート3')
stopinsert
silent update
let s:n3 = '[ノート3](' . expand('%:t:r') . '.md)'
let s:gl = BodyN(s:g)
call Ok(s:gl[index(s:gl, 'note:') + 1 :] ==# [L(0), '', L(1), '', L(2), L(3), s:n3], '\n の新しい子も古い順（下に）: ' . string(s:gl))
" 子でなくなったら、その行だけ消える
execute 'edit' fnameescape(g:the_note_dir . '/' . s:idsn[1] . '.md')
call deletebufline('%', 2, 3)
write
let s:gl = BodyN(s:g)
call Ok(s:gl[index(s:gl, 'note:') + 1 :] ==# [L(0), '', L(2), L(3), s:n3], '外した子の行だけ消える: ' . string(s:gl))
" 手で down に書き足す → 相手の up に入る
execute 'edit' fnameescape(g:the_note_dir . '/' . s:g . '.md')
call append(s:d0 + 1, '[x](' . s:idsn[1] . '.md)')
write
call Ok(index(Body(s:idsn[1]), '[G](' . s:g . '.md)') >= 0, '手で足した down → 相手の up: ' . string(Body(s:idsn[1])))
call Ok(the_note#gl(s:d0 + 2) ==# L(0) && the_note#gl(s:d0 + 3) ==# L(1), '手で足した行も、そのかたまりの中で古い順: ' . string(the_note#lines()))

" 8k. 日記は特別扱い: 新しい子は日記より下に入る
call writefile(['# index', '', 'group:', '[日記](' . s:group . '.md)', '', '[G](' . s:g . '.md)'], g:the_note_dir . '/index.md')
%bwipeout!
TheNoteIndex
let s:ng = the_note#create_group('新しいグループ', 'index')
let s:il = Body('index')
call Ok(s:il[3:6] ==# ['[日記](' . s:group . '.md)', '', '[G](' . s:g . '.md)', '[新しいグループ](' . s:ng . '.md)'], '日記の下に入る（作られた順。新しいものが下）: ' . string(s:il))

" 8l. グループ: YAML・置き場所・context/group
function! s:mkgroup(title, ...) abort
  let l:id = the_note#create_group(a:title, a:0 ? a:1 : 'index')
  execute 'edit ' . fnameescape(g:the_note_dir . '/' . l:id . '.md')
  return l:id
endfunction
silent! update
%bwipeout!
call writefile(['# index', '', 'group:', '[日記](' . s:group . '.md)'], g:the_note_dir . '/index.md')
TheNoteIndex
let s:g1 = s:mkgroup('G1')

call Ok(index(Body('index'), '[G1](' . s:g1 . '.md)') >= 0, '分類グループは index の直下')
call Ok(BodyN(s:g1)[0:4] ==# ['---', 'type: group', '---', '# G1', 'up:'], '\g はグループ: ' . string(BodyN(s:g1)))
call Ok(the_note#gl(1) ==# '# G1' && !&modified, 'YAML は画面に出ない: ' . the_note#gl(1))
call setline(line('$') + 1, 'メモ')
silent update
call Ok(BodyN(s:g1)[0:3] ==# ['---', 'type: group', '---', '# G1'] && the_note#gl(1) ==# '# G1', '保存しても YAML は残り、画面には出ない: ' . string(BodyN(s:g1)))
call the_note#toggle_yaml()
call Ok(NoCreated(the_note#lines())[0:2] ==# ['---', 'type: group', '---'], '\y で YAML を出す')
silent update
call Ok(BodyN(s:g1)[0:3] ==# ['---', 'type: group', '---', '# G1'], '出したまま保存')
call the_note#toggle_yaml()
call Ok(the_note#gl(1) ==# '# G1', '\y で隠す')
$delete _
silent update
call append(line('$'), '')
call cursor(line('$'), 1)
call feedkeys("i\<C-d>\<Esc>", 'tx')
call Ok(the_note#gl('.') =~# strftime('%Y-%m-%d'), 'Ctrl+D で日付: ' . the_note#gl('.'))
undo
TheNoteIndex
let s:g2 = s:mkgroup('G2')
TheNoteIndex
call the_note#new_child(0, 'N1')
stopinsert
let s:n1 = expand('%:t:r')
call Ok(index(Body('index'), '[日記](' . s:group . '.md)') >= 0 && index(Body('index'), '[G2](' . s:g2 . '.md)') >= 0, 'index は日記と分類グループ')
call Ok(index(Body('index'), '[G2](' . s:g2 . '.md)') > index(Body('index'), '[G1](' . s:g1 . '.md)'), '分類グループは index の下で古い順（新しいものが下）: ' . string(Body('index')))
call Ok(BodyN(s:n1)[1:2] ==# ['up:', '[index](index.md)'], 'グループの親は up:')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
let s:s1 = s:mkgroup('S1', s:g1)
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
call the_note#new_child(0, 'N2')
stopinsert
let s:n2 = expand('%:t:r')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
let s:s2 = s:mkgroup('S2', s:g1)
let s:gl = BodyN(s:g1)
call Ok(s:gl[index(s:gl, 'group:') :] ==# ['group:', '[S1](' . s:s1 . '.md)', '[S2](' . s:s2 . '.md)', '', 'note:', '[N2](' . s:n2 . '.md)'], '小グループはノートの上（作られた順）: ' . string(s:gl))
" ふつうのノートの親は context:、グループの親は group:
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:n2 . '.md')
call append(3, '[N1](' . s:n1 . '.md)')
silent update
call Ok(BodyN(s:n2)[1:4] ==# ['from:', '[N1](' . s:n1 . '.md)', 'up:', '[G1](' . s:g1 . '.md)'], 'from の下に up: ' . string(BodyN(s:n2)))
" 古い up: は保存で書き換わる
call writefile(['# 古い', 'group:', '[G1](' . s:g1 . '.md)', '', '本文'], g:the_note_dir . '/20000101000000.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000000.md')
silent write
call Ok(Body('20000101000000')[0:4] ==# ['# 古い', 'up:', '[G1](' . s:g1 . '.md)', '', '本文'], '古い group: → up: ' . string(Body('20000101000000')))
%bwipeout!

" 8m. 無いノートへのリンクは消える・一覧
call writefile(['# 死', '', '[消えた](19990101000000.md)', '- [消えた](19990101000001.md)', 'ここに [消えた](19990101000002.md) がある', '[index](index.md)'], g:the_note_dir . '/20000101000009.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000009.md')
silent update
call Ok(Body('20000101000009') ==# ['# 死', '', 'ここに 消えた がある', '[index](index.md)'], '無いリンクを消す: ' . string(Body('20000101000009')))
call the_note#help()
call Ok(len(Pops()) == 1 && len(getbufline(winbufnr(Pops()[0]), 1, '$')) > 20, 'ショートカットの一覧')
call popup_clear()
%bwipeout!

" 8n. \j・印・印へのリンク・gs の中身（小グループを含む/含まない）
call the_note#journal()
stopinsert
let s:jid = expand('%:t:r')
call Ok(the_note#gl(1) ==# '# ' . strftime('%Y-%m-%d') && s:jid ==# s:day, '\j は日付ノートそのものを開く')
call append(match(the_note#lines(), '^$') + 1, ['### りんごの理由', 'あかいから', '', '### みかん(の)話', 'すっぱい', ''])
silent update
call Ok(index(the_note#lines(), '### りんごの理由') > 0 && index(the_note#lines(), '### みかん(の)話') > 0, '名前は ### のまま: ' . string(the_note#lines()))
call Ok(the_note#lines()[index(the_note#lines(), '### みかん(の)話') - 2 : index(the_note#lines(), '### みかん(の)話') - 1] ==# ['あかいから', ''], '途中の名前はブロックの中の印（--- を入れない）: ' . string(the_note#lines()))
let s:journal_count = len(glob(g:the_note_dir . '/*.md', 0, 1))
TheNoteIndex
call the_note#journal()
call Ok(expand('%:t:r') ==# s:jid && len(glob(g:the_note_dir . '/*.md', 0, 1)) == s:journal_count, '\j は既存ノートを開き直す')
call Ok(index(the_note#lines(), '### りんごの理由') >= 0, '\j は既存の本文を保つ')
call the_note#journal()
call Ok(expand('%:t:r') ==# s:jid && len(glob(g:the_note_dir . '/*.md', 0, 1)) == s:journal_count, '\j を繰り返しても増えない')
let s:ml = index(the_note#lines(), '### りんごの理由') + 1
let s:ml2 = index(the_note#lines(), '### みかん(の)話') + 1
function! ML(t) abort
  return index(Body(s:jid), '### ' . a:t) + 1
endfunction
TheNoteIndex
call the_note#browse_done({'purpose': 'link', 'buf': bufnr('%'), 'lnum': 1}, '', [['mark', s:jid, ML('りんごの理由')]])
let s:ln = search('#りんごの理由)', 'n')
call Ok(s:ln > 0 && the_note#gl(s:ln) ==# '[りんごの理由](' . s:jid . '.md#りんごの理由)', '印へのリンク: ' . string(the_note#lines()))
call cursor(s:ln, 2)
call the_note#follow()
call Ok(expand('%:t:r') ==# s:jid && the_note#gl('.') ==# '### りんごの理由', '印へのリンクを開くとその行: ' . the_note#gl('.'))
call Ok(synIDattr(synID(line('.'), 1, 1), 'name') ==# 'TheNoteMark', '印の色')
TheNoteIndex
call the_note#browse_done({'purpose': 'open'}, '', [['mark', s:jid, ML('みかん(の)話')]])
call Ok(the_note#gl('.') ==# '### みかん(の)話', 'gs で印を選ぶとその行')
let s:py = 'python3 -I ' . shellescape(expand('<sfile>:p:h:h') . '/bin/the-note-browse')
let s:st = tempname()
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:group . ' 1 1')
let s:deep = system(s:py . ' list ' . shellescape(s:st) . ' すっぱい')
call system(s:py . ' act ' . shellescape(s:st) . ' deep')
let s:flat = system(s:py . ' list ' . shellescape(s:st) . ' すっぱい')
call Ok(s:deep =~# 'みかん' && s:deep !~# 'りんご', '小グループも含む・周辺の文章（上下）でも探す: ' . s:deep)
call Ok(s:flat =~# 'みかん', '日付ノートの印は直下にも出る: ' . s:flat)
" gs / \l の通常検索では自分自身（印も含む）を出さない
for s:mode in [0, 1, 2]
  call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . shellescape('*') . ' ' . s:mode . ' 0 0 ' . s:jid)
  let s:all = system(s:py . ' list ' . shellescape(s:st) . ' ""')
  call Ok(stridx(s:all, "note\t" . s:jid . "\t") < 0 && stridx(s:all, "group\t" . s:jid . "\t") < 0, '全体検索で自分のノートを除外: ' . s:all)
  call Ok(s:mode == 0 || stridx(s:all, "mark\t" . s:jid . "\t") >= 0, '全体検索でも自分の印は出す(mode ' . s:mode . '): ' . s:all)
  call Ok(stridx(s:all, "group\t" . s:g1 . "\t") >= 0, '全体検索にグループを含める: ' . s:all)
  call system(s:py . ' act ' . shellescape(s:st) . ' rel')
  let s:all = system(s:py . ' list ' . shellescape(s:st) . ' ""')
  call Ok(stridx(s:all, "note\t" . s:jid . "\t") < 0, '関係表示でも自分のノートを除外: ' . s:all)
  call system(s:py . ' act ' . shellescape(s:st) . ' rel')
  call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:group . ' ' . s:mode . ' 1 0 ' . s:jid)
  let s:scoped = system(s:py . ' list ' . shellescape(s:st) . ' ""')
  call Ok(stridx(s:scoped, "note\t" . s:jid . "\t") < 0, '範囲内でも自分のノートを除外: ' . s:scoped)
endfor
" \m / \k は self を指定しないので自分の印を表示する
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:jid . ' 1 0')
let s:own = system(s:py . ' list ' . shellescape(s:st) . ' ""')
call Ok(stridx(s:own, "mark\t" . s:jid . "\t") >= 0, '印専用画面では自分の印を表示: ' . s:own)
call delete(s:st)
%bwipeout!

" 8o. 印の子
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
call the_note#new_mark_child(index(the_note#lines(), '### りんごの理由') + 1, '赤い理由')
stopinsert
let s:mc = expand('%:t:r')
call Ok(BodyN(s:mc)[1:2] ==# ['from:', '[りんごの理由](' . s:jid . '.md#りんごの理由)'], '印の子の親の行: ' . string(BodyN(s:mc)))
call append(line('$'), '本文')
silent update
call Ok(BodyN(s:mc)[2] ==# '[りんごの理由](' . s:jid . '.md#りんごの理由)', '保存しても印を指したまま: ' . string(BodyN(s:mc)))
call Ok(index(Body(s:jid), '[赤い理由](' . s:mc . '.md)') >= 0, '元のノートの印の下に出る: ' . string(Body(s:jid)))
let s:st = tempname()
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:jid . ' 2 0')
let s:both = system(s:py . ' list ' . shellescape(s:st) . ' ""')
call Ok(s:both =~# 'りんごの理由[^\n]*\n[^\n]*↳[^\n]*赤い理由', '探す画面で印の下に子: ' . s:both)
call delete(s:st)
%bwipeout!

" 8p. 印をグループに載せる（mg・グループで \l）
call Ok(the_note#add_mark_to_group(s:g1, s:jid, 'りんごの理由') == 1, '印を載せる')
call Ok(the_note#add_mark_to_group(s:g1, s:jid, 'りんごの理由') == 0, '同じ印は1つだけ')
" modifiable がオフのバッファ（右の窓など）に開かれたグループにも、エラーなく載せられる
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
setlocal nomodifiable
let s:err = ''
try
  call the_note#add_mark_to_group(s:g1, s:jid, 'もう一つの印')
catch
  let s:err = v:exception
endtry
call Ok(s:err ==# '', 'nomodifiable でもエラーにならない: ' . s:err)
call Ok(!&modifiable && join(the_note#lines(), "\n") =~# 'もう一つの印', 'nomodifiable のままで中身は直る')
setlocal modifiable
edit #
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
call append(line('$'), '')
silent write
let s:gl = Body(s:g1)
call Ok(index(s:gl, '[りんごの理由](' . s:jid . '.md#りんごの理由)') > index(s:gl, 'note:'), '保存しても残る: ' . string(s:gl))
call Ok(match(Body(s:jid)[0:4], s:g1) < 0, '元のノートは分類グループの子にならない: ' . string(Body(s:jid)[0:4]))
call the_note#browse_done({'purpose': 'link', 'buf': bufnr('%'), 'lnum': 1}, '', [['mark', s:jid, ML('みかん(の)話')]])
call Ok(index(Body(s:g1), '[みかん(の)話](' . s:jid . '.md#みかんの話)') > index(Body(s:g1), 'note:'), 'グループで \l の印は down へ: ' . string(Body(s:g1)))
let s:st = tempname()
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:g1 . ' 1 0')
let s:gml = system(s:py . ' list ' . shellescape(s:st) . ' ""')
call Ok(s:gml =~# 'みかん' && s:gml =~# 'りんごの理由', '探す画面でグループの印: ' . s:gml)
call delete(s:st)
%bwipeout!

" 8q. YAML は二重にならない
call Ok(len(filter(Body(s:g1), 'v:val ==# "---"')) == 2, 'YAML は1つ: ' . string(Body(s:g1)[0:8]))

" 8r. バックリンクは一番うしろに文字で
call writefile(['# 引く側', ''], g:the_note_dir . '/20000101000011.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000011.md')
call append(line('$'), '[みかんの話へ](' . s:jid . '.md#みかんの話)')
silent update
let s:bl = Body(s:jid)
let s:mi = index(s:bl, '### みかん(の)話')
call Ok(s:bl[s:mi + 1 : s:mi + 4] ==# ['up:', '[G1](' . s:g1 . '.md)', 'backlinks:', '[引く側](20000101000011.md)'], '印へのバックリンクは印の下に: ' . string(s:bl))
let s:ri = index(s:bl, '### りんごの理由')
call Ok(s:bl[s:ri + 1 : s:ri + 5] ==# ['up:', '[G1](' . s:g1 . '.md)', 'backlinks:', '[index](index.md)', '[赤い理由](' . s:mc . '.md)'], '印の下に up・backlinks（子も）: ' . string(s:bl))
call Ok(index(s:bl, '[赤い理由](' . s:mc . '.md)') == s:ri + 5, '印の子はバックリンクに1回だけ: ' . string(s:bl))
silent! %bwipeout!
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
call append(line('$'), ['', '### 下に書いた印'])
silent update
let s:bl = Body(s:jid)
call Ok(index(s:bl, '### 下に書いた印') >= 0, 'backlinks の下に書いても消えない: ' . string(s:bl))
silent! %bwipeout!

" 8t. 印の下の group: を手で書くとグループに載る・消すと外れる
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
let s:hi = index(the_note#lines(), '### 下に書いた印') + 1
call append(s:hi, ['group:', '[G2](' . s:g2 . '.md)'])
silent update
call Ok(index(Body(s:g2), '[下に書いた印](' . s:jid . '.md#下に書いた印)') > index(Body(s:g2), 'note:'), '印の下に書くとグループに載る: ' . string(Body(s:g2)))
call deletebufline('%', s:hi + 1, s:hi + 2)
silent update
call Ok(index(Body(s:g2), '[下に書いた印](' . s:jid . '.md#下に書いた印)') < 0, '消すと外れる: ' . string(Body(s:g2)))
silent! %bwipeout!

" 8s. 同じノートの中の印へリンクして、そこへ飛ぶ
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
let s:ml2 = index(Body(s:jid), '### みかん(の)話') + 1
call cursor(index(the_note#lines(), '### みかん(の)話') + 3, 1)
call the_note#browse_done({'purpose': 'link', 'buf': bufnr('%'), 'lnum': line('.')}, '', [['mark', s:jid, s:ml2]])
let s:self = search('(' . s:jid . '.md#', 'n')
call Ok(s:self > 0, '自分の印へのリンク: ' . string(the_note#lines()))
call cursor(s:self, 2)
execute "normal \<CR>"
call Ok(expand('%:t:r') ==# s:jid && the_note#gl('.') ==# '### みかん(の)話', '自分の印へ飛ぶ: ' . the_note#gl('.'))
silent! %bwipeout!

" 9. 作り直し: 壊した down を直す
call writefile(['# 子B', '', 'down:', '[ゴミ](00000000000000.md)'], g:the_note_dir . '/' . s:b . '.md')
bufdo set nomodified
%bwipeout!
TheNoteRebuild
call Ok(Body(s:b) ==# ['# 子B'], '作り直し（壊れた down は消え、from: の子は出さない）: ' . string(Body(s:b)))

" 10. 自動保存でも YAML と保存フック（印の変換・バックリンク更新）を保つ
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
call append(match(the_note#lines(), '^$') + 1, ['### 自動保存の印', '', '[子A改](' . s:a . '.md)', ''])
doautocmd <nomodeline> InsertLeave
call Ok(!&modified && index(Body(s:g1), '### 自動保存の印') >= 0, 'Esc で印を変換して保存')
call Ok(BodyN(s:g1)[0:2] ==# ['---', 'type: group', '---'], '自動保存でも YAML を保存')
call Ok(index(Body(s:a), '[自動保存の印](' . s:g1 . '.md)') >= 0, '自動保存でもバックリンクを更新（上の印まで遡る）: ' . string(Body(s:a)))
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:a . '.md')
call append(match(the_note#lines(), '^$') + 1, ['移動時の自動保存', ''])
TheNoteIndex
call Ok(index(Body(s:a), '移動時の自動保存') >= 0, '移動時の自動保存')

" 11. mg 専用の印検索、グループ名優先、全グループ検索
let s:st = tempname()
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . s:jid . ' 1 0 0 "" ownmarks')
let s:own = system(s:py . ' list ' . shellescape(s:st) . ' みかん')
call Ok(s:own =~# 'みかん' && s:own !~# 'りんご', 'mg の印検索')
call system(s:py . ' init ' . shellescape(s:st) . ' ' . shellescape(g:the_note_dir) . ' ' . shellescape('*') . ' 0 0 0 "" groupadd')
let s:groups = system(s:py . ' list ' . shellescape(s:st) . ' G1')
call Ok(stridx(s:groups, "group\t" . s:g1 . "\t") >= 0, 'mg のグループ検索')
call delete(s:st)
call Ok(empty(maparg('gc', 'n')) && empty(maparg('gz', 'n')) && !exists(':TheNoteGroups') && maparg('gt', 'n') =~# 'tag#open' && maparg('gt', 'x') =~# 'tag#visual' && maparg('go', 'n') =~# 'go#open' && maparg('gl', 'n') =~# "blocks('link')" && maparg('gs', 'n') =~# 'browse_open', '分類は gt。gl / gs はブロックの一覧')
call Ok(maparg('ga', 'n') =~# 'name_block' && maparg('gm', 'n') =~# 'open#current' && maparg('gx', 'n') =~# 'squeeze_blanks' && maparg('gr', 'n') =~# 'retitle' && empty(maparg('nt', 'n')), 'ga は名前・gm はアプリ・gr は題・gx・nt は無い')
" 11a. ブロック（--- で区切る）。名前はブロックの先頭の ### だけ
let s:bid = '20000101000097'
call writefile(['# ブロックの試験', '', '一つ目の文', '一つ目の続き', '', '---', '', '### 名前B', '', '二つ目の文', '二つ目の続き', '三行目', '', '---', '', '三つ目の文'], g:the_note_dir . '/' . s:bid . '.md')
function! BState(st, extra) abort
  call writefile([json_encode(extend({'vault': g:the_note_dir, 'special': 'blocks', 'act': 'link', 'self': '20000101000097', 'cur': 11,
        \ 'scope': 'note', 'gstack': [], 'unc': v:false, 'split': v:null, 'focus': v:null, 'focus_on': v:true}, a:extra))], a:st)
endfunction
function! BRead(st) abort
  return json_decode(join(readfile(a:st), ''))
endfunction
function! BSet(st, extra) abort
  call writefile([json_encode(extend(BRead(a:st), a:extra))], a:st)
endfunction
function! BList(st, q) abort
  return filter(split(system(s:py . ' list ' . shellescape(a:st) . ' ' . shellescape(a:q)), "\x01"), 'v:val !=# ""')
endfunction
let s:st = tempname()
call BState(s:st, {})
let s:bl = reverse(BList(s:st, ''))
call Ok(len(s:bl) == 4 && s:bl[0] =~# "^note\t" . s:bid . "\t1\t.*▤" && s:bl[1] =~# "^block\t" . s:bid . "\t3\t" && s:bl[2] =~# "^block\t" . s:bid . "\t8\t" && s:bl[3] =~# "^block\t" . s:bid . "\t16\t", '今のページ: ▤ ノート全体と、ブロックが本文の順（画面の上から）: ' . string(s:bl))
call Ok(s:bl[2] =~# '名前B' && s:bl[2] =~# '二つ目の文' && s:bl[2] =~# '二つ目の続き' && s:bl[2] !~# '三行目', '名前と本文2行: ' . s:bl[2])
call Ok(s:bl[1] =~# '一つ目の文' && s:bl[1] =~# '一つ目の続き' && split(s:bl[1], "\t")[3] =~# '^ *\e\[2m│', '名前のないブロックは本文2行（最初の文を見出しにしない）: ' . s:bl[1])
call Ok(system(s:py . ' focus ' . shellescape(s:st)) =~# 'pos(2)', 'カーソルのあるブロックを選ぶ')
let s:bl = BList(s:st, '三行目')
call Ok(len(s:bl) == 1 && s:bl[0] =~# '名前B' && s:bl[0] !~# '二つ目の文', '検索: 中身が当たった印は印の名前の1行: ' . string(s:bl))
call BState(s:st, {'act': 'go', 'self': ''})
call Ok(len(filter(BList(s:st, '二つ目の文'), 'v:val =~# "^block\t" . s:bid')) == 1, '打つと全体から。中身もはじめから探す')
call Ok(len(filter(BList(s:st, 'ブロックの試験'), 'v:val =~# "^note\t" . s:bid')) == 1, 'OFF でも個別ノートの題は探せる（▤ 1件）')
call system(s:py . ' act ' . shellescape(s:st) . ' inner')
call Ok(len(filter(BList(s:st, '二つ目の文'), 'v:val =~# "^block\t" . s:bid')) == 1, 'o で ON: 個別ノートの中もブロックで')
call system(s:py . ' act ' . shellescape(s:st) . ' inner')
call Ok(BList(s:st, 'G1')[0] =~# "^group\t" . s:g1, 'gs: グループ名に当たったら先（検索欄に近い所）')
call BState(s:st, {'act': 'group', 'kind': 'unc'})
call Ok(len(filter(BList(s:st, ''), 'v:val =~# "^note\t" . s:bid')) == 1, '未分類: どこにも入っていない個別ノート')
call BState(s:st, {})
call Ok(system(s:py . ' key ' . shellescape(s:st) . ' right block ' . s:bid . ' 8') =~# 'reload', '→ でブロックの中へ')
let s:bl = reverse(BList(s:st, ''))
call Ok(len(s:bl) == 3 && s:bl[0] =~# "^split\t" . s:bid . "\t10\t" && s:bl[2] =~# "^split\t" . s:bid . "\t12\t", 'ブロックの中は行の一覧（最初の行も。印を付けられる）: ' . string(s:bl))
call Ok(system(s:py . ' key ' . shellescape(s:st) . ' s split ' . s:bid . ' 11') =~# 'accept' && BRead(s:st)['do_split'], 'ブロックの中の s は分ける')
call BSet(s:st, {'do_split': v:false})
call Ok(system(s:py . ' key ' . shellescape(s:st) . ' enter split ' . s:bid . ' 11') !~# 'accept' && type(BRead(s:st)['naming']) == v:t_dict, 'ブロックの中の Enter は、その行に印（名前を打つ）')
call BSet(s:st, {'naming': v:null})
call system(s:py . ' key ' . shellescape(s:st) . ' left')
call Ok(BList(s:st, '')[0] =~# "^block\t", '← で戻る')
call delete(s:st)
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:bid . '.md')
" gl: 名前のないブロックは聞かずに自動の名前（本文の先頭から 40 文字）。自動の名前は .the-note/auto-names.json に
call cursor(16, 1)
let s:an = the_note#auto_name(s:bid, 3)
call Ok(s:an ==# '一つ目の文一つ目の続き', '自動の名前: 行をつなげる: ' . s:an)
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': 16, 'self': s:bid, 'state': {'name': s:an, 'auto': 1}}, '', [['block', s:bid, 3]])
call Ok(the_note#lines()[2:4] == ['### 一つ目の文一つ目の続き', '', '一つ目の文'] && the_note#lines()[-1] ==# '[一つ目の文一つ目の続き](' . s:bid . '.md#一つ目の文一つ目の続き)', 'gl: 名前が無ければ自動の名前でリンク: ' . string(the_note#lines()))
call Ok(join(readfile(g:the_note_dir . '/.the-note/auto-names.json')) =~# s:bid . '#', '自動の名前を記録')
call writefile(['# 名前の決まり', '', '[以前の議論](20000707000001.md)', '', 'そもそも分類する必要があるのかな。', '全部AIに任せてもいいのかもしれない。', 'ただ、思考のための分類は必要だと思う。', '', '---', '', '[だけ](20000707000001.md) ![](attachments/a.png)', '', '---', '', 'https://example.com を見る **太字** と `code`'], g:the_note_dir . '/20000707000001.md')
call Ok(the_note#auto_name('20000707000001', 3) ==# 'そもそも分類する必要があるのかな。全部AIに任せてもいいのかもしれない。', '40 文字の中の最後の「。」まで（リンクは数えない）: ' . the_note#auto_name('20000707000001', 3))
call Ok(the_note#auto_name('20000707000001', 11) ==# '→ だけ', 'リンクだけなら「→ 表示名」: ' . the_note#auto_name('20000707000001', 11))
call Ok(the_note#auto_name('20000707000001', 15) ==# 'を見る 太字 と code', 'URL と装飾は入れない: ' . the_note#auto_name('20000707000001', 15))
" 名前があればその名前でリンク
call cursor(1, 1)
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': 1, 'self': s:bid}, '', [['block', s:bid, index(the_note#lines(), '### 名前B') + 1]])
call Ok(index(the_note#lines(), '[名前B](' . s:bid . '.md#名前b)') > 0, 'gl: 名前のあるブロックへのリンク: ' . string(the_note#lines()))
" Ctrl+R: 名前を付ける（打った名前）。Esc ならやめる
" Ctrl+R: 名前は一覧の中で打つ（state の naming と name で届く）
let s:before = the_note#lines()
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': 1, 'self': s:bid, 'state': {'naming': {'via': 'rename', 'old': '', 'id': s:bid}, 'name': '三つ目'}}, '', [['block', s:bid, index(the_note#lines(), '三つ目の文') + 1]])
call Ok(index(the_note#lines(), '### 三つ目') >= 0 && len(the_note#lines()) == len(s:before) + 2, 'Ctrl+R: 打った名前（リンクは入れない）: ' . string(the_note#lines()))
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': 1, 'self': s:bid, 'state': {'naming': {'via': 'rename', 'old': '三つ目', 'id': s:bid}, 'name': '三つ目改'}}, '', [['block', s:bid, index(the_note#lines(), '### 三つ目') + 1]])
call Ok(index(the_note#lines(), '### 三つ目改') >= 0 && index(the_note#lines(), '### 三つ目') < 0, 'Ctrl+R: 名前を変える: ' . string(the_note#lines()))
" 一覧の中の名前付け（Python 側）: Ctrl+R で入力欄が「名前>」に。一覧はそのブロックだけ。Enter で打った名前、Esc でやめる
let s:ns2 = tempname()
call BState(s:ns2, {'scope': 'note', 'self': s:bid})
let s:r = system(s:py . ' key ' . shellescape(s:ns2) . ' r block ' . s:bid . ' 3')
call Ok(s:r =~# ' header ' && system(s:py . ' header ' . shellescape(s:ns2)) =~# 'change-prompt(.\{-}インサート.\{-}名前> )' && len(BList(s:ns2, 'なんでも')) == 1, 'Ctrl+R: 一覧の中で名前を打つ: ' . s:r)
call Ok(system(s:py . ' header ' . shellescape(s:ns2)) =~# '決める', '下のバーも名前を付ける説明')
call Ok(system(s:py . ' key ' . shellescape(s:ns2) . ' esc block ' . s:bid . ' 3') =~# ' header ' && system(s:py . ' header ' . shellescape(s:ns2)) !~# '名前> ' && len(BList(s:ns2, '')) > 1, 'Esc で名前付けだけやめる')
call system(s:py . ' key ' . shellescape(s:ns2) . ' r block ' . s:bid . ' 3')
call Ok(system('FZF_QUERY=新しい名 ' . s:py . ' key ' . shellescape(s:ns2) . ' enter block ' . s:bid . ' 3') =~# 'accept' && json_decode(join(readfile(s:ns2), '')).name ==# '新しい名', 'Enter で打った名前に決める')
call delete(s:ns2)
" gc で入れたあとも、グループの一覧に名前のないブロックが出る
call the_note#add_mark_to_group(s:g1, s:bid, '一つ目の文一つ目の続き')
let s:st = tempname()
call BState(s:st, {'scope': 'groups', 'gstack': [s:g1]})
call Ok(join(BList(s:st, ''), '') =~# '一つ目の続き', 'グループの中にブロックが出る')
call BState(s:st, {'act': 'group', 'kind': 'unc'})
call Ok(join(BList(s:st, ''), '') !~# '一つ目の続き', '入れたら未分類から消える')
call delete(s:st)
" gc: 名前は、グループを選んでから付ける（選ばずにやめたら何も変えない）
let s:before = the_note#lines()
let s:k = index(Body(s:bid), '二つ目の文') + 1
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'mark_id': s:bid, 'mark_text': '二つ目の名', 'mark_k': s:k}, '', [])
call Ok(the_note#lines() == s:before, 'gc: グループを選ばなければ名前も付けない')
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'mark_id': s:bid, 'mark_text': '二つ目の名', 'mark_k': s:k}, '', [['group', s:g1, 1]])
call Ok(index(the_note#lines(), '### 二つ目の名') >= 0 && join(readfile(g:the_note_dir . '/' . s:g1 . '.md'), "\n") =~# s:bid . '.md#二つ目の名', 'gc: 選んだら名前を付けて載せる: ' . string(the_note#lines()))
" ノート（ジャーナリング以外）: 最初は「ノート内ブロック」OFF。全体にはジャーナリングのブロックだけ、ノートは「ノート」の画面に1件ずつ
call writefile(['---', 'diary: 2000-02-02', '---', '# 日付の日記', '', 'じゃーなる本文'], g:the_note_dir . '/20000202000001.md')
call writefile(['# 添付の資料', '', '資料の一行目', '', '---', '', '資料の別の話ひみつ語'], g:the_note_dir . '/20000202000002.md')
let s:ns = tempname()
call BState(s:ns, {'act': 'go', 'self': ''})
let s:all = join(BList(s:ns, ''), '')
call Ok(s:all =~# 'じゃーなる本文' && s:all !~# '資料の一行目', '何も打たず・ページが無いとき: 日記のブロック: ' . s:all[0:200])
call Ok(len(BList(s:ns, 'ひみつ語')) == 1 && BList(s:ns, 'ひみつ語')[0] =~# '資料の別の話' && len(BList(s:ns, '添付')) == 1, 'はじめ: 個別ノートの本文も探す')
call system(s:py . ' key ' . shellescape(s:ns) . ' o')
call Ok(len(BList(s:ns, 'ひみつ語')) == 0 && len(BList(s:ns, '添付')) == 1 && system(s:py . ' header ' . shellescape(s:ns)) =~# '名前だけ', 'o: 名前・題だけ')
call system(s:py . ' key ' . shellescape(s:ns) . ' o')
call Ok(system(s:py . ' key ' . shellescape(s:ns) . ' enter note 20000202000002 1') =~# 'accept', 'ノートで Enter は決める')
call Ok(system(s:py . ' header ' . shellescape(s:ns)) !~# '中身も' && system(s:py . ' header ' . shellescape(s:ns)) =~# 'change-prompt(.\{-}インサート', '入力欄の左に「中身も」が無い（OFF）・［入力］')
call delete(s:ns)
" gl: ノートへのリンク、gc: ノートをグループに入れる
execute 'edit ' . fnameescape(g:the_note_dir . '/20000202000001.md')
call cursor(line('$'), 1)
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': line('$'), 'self': '20000202000001'}, '', [['note', '20000202000002', 1]])
call Ok(index(the_note#lines(), '[添付の資料](20000202000002.md)') >= 0, 'gl: ノートへのリンク: ' . string(the_note#lines()))
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'note_id': '20000202000002'}, '', [['group', s:g1, 1]])
call Ok(index(Body('20000202000002'), '[G1](' . s:g1 . '.md)') >= 0 && index(Body(s:g1), '[添付の資料](20000202000002.md)') >= 0, 'gc: ノートをグループに入れる（ノートの親にする）: ' . string(Body('20000202000002')))
silent! %bwipeout!
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:bid . '.md')
" チェック付きグループ（Ctrl+X）: グループの上で機能の ON/OFF、中ではチェックの入り切り。本文には書かない
let s:cs = tempname()
call BState(s:cs, {'kind': 'groups', 'gstack': [], 'act': 'org', 'self': ''})
call Ok(system(s:py . ' check ' . shellescape(s:cs) . ' group ' . s:g1 . ' 1 2') =~# 'reload', 'Ctrl+X: グループの上でチェック機能 ON')
call Ok(join(Body(s:g1)[0:5], "\n") =~# 'check: on', 'グループの YAML に check: on: ' . string(Body(s:g1)[0:5]))
TheNoteRebuild
call Ok(join(Body(s:g1)[0:5], "\n") =~# 'check: on', '整えても check: on は残る')
call BState(s:cs, {'kind': 'groups', 'gstack': [s:g1], 'act': 'org', 'self': ''})
let s:cl = BList(s:cs, '')
let s:bi = match(s:cl, '^block')
call Ok(s:bi >= 0 && s:cl[s:bi] =~# '☐', 'チェック付きグループの中は ☐ が付く: ' . string(s:cl)[0:200])
let s:f = split(s:cl[s:bi], "\t")
call Ok(system(s:py . ' check ' . shellescape(s:cs) . ' block ' . s:f[1] . ' ' . s:f[2] . ' 2') =~# 'pos(2)', 'Ctrl+X: 中ではチェックの入り切り（位置は変えない）')
call Ok(BList(s:cs, '')[s:bi] =~# '☑' && join(Body(s:g1)[0:5], "\n") =~# 'checked:', 'チェックすると ☑: ' . string(Body(s:g1)[0:5]))
call Ok(index(Body(s:f[1]), '☑') < 0 && join(Body(s:f[1]), '') !~# '☑', '本文にはチェックを書かない')
call BState(s:cs, {'kind': 'groups', 'gstack': [], 'act': 'org', 'self': ''})
call Ok(system(s:py . ' check ' . shellescape(s:cs) . ' group ' . s:g1 . ' 1 2') =~# 'execute(.*confirm-off', 'チェックの履歴があれば、切る前に確認（y）')
call system(s:py . ' act ' . shellescape(s:cs) . ' cont')
call system(s:py . ' act ' . shellescape(s:cs) . ' cont')
call delete(s:cs)
" 同じノートの中のリンクで移動しても、Backspace で元の位置に戻る
call writefile(['# 戻る試験', '', '### 目的地', '', '本文1', '本文2', '', '[目的地へ](20000101000093.md#目的地)'], g:the_note_dir . '/20000101000093.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000093.md')
call cursor(8, 3)
call the_note#follow()
call Ok(the_note#gl('.') ==# '### 目的地', '同じノートのリンクで移動')
call the_note#go_back()
call Ok(line('.') == 8, 'Backspace で元の行に戻る: ' . line('.'))
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:bid . '.md')
" 分ける: 選んだ行の上に ---
let s:k = index(the_note#lines(), '二つ目の続き') + 1
call the_note#browse_done({'purpose': 'blocks', 'act': 'go', 'buf': bufnr('%'), 'lnum': 1, 'self': s:bid, 'state': {'do_split': 1}}, '', [['split', s:bid, s:k]])
let s:k = index(the_note#lines(), '二つ目の続き')
call Ok(the_note#lines()[s:k - 4 : s:k] == ['二つ目の文', '', '---', '', '二つ目の続き'], '→ で分ける（上と下に空行）: ' . string(the_note#lines()))
" ga: ブロックのどこからでも名前を付ける・変える
call cursor(index(the_note#lines(), '三行目') + 1, 1)
let g:the_note_ask = ['続きの話']
call the_note#name_block()
let s:k = index(the_note#lines(), '### 続きの話')
call Ok(s:k > 0 && the_note#lines()[s:k - 2 : s:k + 2] == ['---', '', '### 続きの話', '', '二つ目の続き'], 'ga: ブロックの先頭に名前: ' . string(the_note#lines()))
call cursor(index(the_note#lines(), '二つ目の文') + 1, 1)
let g:the_note_ask = ['名前C']
call the_note#name_block()
call Ok(index(the_note#lines(), '### 名前C') >= 0 && join(readfile(g:the_note_dir . '/' . s:g1 . '.md'), "\n") =~# '\[名前C\](' . s:bid . '.md#名前c)', 'ga: 名前を変えるとリンクも: ' . string(the_note#lines()))
" gs: 選んだブロックへ移動
TheNoteIndex
call the_note#browse_done({'purpose': 'blocks', 'act': 'go', 'buf': bufnr('%'), 'lnum': 1, 'self': ''}, '', [['block', s:bid, index(Body(s:bid), '### 名前C') + 1]])
call Ok(expand('%:t:r') ==# s:bid && the_note#gl('.') ==# '### 名前C', 'gs: ブロックへ移動: ' . the_note#gl('.'))
" Ctrl+L: 押した行の下で分ける。gw: ノートの最後に ---
call writefile(['# 区切り', '', '文A', '文B', '', '---', '', '次の話'], g:the_note_dir . '/20000101000095.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000095.md')
call cursor(3, 1)
call the_note#divider()
call Ok(the_note#lines() == ['# 区切り', '', '文A', '', '---', '', '文B', '', '---', '', '次の話'] && line('.') == 6, 'Ctrl+L: 押した行の下で分ける: ' . string(the_note#lines()) . line('.'))
stopinsert
call cursor(7, 1)
call the_note#divider()
call Ok(the_note#lines()[6:10] == ['文B', '', '---', '', '---'] || the_note#lines()[6:9] == ['文B', '', '---', ''], 'Ctrl+L: 下が空行なら重ねない: ' . string(the_note#lines()))
stopinsert
call writefile(['# 区切り2', '', '文A', '文B'], g:the_note_dir . '/20000101000094.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000094.md')
call cursor(4, 1)
call the_note#divider()
call Ok(the_note#lines() == ['# 区切り2', '', '文A', '文B', '', '---', ''] && line('.') == 7, 'Ctrl+L: 最後の行で: ' . string(the_note#lines()) . line('.'))
stopinsert
call cursor(1, 1)
call Ok(maparg('gw', 'n') =~# 'divider_end' && maparg('g-', 'n') !~# 'divider_end', 'gw がノートの最後に ---（g- は文字を小さくだけ）')
call the_note#divider_end()
call Ok(the_note#lines()[-5:] == ['文B', '', '---', '', ''] && line('.') == len(the_note#lines()), 'gw: ノートの最後に ---（最後が --- なら重ねない）: ' . string(the_note#lines()) . line('.'))
stopinsert
" gc の Ctrl+T: 続けて ⇔ 1回で（覚えておく）
let s:st = tempname()
call BState(s:st, {'act': 'group'})
call Ok(matchstr(system(s:py . ' header ' . shellescape(s:st)), 'change-prompt.\{-}>') !~# '続けて', 'gc: 最初は1回でやめる（入力欄の左に「続けて」が無い）')
call system(s:py . ' act ' . shellescape(s:st) . ' cont')
call Ok(matchstr(system(s:py . ' header ' . shellescape(s:st)), 'change-prompt.\{-}>') =~# '続けて', 'gc: Ctrl+T で続けて')
call BState(s:st, {'act': 'link'})
call Ok(matchstr(system(s:py . ' header ' . shellescape(s:st)), 'change-prompt.\{-}>') =~# '続けて', 'gl も同じ設定（共通）')
call system(s:py . ' act ' . shellescape(s:st) . ' cont')
call delete(s:st)
" 印のすぐ下の空行で gl しても、リンクは印の関係（from: など）にならない
call writefile(['# 印の下', '', '### 印X', '', '本文X'], g:the_note_dir . '/20000101000096.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000096.md')
call cursor(4, 1)
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': 4, 'self': '20000101000096'}, '', [['block', '20000101000096', 3]])
silent update
call Ok(the_note#lines()[2:3] == ['### 印X', ''] && the_note#gl(5) =~# '^\[' && index(the_note#lines(), 'from:') < 0, 'gl は印の関係にしない: ' . string(the_note#lines()))
" gl でグループを選ぶと、グループへのリンク
call cursor(line('$'), 1)
call the_note#browse_done({'purpose': 'blocks', 'act': 'link', 'buf': bufnr('%'), 'lnum': line('$'), 'self': '20000101000096'}, '', [['group', s:g1, 1]])
call Ok(index(the_note#lines(), '[G1](' . s:g1 . '.md)') >= 0, 'gl: グループへのリンク: ' . string(the_note#lines()))
" gc の Ctrl+A: いくつか選んで、まとめて1つのグループに（Ctrl+X で元のグループから抜く）
let s:pick_id = '20000303000001'
call writefile(['# 選ぶ', '', 'ブロック甲の文。続き', '', '---', '', '### 乙', '', '乙の本文'], g:the_note_dir . '/' . s:pick_id . '.md')
call the_note#add_mark_to_group(s:g1, s:pick_id, '乙')
call Ok(index(Body(s:g1), '[乙](' . s:pick_id . '.md#乙)') >= 0, 'Ctrl+A の前: 乙は G1 に')
let s:st = tempname()
call BState(s:st, {'act': 'group', 'self': s:pick_id, 'mode': 'list'})
let s:before = BList(s:st, '')
let s:r = system('FZF_POS=2 ' . s:py . ' key ' . shellescape(s:st) . ' space block ' . s:pick_id . ' 3')
call Ok(s:r =~# 'pos(2)' && s:r !~# 'down', 'Space: 選んでも位置は変えない（下へ動かない）: ' . s:r)
call system(s:py . ' key ' . shellescape(s:st) . ' space block ' . s:pick_id . ' 7')
let s:after = BList(s:st, '')
call Ok(len(json_decode(join(readfile(s:st), '')).sel) == 2 && len(filter(copy(s:after), 'v:val =~# "●"')) == 2 && map(copy(s:after), 'split(v:val, "\t")[2]') == map(copy(s:before), 'split(v:val, "\t")[2]'), 'Space: 2つ選んだ（●・並びは同じ）: ' . string(s:after))
call Ok(len(filter(BList(s:st, '乙'), 'v:val =~# "●"')) == 1, '打っても選んだものは残る')
call Ok(matchstr(system(s:py . ' header ' . shellescape(s:st)), 'change-prompt.\{-}>') =~# '選択 2', '入力欄の左に「選択 2」')
call Ok(system(s:py . ' key ' . shellescape(s:st) . ' enter block ' . s:pick_id . ' 3') =~# 'unbind(' && json_decode(join(readfile(s:st), '')).kind ==# 'dest' && len(json_decode(join(readfile(s:st), '')).dest.items) == 2, '選んだあとの Enter は分類先（入力）へ')
call BState(s:st, {'act': 'group', 'self': s:pick_id, 'mode': 'list'})
call system(s:py . ' key ' . shellescape(s:st) . ' space block ' . s:pick_id . ' 3')
call system(s:py . ' key ' . shellescape(s:st) . ' space block ' . s:pick_id . ' 7')
call system(s:py . ' key ' . shellescape(s:st) . ' space block ' . s:pick_id . ' 7')
call Ok(len(json_decode(join(readfile(s:st), '')).sel) == 1, 'Space もう一度で外す')
call delete(s:st)
let s:g2 = s:mkgroup('移す先G')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:pick_id . '.md')
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'items': [['block', s:pick_id, 3], ['block', s:pick_id, 7]], 'move': 1}, '', [['group', s:g2, 1]])
call Ok(index(Body(s:g2), '[乙](' . s:pick_id . '.md#乙)') >= 0 && join(Body(s:g2)) =~# s:pick_id . '.md#ブロック甲の文', 'まとめて 移す先G に: ' . string(Body(s:g2)))
call Ok(join(Body(s:g1)) !~# s:pick_id . '.md#', '元のグループ（G1）から抜いた: ' . string(Body(s:g1)))
call Ok(index(Body(s:pick_id), '### ブロック甲の文') >= 0, '名前の無いブロックは最初の文が名前: ' . string(Body(s:pick_id)))
" 抜かない（Ctrl+X を押さない）なら、元のグループにも残る
call the_note#add_mark_to_group(s:g1, s:pick_id, '乙')
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'mark_id': s:pick_id, 'mark_text': '乙', 'move': 0}, '', [['group', s:g2, 1]])
call Ok(join(Body(s:g1)) =~# s:pick_id . '.md#乙', '残す: G1 にも残る')
" ノートそのものを移す: ほかのグループの親を外す
call writefile(['# 移すノート', 'up:', '[G1](' . s:g1 . '.md)', '', '本文'], g:the_note_dir . '/20000303000002.md')
call the_note#browse_done({'purpose': 'groupadd', 'buf': bufnr('%'), 'note_id': '20000303000002', 'move': 1}, '', [['group', s:g2, 1]])
call Ok(join(Body('20000303000002')) =~# s:g2 && join(Body('20000303000002')) !~# s:g1, 'ノートを移す: 親は G2 だけ: ' . string(Body('20000303000002')))


" ---- 2026-12-12 再設計: 入力 ⇔ 一覧・q で閉じる・行き先・未分類と除外・取り消し・代表の文
let s:ms = tempname()
call BState(s:ms, {'act': 'go', 'mode': 'input'})
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' esc block ' . s:bid . ' 3') =~# '^rebind(j,k' && json_decode(join(readfile(s:ms), '')).mode ==# 'list', 'Esc: 入力 → 一覧（1文字のキーを入れる）')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' esc block ' . s:bid . ' 3') ==# '', 'Esc: 一覧では何もしない（閉じない）')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' q block ' . s:bid . ' 3') =~# '^abort', 'q で閉じる')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' / block ' . s:bid . ' 3') =~# '^unbind(' && json_decode(join(readfile(s:ms), '')).mode ==# 'input', '/ で入力へ')
call system(s:py . ' key ' . shellescape(s:ms) . ' esc block ' . s:bid . ' 3')
call Ok(system(s:py . ' header ' . shellescape(s:ms)) =~# 'ノーマル' && system(s:py . ' header ' . shellescape(s:ms)) =~# 'Enter.*移動' && system(s:py . ' header ' . shellescape(s:ms)) =~# '?.\{-}他', '一覧の下のバー: Enter 移動 … ? 他')
call system(s:py . ' key ' . shellescape(s:ms) . ' ? block ' . s:bid . ' 3')
call Ok(join(BList(s:ms, ''), '') =~# '直前の操作を取り消す', '? で全部のキー')
call system(s:py . ' key ' . shellescape(s:ms) . ' ? help - 0')
call Ok(BList(s:ms, '')[0] =~# "^block\t", '? でもう一度、元の一覧')
call BSet(s:ms, {'self': s:bid, 'rng': 'all'})
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' tab block ' . s:bid . ' 3') =~# 'reload' && BRead(s:ms).rng ==# 'note' && system(s:py . ' header ' . shellescape(s:ms)) =~# 'このノート', 'Tab: このノートだけ')
call system(s:py . ' key ' . shellescape(s:ms) . ' tab block ' . s:bid . ' 3')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' right group ' . s:g1 . ' 1') =~# 'reload' && json_decode(join(readfile(s:ms), '')).kind ==# 'groups', '→: グループの中へ')
call system(s:py . ' key ' . shellescape(s:ms) . ' b group ' . s:g1 . ' 1')
call Ok(json_decode(join(readfile(s:ms), '')).kind ==# 'blocks', 'b: 前の画面へ')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' enter group ' . s:g1 . ' 1') =~# 'accept', 'gs: グループで Enter はグループのノートを開く')
" 行き先: 新しいグループの行は、当たったものがあれば一番下・無ければ一番上・同じ名前があれば出さない
let s:ds = tempname()
call BState(s:ds, {'act': 'group', 'kind': 'dest', 'dest': {'op': 'classify', 'items': [['block', s:bid, 3]], 'from': '', 'stack': []}})
let s:dl = BList(s:ds, '移す')
call Ok(s:dl[0] =~# "^group\t" && s:dl[-1] =~# "^new\t", '行き先: 当たったグループが上、新しいグループは一番下: ' . string(s:dl))
call Ok(BList(s:ds, 'まだ無い名前の語')[0] =~# "^new\t", '当たらなければ新しいグループが一番上')
call Ok(len(filter(BList(s:ds, 'G1'), 'v:val =~# "^new\t"')) == 0, '同じ名前があれば作る行は出さない')
" 名前の無いブロックは聞かずに自動の名前。分類先は Space で複数。b でやめたら何も変えない
let s:dn = '20000505000009'
call writefile(['# 名前なし', '', '名前の無い文。続き', '', '---', '', '二つ目の名前なし'], g:the_note_dir . '/' . s:dn . '.md')
call BState(s:ds, {'act': 'group', 'self': s:dn, 'kind': 'blocks', 'mode': 'list'})
call system(s:py . ' key ' . shellescape(s:ds) . ' space block ' . s:dn . ' 3')
call system(s:py . ' key ' . shellescape(s:ds) . ' space block ' . s:dn . ' 7')
call Ok(system(s:py . ' key ' . shellescape(s:ds) . ' enter block ' . s:dn . ' 3') =~# 'unbind(' && len(json_decode(join(readfile(s:ds), '')).dest.items) == 2, 'gc: 選んで Enter で分類先（入力）')
let s:before = Body(s:dn)
call system(s:py . ' key ' . shellescape(s:ds) . ' b group ' . s:g1 . ' 1')
call Ok(Body(s:dn) == s:before && json_decode(join(readfile(s:ds), '')).kind ==# 'blocks', 'b でやめたら何も変えない（元の一覧へ）')
call BState(s:ds, {'act': 'group', 'self': s:dn, 'kind': 'dest', 'mode': 'list', 'dest': {'op': 'classify', 'items': [['block', s:dn, 3], ['block', s:dn, 7]], 'from': '', 'stack': []}})
call system(s:py . ' key ' . shellescape(s:ds) . ' space group ' . s:g1 . ' 1')
call Ok(system(s:py . ' key ' . shellescape(s:ds) . ' enter group ' . s:g2 . ' 1') =~# 'accept', '分類先の Enter で決める（名前は聞かない）')
let s:res = json_decode(join(readfile(s:ds), '')).result
call Ok(s:res.op ==# 'classify' && sort(copy(s:res.groups)) == sort([s:g1, s:g2]) && len(s:res.names) == 2 && len(s:res.auto) == 2, '結果: 2つのグループ・自動の名前2つ: ' . string(s:res))
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:dn . '.md')
call the_note#browse_done({'purpose': 'blocks', 'act': 'group', 'buf': bufnr('%'), 'lnum': 1, 'self': s:dn, 'state': json_decode(join(readfile(s:ds), ''))}, '', [['group', s:g2, 1]])
call Ok(index(Body(s:dn), '### 名前の無い文。続き') >= 0 && index(Body(s:dn), '### 二つ目の名前なし') >= 0 && join(Body(s:g1)) =~# s:dn . '.md#二つ目の名前なし' && join(Body(s:g2)) =~# s:dn . '.md#名前の無い文', 'まとめて2つのグループへ（自動の名前）: ' . string(Body(s:dn)))
call delete(s:ds)
" m: グループの中から移すと、そのグループからだけ外す（ほかのグループには残る）
let s:mv = '20000505000001'
call writefile(['# 移す試験', '', '### 移す印', '', '本文'], g:the_note_dir . '/' . s:mv . '.md')
let s:g3 = s:mkgroup('第三G')
let s:g4 = s:mkgroup('移す先4')
call the_note#add_mark_to_group(s:g1, s:mv, '移す印')
call the_note#add_mark_to_group(s:g3, s:mv, '移す印')
let s:gs = tempname()
call BState(s:gs, {'act': 'go', 'kind': 'groups', 'gstack': [s:g1], 'mode': 'list'})
call Ok(system(s:py . ' key ' . shellescape(s:gs) . ' m block ' . s:mv . ' 3') ==# '', 'gs の一覧には m が無い')
call BState(s:gs, {'act': 'org', 'kind': 'groups', 'gstack': [s:g1], 'mode': 'list'})
call Ok(system(s:py . ' key ' . shellescape(s:gs) . ' m block ' . s:mv . ' 3') =~# 'unbind(' && json_decode(join(readfile(s:gs), '')).dest.op ==# 'move', '旧 org 状態の移動先入力の互換性')
call Ok(system(s:py . ' key ' . shellescape(s:gs) . ' b group ' . s:g4 . ' 1') =~# 'rebind(' && json_decode(join(readfile(s:gs), '')).kind ==# 'groups', '行き先で b: やめて元の画面へ')
call Ok(system(s:py . ' key ' . shellescape(s:gs) . ' q group ' . s:g4 . ' 1') =~# '^abort', 'q はいつでも閉じる')
call system(s:py . ' key ' . shellescape(s:gs) . ' m block ' . s:mv . ' 3')
call system(s:py . ' key ' . shellescape(s:gs) . ' enter group ' . s:g4 . ' 1')
let s:gst = json_decode(join(readfile(s:gs), ''))
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:mv . '.md')
call the_note#browse_done({'purpose': 'blocks', 'act': 'org', 'buf': bufnr('%'), 'lnum': 1, 'self': s:mv, 'state': s:gst}, '', [['group', s:g4, 1]])
call Ok(join(Body(s:g4)) =~# s:mv . '.md#移す印' && join(Body(s:g1)) !~# s:mv . '.md#' && join(Body(s:g3)) =~# s:mv . '.md#移す印', 'm: G1 からだけ外して 移す先4 へ（第三G には残る）: ' . string([Body(s:g1), Body(s:g3)]))
" u: 取り消す
call system(s:py . ' undo ' . shellescape(g:the_note_dir))
call Ok(join(readfile(g:the_note_dir . '/' . s:g1 . '.md')) =~# s:mv . '.md#移す印' && join(readfile(g:the_note_dir . '/' . s:g4 . '.md')) !~# s:mv, 'u: 取り消すと元の所に戻る')
" d: 今いるグループから外す
call system(s:py . ' key ' . shellescape(s:gs) . ' d block ' . s:mv . ' 3')
call the_note#browse_done({'purpose': 'blocks', 'act': 'org', 'buf': bufnr('%'), 'lnum': 1, 'self': s:mv, 'state': json_decode(join(readfile(s:gs), ''))}, '', [['block', s:mv, 3]])
call Ok(join(readfile(g:the_note_dir . '/' . s:g1 . '.md')) !~# s:mv . '.md#' && join(readfile(g:the_note_dir . '/' . s:g3 . '.md')) =~# s:mv . '.md#', 'd: G1 からだけ外す')
" グループを移す: 自分の中へは出さない
let s:sub = s:mkgroup('小G', s:g3)
call BState(s:gs, {'act': 'org', 'kind': 'groups', 'gstack': [], 'mode': 'list'})
call system(s:py . ' key ' . shellescape(s:gs) . ' m group ' . s:g3 . ' 1')
call Ok(join(BList(s:gs, '小G'), '') !~# "^group\t" . s:sub && join(BList(s:gs, '第三'), '') !~# "group\t" . s:g3, 'グループを移す先に、自分と中のグループは出ない')
call delete(s:gs)
" 未分類（gc の Tab）と x（除外）・v（表示）
let s:us = tempname()
call writefile(['# 未分類の試験', '', '文その一', '', '---', '', '文その二'], g:the_note_dir . '/20000505000010.md')
call writefile(['---', 'diary: 2000-05-05', '---', '# 未分類の試験', '', '文その一', '', '---', '', '文その二'], g:the_note_dir . '/20000505000010.md')
call BState(s:us, {'act': 'group', 'kind': 'blocks', 'mode': 'list', 'self': '20000505000010'})
call system(s:py . ' key ' . shellescape(s:us) . ' v block - 0')
call Ok(json_decode(join(readfile(s:us), '')).kind ==# 'unc', 'gc の v: 未分類の一覧')
let s:n0 = len(BList(s:us, ''))
call system(s:py . ' key ' . shellescape(s:us) . ' x block 20000505000010 ' . split(filter(BList(s:us, ''), 'v:val =~# "\t20000505000010\t"')[0], "\t")[2])
call Ok(len(BList(s:us, '')) == s:n0 - 1 && filereadable(g:the_note_dir . '/.the-note/excluded.json'), 'x: 未分類の一覧から外す（本文は変えない）')
call system(s:py . ' key ' . shellescape(s:us) . ' v block - 0')
call Ok(len(BList(s:us, '')) == 1 && json_decode(join(readfile(s:us), '')).view ==# 'excl', 'v: 除外済み')
call system(s:py . ' key ' . shellescape(s:us) . ' x ' . join(split(BList(s:us, '')[0], "\t")[0:2], ' '))
call system(s:py . ' key ' . shellescape(s:us) . ' v block - 0')
call system(s:py . ' key ' . shellescape(s:us) . ' v block - 0')
call Ok(len(BList(s:us, '')) == s:n0, 'x（除外済みで）: 戻す')
call delete(s:us)
" 代表の文: 先頭がリンクだけの行なら飛ばす（名前の初期値・一覧の表示・バックリンクの表示）
let s:rp = '20000606000001'
call writefile(['# 代表', '', '最初のブロック', '', '---', '', '[移す印](' . s:mv . '.md#移す印)', '何の目的があるのか。続き', '', '---', '', '[移す印](' . s:mv . '.md#移す印) [G1](' . s:g1 . '.md)'], g:the_note_dir . '/' . s:rp . '.md')
let s:rs = tempname()
call BState(s:rs, {'act': 'link', 'self': s:rp, 'scope': 'note'})
let s:rl = reverse(BList(s:rs, ''))
call Ok(s:rl[2] =~# '移す印.*何の目的があるのか', '一覧: 名前の無いブロックは本文の最初の2行そのまま（リンクの行も）: ' . s:rl[2])
call Ok(the_note#default_name('何の目的があるのか。続き') ==# '何の目的があるのか', '名前の初期値')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:rp . '.md')
silent write
call the_note#rebuild()
call Ok(join(Body(s:mv)) =~# '\[何の目的があるのか。続き\](' . s:rp . '.md)', 'バックリンク: 名前の無いブロックからは代表の文（リンク先と同じ名前にならない）: ' . string(Body(s:mv)))
" 先頭のブロック（前に --- が無い）も、名前が無ければ代表の文
let s:rq = '20000606000002'
call writefile(['---', 'diary: 2000-06-06', '---', '# 2000-06-06', '', '冷笑について議論した', '[別](' . s:rp . '.md)', '', '[移す印](' . s:mv . '.md#移す印)', '感想。続き'], g:the_note_dir . '/' . s:rq . '.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:rq . '.md')
silent write
call the_note#rebuild()
call Ok(join(Body(s:mv)) =~# '\[冷笑について議論した\](' . s:rq . '.md)', 'バックリンク: 先頭のブロックも代表の文（日付の題にしない）: ' . string(Body(s:mv)))
" 日記でないノートの先頭のブロックは題のまま（見出し「## …」を名前にしない）
let s:rr = '20000606000003'
call writefile(['# まとめの題 AI', '', '## 結論の見出し', '', '[移す印](' . s:mv . '.md#移す印)', '本文'], g:the_note_dir . '/' . s:rr . '.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:rr . '.md')
silent write
call the_note#rebuild()
call Ok(join(Body(s:mv)) =~# '\[まとめの題 AI\](' . s:rr . '.md)' && join(Body(s:mv)) !~# '## 結論', 'バックリンク: 日記でないノートの先頭は題のまま: ' . string(Body(s:mv)))
call delete(s:rs)
call Ok(maparg('gj', 'n') =~# 'journal' && empty(maparg('<Leader>j', 'n')), 'gj は今日のジャーナリング。Leader キーは使わない')
" 11b. 印そのものがリンクなら、同じノートを印の下の down: に重ねない
call writefile(['# 要約X', 'from:', '[まとめ印](20000101000099.md#まとめ印)', '', '要点'], g:the_note_dir . '/20000101000098.md')
call writefile(['# 親Y', '', '本文', '', '### [まとめ印](20000101000098.md)', ''], g:the_note_dir . '/20000101000099.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20000101000099.md')
call the_note#rebuild()
silent update
call Ok(index(Body('20000101000099'), 'down:') < 0 || Body('20000101000099')[index(Body('20000101000099'), 'down:'):] !~# '20000101000098', 'リンク付き印は同じノートを下に重ねない: ' . string(Body('20000101000099')))
" 12. リンク付き印の分類・移動と URL の表示
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
call append(5, ['', '### [途中まとめ](' . s:a . '.md)', '', 'https://example.org/a_b_c', '普通の _italic_', ''])
write
call the_note#add_mark_to_group(s:g1, s:jid, '途中まとめ')
call Ok(index(Body(s:g1), '[途中まとめ](' . s:jid . '.md#途中まとめ)') >= 0, 'リンク付き印の分類')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
call cursor(match(the_note#lines(), '\.md#途中まとめ)') + 1, 1)
call the_note#follow()
call Ok(expand('%:t:r') ==# s:jid && the_note#gl('.') ==# '### [途中まとめ](' . s:a . '.md)', '分類からリンク付き印へ')
call the_note#follow()
call Ok(expand('%:t:r') ==# s:a, 'リンク付き印からまとめへ')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
syntax on
setlocal filetype=markdown
call the_note#syntax()
let s:ul = search('https://example.org/a_b_c', 'w')
call Ok(s:ul > 0 && synIDattr(synID(s:ul, 22, 1), 'name') ==# 'TheNoteURL', 'URL の _ は斜体にしない')
call the_note#help()
let s:pop = Pops()
call Ok(!empty(s:pop), 'gh を開ける')
if !empty(s:pop)
  let s:help = s:pop[0]
  let s:filter = popup_getoptions(s:help).filter
  call call(s:filter, [s:help, 'x'])
  call Ok(!empty(popup_getpos(s:help)), '他のキーで閉じない')
  call call(s:filter, [s:help, 'g'])
  call call(s:filter, [s:help, 'h'])
  call Ok(empty(popup_getpos(s:help)), 'gh で閉じる')
endif
" コピーしたリンクで選択範囲をリンクにする（gp・選択中）
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:jid . '.md')
let g:the_note_no_clipboard = 1
call append(line('$'), ['りんごの話をする'])
let s:ln = line('$')
call setreg('"', '[元の長い題](' . s:a . '.md#印の名)' . "\n", 'V')
call cursor(s:ln, 1)
execute "normal! 0vll\<Esc>"
call the_note#link_from_register()
let s:ln = search('の話をする$', 'nw')
call Ok(the_note#gl(s:ln) =~# '^\[りんご\](' . s:a . '\.md#印の名)の話をする$', '選択がコピーしたリンクになる: ' . the_note#gl(s:ln))
call setreg('"', 'ただの文字', 'v')
call setline(s:ln, 'りんごの話をする')
execute "normal! 0vll\<Esc>"
silent! call the_note#link_from_register()
call Ok(the_note#gl(s:ln) ==# 'りんごの話をする', 'リンクでなければ変えない')
" 同じノート内のリンクも、印のバックリンクになる
let s:sid = '20001231235959'
call writefile(['# 自己', '', '### 印の話', '', '本文', '', '[印の話](' . s:sid . '.md#印の話)', '続き'], g:the_note_dir . '/' . s:sid . '.md')
TheNoteRebuild
let s:sid2 = '20001231235958'
call writefile(['# 記号', '', '### なぜ？（だ）', '', '本文', '', '[なぜ？（だ）](' . s:sid2 . '.md#なぜ？（だ）)'], g:the_note_dir . '/' . s:sid2 . '.md')
TheNoteRebuild
let s:sl2 = readfile(g:the_note_dir . '/' . s:sid2 . '.md')
call Ok(index(s:sl2, 'backlinks:') > 0, '古い形（記号あり）のリンクも印を指す: ' . string(s:sl2))
let s:sl = readfile(g:the_note_dir . '/' . s:sid . '.md')
let s:bi = index(s:sl, 'backlinks:')
call Ok(s:bi > 0 && s:sl[s:bi + 1] ==# '[印の話](' . s:sid . '.md)', 'ノート内リンクでも印にバックリンク（上の印に遡る）: ' . string(s:sl))
execute 'edit! ' . fnameescape(g:the_note_dir . '/' . s:sid . '.md')
call cursor(index(the_note#lines(), '[印の話](' . s:sid . '.md)') + 1, 2)
call the_note#follow()
call Ok(the_note#gl('.') ==# '### 印の話', 'バックリンク [印](ID.md) の Enter で、その印へ: ' . the_note#gl('.'))
TheNoteRebuild
call Ok(readfile(g:the_note_dir . '/' . s:sid . '.md') ==# s:sl, '何度やっても同じ（自己バックリンクで増えない）')
" 印の名前を手で変えたら、自分のノートと他のノートのリンクも新しい名前になる
let s:ra = '20001231235950'
let s:rb = '20001231235951'
call writefile(['# 甲', '', '### 旧い名前？', '', '本文', '', '[旧い名前？](' . s:ra . '.md#旧い名前)と[別名](' . s:ra . '.md#旧い名前)'], g:the_note_dir . '/' . s:ra . '.md')
call writefile(['# 乙', '', '[旧い名前？](' . s:ra . '.md#旧い名前)'], g:the_note_dir . '/' . s:rb . '.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:ra . '.md')
call setline(3, '### 新しい名前！')
write
let s:r1 = readfile(g:the_note_dir . '/' . s:ra . '.md')
let s:r2 = readfile(g:the_note_dir . '/' . s:rb . '.md')
call Ok(index(s:r1, '[新しい名前！](' . s:ra . '.md#新しい名前)と[別名](' . s:ra . '.md#新しい名前)') >= 0, '自分のノートのリンクが新しい名前になる: ' . string(s:r1))
call Ok(index(s:r2, '[新しい名前！](' . s:ra . '.md#新しい名前)') >= 0, '他のノートのリンクが新しい名前になる: ' . string(s:r2))
" 見出しと関係の間の空行は詰める
let s:gid = '20001231235940'
call writefile(['# 空行', '', '### 印の話', '', 'down:', '[自己](' . s:sid . '.md)', '', '本文'], g:the_note_dir . '/' . s:gid . '.md')
TheNoteRebuild
let s:gl2 = readfile(g:the_note_dir . '/' . s:gid . '.md')
call Ok(s:gl2[2] ==# '### 印の話' && s:gl2[3] !~# '^\s*$' || s:gl2[3] ==# '', '見出しの直後に空行がない（関係がなければ本文）: ' . string(s:gl2))
call Ok(index(s:gl2, 'down:') < 0 || s:gl2[index(s:gl2, 'down:') - 1] =~# '^###', '関係の行は見出しの直下: ' . string(s:gl2))
" ファイルのパスをリンクにする（vault の attachments/ に取り込む。表示名は拡張子つきのファイル名）
let s:src = fnamemodify(g:the_note_dir, ':h') . '/教科書 稼ぎ方.html'
call writefile(['<p>x</p>'], s:src)
let s:fl = the_note#file_links(s:src)
call Ok(s:fl ==# ['[教科書 稼ぎ方.html](attachments/教科書%20稼ぎ方.html)'], 'パスがリンクになる: ' . string(s:fl))
call Ok(filereadable(g:the_note_dir . '/attachments/教科書 稼ぎ方.html'), 'ファイルが vault に入る')
call Ok(the_note#file_links('file://' . substitute(s:src, ' ', '%20', 'g')) ==# s:fl, 'file:// でも同じ')
call Ok(the_note#file_links('/no/such/file.txt') ==# [], '無いファイルは変えない')
call writefile(['x'], g:the_note_dir . '/../写真 1.png')
call Ok(the_note#file_links(g:the_note_dir . '/../写真 1.png') ==# ['<img src="attachments/写真%201.png" width="50%">'], '画像は <img>（幅 50%）: ' . string(the_note#file_links(g:the_note_dir . '/../写真 1.png')))
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:sid . '.md')
call append(line('$'), [s:src])
write
call Ok(index(the_note#lines(), s:fl[0]) >= 0 && index(the_note#lines(), s:src) < 0, '保存でパスだけの行がリンクになる')
" 取り込んだファイルのリンクの _ が、下の行の表示を壊さない
call writefile(['# 色', '', '[教科書_稼ぎ方_x.html](attachments/教科書_稼ぎ方_x.html)', '', '下の文章'], g:the_note_dir . '/20001231235930.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20001231235930.md')
syntax on
setlocal filetype=markdown
call the_note#syntax()
call Ok(empty(synstack(5, 2)) && empty(synstack(4, 1)), 'ファイルリンクの下の行に装飾が漏れない: ' . string(map(synstack(5, 2), 'synIDattr(v:val, "name")')))
" 保存で上の行が増えても、カーソルは同じ文章の上のまま（表示が飛ばない）
call writefile(['# 位置', '', '### 新しい印', '', '次の行', '', '一番下の文章'], g:the_note_dir . '/20001231235920.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20001231235920.md')
call cursor(search('一番下の文章', 'nw'), 4)
let s:topline = line('w0')
write
call Ok(the_note#gl('.') ==# '一番下の文章' && col('.') == 4, '保存で行が増えてもカーソルは同じ文章: ' . the_note#gl('.') . ' ' . line('.'))
call Ok(index(the_note#lines(), '### 新しい印') >= 0, '印が変換された')
" 印の下の関係（group: など）の行で gl: 関係に混ざらず、本文の最初に入る
let s:ga = '20001231235910'
call writefile(['# 関係', '', '### 印の話', 'group:', '[相手](' . s:sid . '.md)', '', '本文'], g:the_note_dir . '/' . s:ga . '.md')
execute 'edit! ' . fnameescape(g:the_note_dir . '/' . s:ga . '.md')
for s:ln in [3, 4, 5]
  execute 'edit! ' . fnameescape(g:the_note_dir . '/' . s:ga . '.md')
  call cursor(s:ln, 1)
  call the_note#browse_done({'purpose': 'link', 'buf': bufnr('%'), 'lnum': line('.'), 'self': s:ga}, '', [['note', s:sid, 1]])
  let s:gl3 = the_note#lines()
  call Ok(s:gl3[3:6] ==# ['group:', '[相手](' . s:sid . '.md)', '', '[自己](' . s:sid . '.md)'], '印・関係の行の gl は本文の最初に入る（行 ' . s:ln . '）: ' . string(s:gl3))
endfor
" 開いている間に外（AI など）で書き換えられたら、保存で消さない
let s:cid = '20000404000001'
call writefile(['# 外と自分', '', '一行目', '', '---', '', '二行目'], g:the_note_dir . '/' . s:cid . '.md')
execute 'edit! ' . fnameescape(g:the_note_dir . '/' . s:cid . '.md')
call setline(search('^一行目$', 'nw'), '一行目（自分が直した）')
call writefile(readfile(g:the_note_dir . '/' . s:cid . '.md') + ['', '---', '', 'AI が足した行'], g:the_note_dir . '/' . s:cid . '.md')
silent write
call Ok(index(Body(s:cid), '一行目（自分が直した）') >= 0 && index(Body(s:cid), 'AI が足した行') >= 0, '外の変更と自分の変更を合わせて保存: ' . string(Body(s:cid)))
call Ok(index(the_note#lines(), 'AI が足した行') >= 0 && !&modified, '画面にも外の変更が入る: ' . string(the_note#lines()))
" 両方が同じ行を変えた: b なら外の版がノートに、自分の版は（衝突）のノートに
call setline(search('^二行目$', 'nw'), '二行目（自分）')
call writefile(map(readfile(g:the_note_dir . '/' . s:cid . '.md'), {_, l -> l ==# '二行目' ? '二行目（外）' : l}), g:the_note_dir . '/' . s:cid . '.md')
let g:the_note_clash_answer = 'b'
silent write
unlet g:the_note_clash_answer
call Ok(index(Body(s:cid), '二行目（外）') >= 0 && index(Body(s:cid), '二行目（自分）') < 0 && index(the_note#lines(), '二行目（外）') >= 0, '衝突: ノートは外の版: ' . string(Body(s:cid)))
let s:clash = filter(glob(g:the_note_dir . '/*.md', 0, 1), {_, p -> index(readfile(p), '# （衝突）外と自分') >= 0})
call Ok(len(s:clash) == 1 && index(readfile(get(s:clash, 0, '')), '二行目（自分）') >= 0, '衝突: 自分の版は（衝突）のノートに: ' . string(s:clash))
" 自分が何も変えていなければ、外の版をそのまま（上書きしない）
call writefile(readfile(g:the_note_dir . '/' . s:cid . '.md') + ['外だけ'], g:the_note_dir . '/' . s:cid . '.md')
set modified
silent write
call Ok(index(Body(s:cid), '外だけ') >= 0, '自分の変更が無ければ外の版のまま: ' . string(Body(s:cid)))
" gu: 上へ（1つなら直接・複数ならポップで数字選択）
call writefile(['# 上A', '', 'a'], g:the_note_dir . '/20200101000001.md')
call writefile(['# 上B', '', 'b'], g:the_note_dir . '/20200101000002.md')
call writefile(['# 子', 'from:', '[上A](20200101000001.md)', 'up:', '[上B](20200101000002.md)', '', 'x'], g:the_note_dir . '/20200101000003.md')
call writefile(['# 子1', 'up:', '[上B](20200101000002.md)', '', 'x'], g:the_note_dir . '/20200101000004.md')
execute 'edit ' . g:the_note_dir . '/20200101000004.md'
call the_note#go_up()
call Ok(expand('%:t:r') ==# '20200101000002', 'gu: 1つなら直接: ' . expand('%:t:r'))
execute 'edit ' . g:the_note_dir . '/20200101000003.md'
call the_note#go_up()
call Ok(!empty(Pops()), 'gu: 複数ならポップ')
call feedkeys('2', 'x')
call Ok(expand('%:t:r') ==# '20200101000002', 'gu: 数字で選ぶ: ' . expand('%:t:r'))
" ブロックの中の印（2026-12-13）: 途中の ### は分けない・検索では印・ブロック・印の中・ラインの順・1〜4 で絞る・ラインに印
let s:mi = '20000808000001'
call writefile(['---', 'diary: 2000-08-08', '---', '# 2000-08-08', '', '### 大きな話', '', '最初の段落でうみうし', '', '### 小さな印', '', '印の中のうみうし', '', '---', '', '名前の無い所のうみうし', 'つぎの行'], g:the_note_dir . '/' . s:mi . '.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:mi . '.md')
silent write
call Ok(index(the_note#lines(), '---', 6) == index(the_note#lines(), '名前の無い所のうみうし') - 2, '保存しても途中の印で分けない: ' . string(the_note#lines()))
let s:ms = tempname()
call writefile([json_encode({'vault': g:the_note_dir, 'special': 'blocks', 'act': 'go', 'self': '', 'kind': 'blocks', 'mode': 'input'})], s:ms)
let s:r = BList(s:ms, 'うみうし')
let s:ks = map(filter(copy(s:r), 'v:val =~# "\t" . s:mi . "\t"'), 'str2nr(split(v:val, "\t")[2])')
let s:Body = readfile(g:the_note_dir . '/' . s:mi . '.md')
let s:want = [index(s:Body, '### 大きな話') + 1, index(s:Body, '### 小さな印') + 1, index(s:Body, '名前の無い所のうみうし') + 1]
call Ok(s:ks == s:want, '検索: 名前のあるブロック → ブロックの中の印 → ライン: ' . string(s:ks) . string(s:want) . string(s:r))
call Ok(len(filter(copy(s:r), 'v:val =~# "🔖"')) == 2, '印は 🔖 で出る: ' . string(s:r))
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' 4') =~# 'reload' && BRead(s:ms)['filter7'] ==# 'mark', '4 で印だけ')
call Ok(len(filter(BList(s:ms, 'うみうし'), 'v:val =~# "\t" . s:mi . "\t"')) == 2, '印だけ: ブロックの名前と中の印')
call system(s:py . ' key ' . shellescape(s:ms) . ' 5')
call Ok(len(filter(BList(s:ms, 'うみうし'), 'v:val =~# "\t" . s:mi . "\t"')) == 1, '本文だけ: 印の無い所の行')
call system(s:py . ' key ' . shellescape(s:ms) . ' 5')
call Ok(get(BRead(s:ms), 'filter7', '') ==# 'all', '同じ数字でもう一度: すべて')
call BSet(s:ms, {'kind': 'groups', 'gstack': ['x'], 'mode': 'list'})
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' bspace') =~# 'reload', 'Backspace は b と同じ（戻る）')
call BSet(s:ms, {'mode': 'input'})
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' bspace') =~# '^backward-delete-char', '入力の間の Backspace は文字を消す')
call BSet(s:ms, {'mode': 'list', 'kind': 'blocks', 'gstack': []})
let s:kr = index(readfile(g:the_note_dir . '/' . s:mi . '.md'), 'つぎの行') + 1
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' r block ' . s:mi . ' ' . s:kr) =~# '^unbind(', 'r で名前を打つ間はインサート（1文字のキーを外す）')
call Ok(get(BRead(s:ms), 'mode', '') ==# 'input', '名前の間は mode が input')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' bspace') =~# '^backward-delete-char', '名前の欄でも Backspace は文字を消す')
call Ok(system(s:py . ' key ' . shellescape(s:ms) . ' esc') =~# '^rebind(', '名前をやめるとノーマルに戻る')
call Ok(system(s:py . ' header ' . shellescape(s:ms)) =~# 'ノーマル' , '左下にノーマルと出る')
call BSet(s:ms, {'mode': 'input'})
call Ok(system(s:py . ' header ' . shellescape(s:ms)) =~# 'インサート' , '左下にインサートと出る')
call delete(s:ms)
" gc でラインを選ぶと、その行に印（自動の名前・--- は入れない）を付けてグループへ
let s:k = index(readfile(g:the_note_dir . '/' . s:mi . '.md'), 'つぎの行') + 1
call the_note#browse_done({'purpose': 'blocks', 'act': 'group', 'buf': bufnr('%'), 'lnum': 1, 'self': s:mi,
      \ 'state': {'result': {'op': 'classify', 'items': [['block', s:mi, s:k]], 'groups': [s:g1], 'from': '', 'group': ''}}}, '', [])
let s:L = readfile(g:the_note_dir . '/' . s:mi . '.md')
let s:at = index(s:L, '### つぎの行')
call Ok(s:at > 0 && s:L[s:at - 2] ==# '名前の無い所のうみうし' && index(s:L, '---', 6) < s:at && count(s:L, '---') == 3, 'ラインに印: ブロックは分けない: ' . string(s:L))
call Ok(join(Body(s:g1)) =~# s:mi . '.md#つぎの行', 'ラインの印がグループに入る: ' . string(Body(s:g1)))
let s:ms = tempname()
call writefile([json_encode({'vault': g:the_note_dir, 'special': 'blocks', 'act': 'group', 'self': '', 'kind': 'blocks', 'mode': 'list'})], s:ms)
call Ok(join(BList(s:ms, 'つぎの行')) =~# '↳ ▣ G1', 'リンク先の表示: 入っているグループ（最初は ON）: ' . string(BList(s:ms, 'つぎの行')))
call system(s:py . ' key ' . shellescape(s:ms) . ' e')
call Ok(join(BList(s:ms, 'つぎの行')) !~# '↳', 'e で隠す')
call system(s:py . ' key ' . shellescape(s:ms) . ' e')
call delete(s:ms)
" gs: 1件1行・並び（下ほど先: グループ名 → … → 本文）・o で名前だけ・数字で種類
let s:ms = tempname()
call writefile([json_encode({'vault': g:the_note_dir, 'special': 'blocks', 'act': 'go', 'self': '', 'kind': 'blocks', 'mode': 'list'})], s:ms)
let s:r = BList(s:ms, 'G1')
call Ok(!empty(s:r) && s:r[0] =~# '^group' && s:r[0] =~# '📁' && empty(filter(copy(s:r), 'v:val =~# "\n"')), 'gs: グループ名が一番下（先）・1件1行: ' . string(s:r))
let s:r = BList(s:ms, 'つぎの行')
call Ok(!empty(s:r) && s:r[0] =~# '^group' && s:r[1] =~# '🔖', 'gs: グループの中身の次に日記の印の名前: ' . string(s:r))
call system(s:py . ' key ' . shellescape(s:ms) . ' 2')
call Ok(empty(filter(BList(s:ms, 'つぎの行'), 'v:val !~# "^group"')), 'gs: 2 でグループだけ')
call system(s:py . ' key ' . shellescape(s:ms) . ' 2')
call system(s:py . ' key ' . shellescape(s:ms) . ' o')
call Ok(empty(filter(BList(s:ms, 'うみうし'), 'v:val =~# "·"')), 'gs: o で本文は出さない: ' . string(BList(s:ms, 'うみうし')))
call delete(s:ms)
" 日記には、題の下の backlinks: を付けない（日記そのものは引かない）
let s:dj = '20000911000001'
call writefile(['---', 'diary: 2000-09-11', '---', '# 2000-09-11', '', '日記の本文'], g:the_note_dir . '/' . s:dj . '.md')
call writefile(['# 日記を引くノート', '', '[2000-09-11](' . s:dj . '.md)'], g:the_note_dir . '/20000911000002.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:dj . '.md')
call setline('$', '日記の本文（直した）')
silent write
call Ok(index(readfile(g:the_note_dir . '/' . s:dj . '.md'), 'backlinks:') < 0, '日記: 題の下に backlinks: を付けない: ' . string(readfile(g:the_note_dir . '/' . s:dj . '.md')))

" go: ノート内の絞り込み・選択・折りたたみ
let s:ga = '20000909000001'
let s:gb = '20000910000001'
let s:gfile = g:the_note_dir . '/' . s:ga . '.md'
call writefile(['---', 'diary: 2000-09-09', '---', '# 2000-09-09', '', '### 元の話', '', '元の話の本文', '', '---', '', 'べつの話の一行目', 'べつの話の二行目は長い文です', '三', '', '---', '', '[元の話](' . s:ga . '.md#元の話)', '元の話の続き', '', '---', '', '最後のブロック'], s:gfile)
call writefile(['---', 'diary: 2000-09-10', '---', '# 2000-09-10', '', 'ほかのこと'], g:the_note_dir . '/' . s:gb . '.md')
execute 'edit ' . fnameescape(s:gfile)
call cursor(index(the_note#lines(), '三') + 1, 1)
let s:before = [getline(1, '$'), line('.'), col('.')]
call the_note#go#open()
call Ok([getline(1, '$'), line('.'), col('.')] == s:before && &modifiable, 'go: 押しても何も変わらない（本文・カーソル・直せる）')
call Ok(b:the_note_go.bar ==# 'GO | 未分類 | 時系列 | 選択: 0' && empty(maparg('c', 'n')) && empty(maparg('+', 'n')) && maparg('gt', 'n') =~# 'tag#open' && maparg('v', 'n') =~# 'toggle_line', 'go: 未分類表示と操作キー')
call the_note#go#t('jump', 1)
call Ok(getline('.') =~# '元の話', 'go Tab: 次のブロック: ' . getline('.'))
call the_note#go#t('jump', -1)
call Ok(getline('.') ==# 'べつの話の一行目', 'go Shift+Tab: 前のブロック: ' . getline('.'))
" v で行、V でスレッド
call cursor(search('^三$', 'w'), 1)
call the_note#go#t('toggle_line')
call cursor(search('^元の話の本文$', 'w'), 1)
call the_note#go#t('toggle_thread')
call Ok(len(b:the_note_go.sel) == 3 && b:the_note_go.sel[0].kind ==# 'line' && sort(map(b:the_note_go.sel[1:], 'v:val.b')) == [0, 2] && b:the_note_go.bar =~# '選択: 3', 'go v / V: 行とスレッド（2つのブロック）を選ぶ: ' . string(b:the_note_go.sel))
call the_note#go#t('toggle_line')
call Ok(len(b:the_note_go.sel) == 4, 'go v: 別の行も足せる')
call the_note#go#t('toggle_line')
call Ok(len(b:the_note_go.sel) == 3, 'go v: もう一度で外す')
" o: スレッド優先（バッファの中で並べ替え・ファイルは元の順のまま）
call cursor(search('^べつの話の二行目', 'w'), 1)
let s:fbefore = readfile(s:gfile)
call the_note#go#t('set_order', 'thread')
let s:L = getline(1, '$')
call Ok(index(s:L, '-') > 0 && index(s:L, '元の話の続き') < index(s:L, 'べつの話の一行目') && getline('.') =~# '^べつの話の二行目' && b:the_note_go.bar =~# 'スレッド優先', 'go o: スレッドを上に（- で区切る）・カーソルは同じ文: ' . string(s:L))
call Ok(readfile(s:gfile) == s:fbefore, 'go o: ファイルは元の順のまま')
" 並べ替えたまま直す → 元の位置に保存
call setline(search('^元の話の続き$', 'w'), '元の話の続き（直した）')
silent update
" 保存で印などが整えられると、いったん元の順に戻る。go が並べ直す（ふだんは保存のあとに自動で）
call the_note#go#t('sync')
let s:F = readfile(s:gfile)
call Ok(index(s:F, '元の話の続き（直した）') > index(s:F, '三') && index(s:F, '-') < 0 && count(s:F, '---') == 2 + 3, 'go: 並べ替えたまま直すと、元の位置に保存（- は書かない）: ' . string(s:F))
" 選んだものは並べ替えても残る
call Ok(len(b:the_note_go.sel) == 3, 'go o: 選んだものは残る')
" 区切りを消すと保存しない
let s:sepl = search('^-$', 'w')
call setline(s:sepl, 'こわした')
let s:err = ''
try
  silent write
catch
  let s:err = v:exception
endtry
call Ok(s:sepl > 0 && s:err =~# '区切り' && readfile(s:gfile) == s:F, 'go: 区切りを消したら保存しない: ' . s:sepl . s:err . string(getline(1, '$')))
call setline(s:sepl, '-')
call the_note#go#t('sync')
call the_note#go#t('clear')
call cursor(search('^元の話の続き', 'w'), 1)
call the_note#go#t('toggle_line')
call the_note#go#t('toggle')
call Ok(len(b:the_note_go.sel) == 2 && !empty(filter(getmatches(), 'v:val.group ==# "TheNoteGoLine" && v:val.priority > 10')), 'go: 行とブロックの重複選択・行の色を優先')
call the_note#go#t('set_order', 'thread')
call Ok(len(b:the_note_go.sel) == 2 && the_note#lines() == readfile(s:gfile)[3:], 'go o: 選択と保存順を維持')
call the_note#go#t('clear')

function! s:apply_go_tag(group, from, ...) abort
  let l:items = a:from !=# '' ? the_note#go#t('group_items') : the_note#go#t('items', the_note#go#t('targets'))[0]
  let l:op = a:from ==# '' ? 'classify' : 'move'
  let l:tag = a:0 ? a:1 : {'create': [], 'parent': 'index'}
  let l:result = the_note#call('apply_result', {'after': 1},
        \ {'op': l:op, 'from': a:from, 'items': l:items, 'groups': a:group ==# '' ? [] : [a:group], 'tag': l:tag})
  call the_note#go#t('clear')
  call the_note#go#refresh()
  return l:result
endfunction

" 先頭の1行・ブロック全体を区別する。
call cursor(search('^べつの話の一行目$', 'w'), 1)
call the_note#go#t('toggle_line')
call s:apply_go_tag(s:g1, '')
call Ok(search('^べつの話の一行目$', 'nw') > 0 && search('^べつの話の二行目', 'nw') > 0, 'gt: 先頭行だけの分類ではブロック全文を表示')
let s:scopes = the_note#tag#scopes()
call Ok(len(filter(values(s:scopes), 'v:val.text ==# "べつの話の一行目" && index(v:val.groups, s:g1) >= 0')) == 1, 'gt: 行単位の分類を記録')
call cursor(search('^べつの話の一行目$', 'w'), 2)
call s:apply_go_tag(s:g1, '')
call Ok(search('^べつの話の二行目', 'nw') == 0, 'gt: ブロック全体を分類すると即座に隠す')
let s:outside = g:the_note_dir . '/20000909000007.md'
call writefile(['# 取り消しの対象外', '', '追加した文章'], s:outside)
call the_note#go#t('undo')
call Ok(filereadable(s:outside) && readfile(s:outside)[-1] ==# '追加した文章', 'go u: 分類後に作った別のノートを保持')
call Ok(search('^べつの話の一行目$', 'nw') > 0 && search('^べつの話の二行目', 'nw') > 0, 'go u: 未分類表示の途中でブロックの分類を取り消す')
call cursor(search('^最後のブロック$', 'w'), 1)
call the_note#go#t('toggle_line')
call the_note#go#t('exclude')
call Ok(search('^最後のブロック$', 'nw') > 0, 'go x: 行だけの分類不要ではブロックを表示')
call the_note#go#t('exclude')
call Ok(search('^最後のブロック$', 'nw') == 0, 'go x: ブロック全体の分類不要を即時反映')
call the_note#go#t('set_order', 'unc')
call Ok(search('^最後のブロック$', 'nw') > 0 && b:the_note_go.bar =~# '全表示', 'go m: 全表示')
call the_note#go#t('undo')
call Ok(b:the_note_go.bar =~# '全表示' && exists('b:the_note_go'), 'go u: フィルターを維持')
call the_note#go#t('set_order', 'unc')
call Ok(search('^最後のブロック$', 'nw') > 0, 'go u: 分類不要が取り消された')
call the_note#go#t('set_order', 'sim')
call Ok(b:the_note_go.bar =~# '類似', 'go s: 類似に切り替える')
" 階層を作成し、グループの go から所属を変更する。
call cursor(search('^最後のブロック$', 'w'), 1)
let s:child = s:apply_go_tag('', '', {'create': ['小分類'], 'parent': s:g1})
call Ok(!empty(s:child) && BodyN(s:child)[0:2] ==# ['# 小分類', 'parent:', '[G1](' . s:g1 . '.md)'], 'gt: Markdown の parent/group で小分類を作成')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:g1 . '.md')
call Ok(b:the_note_go.group && b:the_note_go.bar =~# '全表示' && maparg('r', 'n') =~# 'tag#reference', 'グループ go: 全表示と参照登録')
call the_note#go#t('set_order', 'unc')
call Ok(b:the_note_go.bar =~# '全表示', 'グループ go: m は適用しない')
call cursor(search('^小分類$', 'w'), 1)
call the_note#go#t('toggle')
call Ok(empty(b:the_note_go.sel), 'グループ go: 構造管理リンクは選べない')
call cursor(search('べつの話の一行目', 'w'), 1)
call the_note#go#t('toggle_line')
call the_note#go#t('set_order', 'thread')
call Ok(len(b:the_note_go.sel) == 1, 'グループ go: リンクの選択は順序を切り替えても維持')
call s:apply_go_tag(s:child, s:g1)
call Ok(join(Body(s:g1)) !~# s:ga . '.md#べつの話' && join(Body(s:child)) =~# s:ga . '.md#べつの話', 'グループ go gt: 選んだ所属を置き換える')
call the_note#go#t('undo')
call Ok(join(Body(s:g1)) =~# s:ga . '.md#べつの話' && join(Body(s:child)) !~# s:ga . '.md#べつの話', 'グループ go u: 移した所属を取り消す')
let s:ref = the_note#create_group('go参照先', 'index')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:child . '.md')
let s:snap = the_note#tag#undo_snapshot()
call the_note#call('add_refparent', s:child, s:ref)
call the_note#tag#undo_seal(s:snap)
call the_note#go#refresh()
call Ok(index(Body(s:child), 'refparent:') >= 0 && index(Body(s:ref), 'refgroup:') >= 0, 'r: 参照の両方向を登録')
let s:catalog = json_decode(system(s:py . ' tag-catalog ' . shellescape(g:the_note_dir)))
call Ok(index(map(filter(s:catalog, 'v:val.id ==# s:child'), 'v:val.path'), 'G1/小分類') >= 0 && index(the_note#call('ups_in', Body(s:child)), s:ref) < 0, 'refparent: 正式な階層や所属へ影響しない')
call the_note#go#t('undo')
call Ok(index(Body(s:child), 'refparent:') < 0 && index(Body(s:ref), 'refgroup:') < 0, 'go u: 参照登録を取り消す')
call Ok(empty(filter(Body(s:child), 'v:val =~# "^[-] \[.\]"')), 'グループ go: 有効化前はチェック欄がない')
call cursor(search('^最後のブロック$', 'w'), 1)
call the_note#go#t('task_mode')
call Ok(BodyN(s:child)[1] ==# 'check: markdown' && join(Body(s:child)) =~# '- \[ \] \[最後のブロック\]', 'グループ go C: Markdown にチェック欄を作成')
call cursor(search('最後のブロック$', 'w'), 1)
call the_note#go#t('check')
call Ok(join(Body(s:child)) =~# '- \[x\] \[最後のブロック\]', 'グループ go c: Markdown のチェックを更新')
call the_note#go#t('undo')
call Ok(join(Body(s:child)) =~# '- \[ \] \[最後のブロック\]', 'グループ go u: チェック操作を戻す')
call the_note#go#open()
call Ok(!exists('b:the_note_go') && empty(maparg('r', 'n')) && maparg('ga', 'n') =~# 'name_block', 'go を抜けて操作を復元')
call Ok(maparg('<Space>', 'n') =~# 'task_toggle' && search('^- \[ \] 最後のブロック$', 'nw') > 0, '通常画面: Markdown チェック欄と Space を使える')
call cursor(search('最後のブロック$', 'w'), 1)
call the_note#go#task_toggle()
call Ok(join(Body(s:child)) =~# '- \[x\] \[最後のブロック\]', '通常画面 Space: チェックを保存')
execute 'bwipeout'
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:child . '.md')
call Ok(search('^- \[x\] 最後のブロック$', 'nw') > 0, '通常画面: 開き直してもチェック状態を表示')
let s:toggle_task = s:py . ' go-check ' . shellescape(g:the_note_dir) . ' ' . s:child . ' ' . shellescape('')
call Ok(trim(system(s:toggle_task)) ==# 'confirm' && join(Body(s:child)) =~# '- \[x\]', 'グループ go C: チェック済みは承認せずに外せない')
call Ok(trim(system(s:toggle_task . ' yes')) ==# 'ok' && join(Body(s:child)) !~# '- \[x\]', 'グループ go C: yes でチェック欄を外す')
execute 'edit ' . fnameescape(s:gfile)
call Ok(search('^G1/小分類$', 'nw') > 0 && empty(maparg('<Space>', 'n')), 'up: 印の所属リンクにフルパス、通常ノートの Space はそのまま')
let s:path_note = '20000909000008'
call writefile(['# 所属先の表示', 'up:', '[小分類](' . s:child . '.md)', '', 'テスト本文'], g:the_note_dir . '/' . s:path_note . '.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/' . s:path_note . '.md')
call Ok(getline(3) ==# 'G1/小分類' && the_note#gl(3) ==# '[G1/小分類](' . s:child . '.md)', 'up: 既存の短い所属リンクもフルパスで表示し、リンク先を維持')

" 並び（2026-12-13）: グループの中は、日記の日付・本文の位置の順（分類した順ではない）。グループは作られた順
let s:og = the_note#create_group('並び順G', 'index')
call writefile(['---', 'diary: 2001-01-11', '---', '# 2001-01-11', '', '### 十一日の話', '本文', ''], g:the_note_dir . '/20010111090000.md')
call writefile(['---', 'diary: 2001-01-10', '---', '# 2001-01-10', '', '### 十日の上', 'a', '', '### 十日の下', 'b', ''], g:the_note_dir . '/20010110230000.md')
call writefile(['---', 'created: "2001-01-10T12:00:00+09:00"', '---', '# 昼に作ったノート', 'up:', '[並び順G](' . s:og . '.md)', ''], g:the_note_dir . '/20010112000000.md')
call the_note#add_mark_to_group(s:og, '20010111090000', '十一日の話')
call the_note#add_mark_to_group(s:og, '20010110230000', '十日の下')
call the_note#add_mark_to_group(s:og, '20010110230000', '十日の上')
call the_note#rebuild()
let s:ol = Body(s:og)
let s:on = s:ol[index(s:ol, 'note:') + 1 :]
call Ok(s:on ==# ['[十日の上](20010110230000.md#十日の上)', '[十日の下](20010110230000.md#十日の下)',
      \ '[昼に作ったノート](20010112000000.md)', '[十一日の話](20010111090000.md#十一日の話)'],
      \ 'グループの中は日記の日付・本文の位置の順（created: はファイル名より先）: ' . string(s:on))
call Ok(match(readfile(g:the_note_dir . '/' . s:og . '.md')[0:3], '^created: "\d\{4}-\d\d-\d\dT\d\d:\d\d:\d\d[+-]\d\d:\d\d"$') > 0, 'グループにも created:')
" 日記には、作り直し（rebuild）でも題の下の backlinks: を付けない
call writefile(['# 日記を引く', '', '[2001-01-11](20010111090000.md)'], g:the_note_dir . '/20010113000000.md')
call the_note#rebuild()
call Ok(index(Body('20010111090000'), 'backlinks:') < 0, '日記: 作り直しでも題の下に backlinks: を付けない: ' . string(Body('20010111090000')))
" 下の行: そのとき使えるキー（割り当てのあるものだけ）
%bwipeout!
execute 'edit ' . fnameescape(g:the_note_dir . '/20010113000000.md')
call the_note#keys#show()
call Ok(the_note#keys#text() =~# 'gj 日記' && the_note#keys#text() =~# 'gs 探す' && the_note#keys#text() !~# 'Enter\|Esc' && !empty(popup_getpos(g:the_note_go_pop)) && popup_getoptions(g:the_note_go_pop).highlight ==# 'TheNoteKeysBar', '下の行: 通常画面のキー（独自のキーだけ・灰色）: ' . the_note#keys#text())
nunmap <buffer> gr
call Ok(the_note#keys#text() !~# 'gr ', '下の行: 割り当ての無いキーは出さない')
call the_note#go#open()
call Ok(the_note#keys#text() =~# '^GO | ' && the_note#keys#text() =~# 'Space ブロック' && the_note#keys#text() =~# '? ヘルプ$' && the_note#keys#text() !~# '折りたたみ' && empty(maparg('z', 'n')) && empty(maparg('<Right>', 'n')), '下の行: go の状態とキー（折りたたみは無い）: ' . the_note#keys#text())
call the_note#go#open()
call Ok(the_note#keys#text() =~# 'gj 日記', '下の行: go を抜けると通常のキー')
call the_note#go#open()
call Ok(empty(maparg('o', 'n')) && empty(maparg('s', 'n')) && !empty(maparg('m', 'n')), 'go: 並び替えの o・s は無い（m は残す）')
call the_note#go#open()
" gC: チェックボックス
%bwipeout!
call writefile(['# チェックの試験', '', 'やること1', '- やること2', '', '### 印'], g:the_note_dir . '/20010114000000.md')
execute 'edit ' . fnameescape(g:the_note_dir . '/20010114000000.md')
call the_note#setup()
call the_note#check#range(1, line('$'))
call Ok(getline(3) ==# '- [ ] やること1' && getline(4) ==# '- [ ] やること2' && getline(1) ==# '# チェックの試験' && getline(6) ==# '### 印', 'gC 範囲: 文の行だけチェックボックスに: ' . string(getline(1, '$')))
call setline(3, '- [x] やること1')
let g:the_note_yes_answer = ''
call the_note#check#range(3, 4)
call Ok(getline(3) ==# '- [x] やること1', 'gC: チェック済みは yes でないと外さない')
let g:the_note_yes_answer = 'yes'
call the_note#check#range(3, 4)
call Ok(getline(3) ==# 'やること1' && getline(4) ==# 'やること2', 'gC: yes で外す: ' . string(getline(3, 4)))
unlet g:the_note_yes_answer
call Ok(maparg('gC', 'n') =~# 'check#normal' && maparg('gC', 'x') =~# 'check#visual', 'gC の割り当て')
" Ctrl+K: ブロックの中の区切り
call cursor(3, 1)
call the_note#subblock()
call Ok(getline(4, 6) == ['', '-', ''] && line('.') == 6, 'Ctrl+K: 空行・-・空行: ' . string(getline(1, '$')))
syntax on
call the_note#syntax()
call Ok(synIDattr(synID(5, 1, 0), 'name') ==# 'TheNoteDivSmall' && empty(prop_list(5)), '「-」は文字のまま小区切りの色（飾りなし）')
call setline(7, 'tag: PKM/紙(紙の自由度)')
call append(7, 'from: [紙のノート](20010113000000.md)')
call Ok(synIDattr(synID(7, 1, 0), 'name') ==# 'TheNoteTagKey' && synconcealed(7, 1)[0] && !synconcealed(7, 6)[0], 'tag: だけをアイコンに')
call Ok(synIDattr(synID(8, 1, 0), 'name') ==# 'TheNoteFromKey' && synconcealed(8, 1)[0] && getline(8) =~# '紙のノート', 'from: だけをアイコンに（リンクの名前は残す）')
" リンク移動: 相手のページの、自分へのリンクの位置へ
call writefile(['# 相手', '', '前の文', '', '---', '', '本文の中で', '[戻る先](20010114000000.md) を引く', '', '中身'], g:the_note_dir . '/20010115000000.md')
call append(line('$'), '[相手](20010115000000.md)')
silent write
call cursor(line('$'), 2)
call the_note#follow()
call Ok(expand('%:t:r') ==# '20010115000000' && the_note#gl('.') =~# '20010114000000', 'リンク移動: 相手のページの自分へのリンクの所: ' . line('.'))
call writefile(['# 無関係', '', '一行目'], g:the_note_dir . '/20010116000000.md')
call the_note#go_back()
call append(line('$'), '[無関係](20010116000000.md)')
silent write
call cursor(line('$'), 2)
call the_note#follow()
call Ok(expand('%:t:r') ==# '20010116000000' && line('.') == 1, 'リンク移動: 題の下のバックリンクだけなら題の行: ' . line('.'))
" gh: ホーム。AI に許すことは 書くまで → すべて → 読むだけ
call Ok(the_note#home#settings().ai ==# 'write', 'AI に許すこと: はじめは書くまで')
call the_note#home#cycle_ai()
call Ok(json_decode(join(readfile(g:the_note_dir . '/.the-note/settings.json'), '')).ai ==# 'all', 'AI に許すこと: 設定に保存')
call Ok(maparg('gh', 'n') =~# 'home#open', 'gh はホーム')

if empty(g:fail)
  call writefile(['ok'], $NOTES . '/../result')
else
  call writefile(g:fail, $NOTES . '/../result')
endif
qall!
