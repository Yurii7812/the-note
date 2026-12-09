" the-note の MCP サーバー（ほかの AI がノートを読み書きできる入口）。
" the-note（bin/the-note から起動した Vim）が動いている間だけ動かす。Vim を閉じると止まる。
let s:root = expand('<sfile>:p:h:h:h')
let s:conf = expand('~/.config/the-note/mcp.json')
let s:state = expand('~/.local/state/the-note/mcp.json')

function! the_note#mcp#start() abort
  if exists('s:job') && job_status(s:job) ==# 'run' | return | endif
  if !filereadable(s:conf) || !executable('python3') | return | endif
  let s:job = job_start(['python3', '-I', s:root . '/bin/the-note-mcp'], {
        \ 'env': {'THE_NOTE_VAULT': expand(g:the_note_dir)},
        \ 'in_io': 'null', 'out_io': 'null', 'err_io': 'null', 'stoponexit': 'term'})
endfunction

function! the_note#mcp#stop() abort
  if exists('s:job') | call job_stop(s:job, 'term') | endif
endfunction

" :TheNoteMcp  動いているかと URL を出す
function! the_note#mcp#info() abort
  if !filereadable(s:conf)
    echo 'MCP の設定がありません（' . s:conf . '）'
    return
  endif
  let l:run = exists('s:job') && job_status(s:job) ==# 'run'
  let l:st = filereadable(s:state) ? json_decode(join(readfile(s:state), '')) : {}
  echo 'MCP: ' . (l:run ? '動いています' : (empty(l:st) ? '止まっています' : 'ほかの the-note が動かしています'))
  if !empty(l:st)
    echo '  このPC: ' . get(l:st, 'local', '')
    echo '  外:     ' . (get(l:st, 'public', v:null) is v:null ? '（' . get(l:st, 'error', 'つないでいます…') . '）' : l:st.public)
  endif
endfunction
