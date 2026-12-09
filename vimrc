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

" この PC だけの追加の設定（任意）
if filereadable(expand('~/.config/the-note/vimrc'))
  source ~/.config/the-note/vimrc
endif

" the-note として起動したときは、AI の入口（MCP）も開く（Vim を閉じると止まる）
if get(g:, 'the_note_mcp', 1)
  autocmd VimEnter * call the_note#mcp#start()
endif
