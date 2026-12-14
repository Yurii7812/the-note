" the-note の Vim 設定。the-note コマンドがこれで Vim を起動する
" （ふだんの ~/.vimrc は読むが、変えない）
set nocompatible
set encoding=utf-8

let s:root = fnamemodify(resolve(expand('<sfile>:p')), ':h')

" ふだんの設定（無ければ Vim の標準設定）
if filereadable(expand('~/.vimrc'))
  source ~/.vimrc
else
  unlet! skip_defaults_vim
  source $VIMRUNTIME/defaults.vim
endif

execute 'set runtimepath^=' . fnameescape(s:root)

" 画面は、カーソルが一番上・一番下に来たときだけ動く（Vim 標準の defaults.vim は scrolloff=5 で、端の手前で動いてしまう）
set scrolloff=0 sidescrolloff=0 scrolljump=1

" いちばん下の行は、使えるキーの説明（autoload/the_note/keys.vim）。メッセージはその上の行に出す
set cmdheight=2

" この PC だけの追加の設定（任意）
if filereadable(expand('~/.config/the-note/vimrc'))
  source ~/.config/the-note/vimrc
endif

" Vim プラグイン: ~/.config/the-note/plugins に 1 行ずつ書く（例: tpope/vim-surround。# から後ろは説明）。
" vim-plug が the-note 専用の場所（~/.local/share/the-note/plug）に入り、足りないものは起動時に自動で入る。
" ふだんの ~/.vim・~/.vimrc のプラグインとは別（空なら何もしない）
let s:plugins = []
let s:plug_file = expand('~/.config/the-note/plugins')
if filereadable(s:plug_file)
  for s:l in readfile(s:plug_file)
    let s:l = trim(substitute(s:l, '#.*', '', ''))
    if s:l !=# '' | call add(s:plugins, s:l) | endif
  endfor
endif
if !empty(s:plugins)
  let s:data = (empty($XDG_DATA_HOME) ? expand('~/.local/share') : $XDG_DATA_HOME) . '/the-note'
  let s:plug_vim = s:data . '/plug/autoload/plug.vim'
  if !filereadable(s:plug_vim) && executable('curl')
    call mkdir(s:data . '/plug/autoload', 'p')
    call system('curl -fsSLo ' . shellescape(s:plug_vim) . ' https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim')
  endif
  if filereadable(s:plug_vim)
    execute 'set runtimepath^=' . fnameescape(s:data . '/plug')
    call plug#begin(s:data . '/plugged')
    for s:p in s:plugins
      call plug#(s:p)
    endfor
    call plug#end()
    autocmd VimEnter * if !empty(filter(copy(get(g:, 'plugs', {})), '!isdirectory(v:val.dir)')) | PlugInstall --sync | close | echom 'プラグインを入れました。次に起動したときから使えます' | endif
  else
    echohl WarningMsg | echom 'vim-plug を取得できませんでした（curl が要ります）。プラグインは使いません' | echohl None
  endif
endif

" the-note として起動したときは、AI の入口（MCP）も開く（Vim を閉じると止まる）
if get(g:, 'the_note_mcp', 1)
  autocmd VimEnter * call the_note#mcp#start()
endif

" 折り返した行の中も 1 画面行ずつ動く（Gnosis と同じ）
set wrap linebreak breakindent
nnoremap j gj
nnoremap k gk
nnoremap <Up> gk
nnoremap <Down> gj
xnoremap j gj
xnoremap k gk
xnoremap <Up> gk
xnoremap <Down> gj
" 挿入モードでも画面行で動く。<Cmd> は挿入モードを抜けないので、日本語入力も切れない
function! s:insert_screen_move(down) abort
  let l:ve = &virtualedit
  set virtualedit=onemore
  try
    execute 'normal! ' . (a:down ? 'gj' : 'gk')
  finally
    let &virtualedit = l:ve
  endtry
endfunction
inoremap <silent> <Up> <Cmd>call <SID>insert_screen_move(0)<CR>
inoremap <silent> <Down> <Cmd>call <SID>insert_screen_move(1)<CR>

" 印のアイコン（左端）: Nerd Font の記号フォントがあればブックマークの形（無ければ既定の ⚑）
if !exists('g:the_note_mark_icon') && !empty(glob('~/.local/share/fonts/*NerdFont*') . glob('/usr/share/fonts/**/*NerdFont*'))
  let g:the_note_mark_icon = ""
  let g:the_note_nerd = 1
endif
