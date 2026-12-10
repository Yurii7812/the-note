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

" ---------------------------------------------------------------- AI につなぐ画面（\c・:TheNoteAi）
" BURESUTO の「AI につなぐ」と同じ: つなぐ/切る・外からも・URL のコピー・Claude Code に足すコマンド・ngrok

function! s:read_json(p) abort
  return filereadable(a:p) ? json_decode(join(readfile(a:p), '')) : {}
endfunction

function! s:write_conf(c) abort
  call mkdir(fnamemodify(s:conf, ':h'), 'p')
  call writefile([json_encode(a:c)], s:conf)
  call setfperm(s:conf, 'rw-------')
endfunction

function! s:running() abort
  return exists('s:job') && job_status(s:job) ==# 'run'
endfunction

function! s:copy(text) abort
  let @+ = a:text
  let @" = a:text
  if executable('wl-copy')
    call system('wl-copy', a:text)
  endif
endfunction

function! s:screen() abort
  let l:c = s:read_json(s:conf)
  let l:st = s:read_json(s:state)
  let l:on = s:running() || !empty(l:st)
  let s:urls = {}
  let l:out = ['AI（Claude・ChatGPT など）に the-note を道具としてつなぐと、チャットで頼むだけで',
        \ 'AI がノートを読み、印を付けてグループに載せたり、まとめを作ったりします。',
        \ 'the-note を開いている間だけつながります。AI は「AI向けマニュアル」に従います。', '']
  if empty(l:c)
    call add(l:out, '状態: 設定がありません（s でつなぐと作ります）')
  else
    call add(l:out, '状態: ' . (l:on ? (s:running() ? 'つながっています' : 'ほかの the-note がつないでいます') : '切れています')
          \ . '　　外からも: ' . (get(l:c, 'outside', v:true) ? 'つなぐ' : 'つながない'))
  endif
  if l:on && !empty(l:st)
    call add(l:out, '')
    if get(l:c, 'outside', v:true) && !empty(get(l:c, 'ngrok', {}))
      if get(l:st, 'public', v:null) isnot v:null
        let s:urls['1'] = l:st.public
        let l:out += ['[1] claude.ai・ChatGPT 用の URL（変わりません・ngrok）', '    ' . l:st.public,
              \ '    claude.ai は「設定 → コネクタ → カスタムコネクタを追加」に貼る。ChatGPT は「設定 → コネクタ」の開発者モード']
      else
        call add(l:out, '    外の URL: ' . (get(l:st, 'error', v:null) is v:null ? 'つないでいます…' : l:st.error))
      endif
    endif
    let s:urls['2'] = get(l:st, 'local', '')
    let s:urls['3'] = 'claude mcp add --transport http the-note ' . get(l:st, 'local', '')
    let l:out += ['[2] このPCの AI 用の URL（Claude Code など）', '    ' . s:urls['2'],
          \ '[3] Claude Code に足すコマンド', '    ' . s:urls['3']]
  endif
  call add(l:out, '')
  let l:ng = get(l:c, 'ngrok', {})
  call add(l:out, 'ngrok: ' . (empty(get(l:ng, 'domain', '')) ? 'なし（URL は使えません。n で設定）' : l:ng.domain . ' を使っています（URL は変わりません）'))
  call add(l:out, '')
  call add(l:out, 's: ' . (l:on ? '切る' : 'つなぐ') . '　o: 外からも つなぐ/つながない　1〜3: コピー　n: ngrok の設定　q / Esc: 閉じる')
  return l:out
endfunction

function! the_note#mcp#screen() abort
  if exists('s:win') && index(popup_list(), s:win) >= 0 | return | endif
  let s:win = popup_create(s:screen(), {'title': ' AI につなぐ ', 'border': [], 'padding': [0, 1, 0, 1],
        \ 'minwidth': 60, 'maxwidth': &columns - 6, 'mapping': 0, 'filter': function('s:filter'),
        \ 'callback': {-> timer_stop(get(s:, 'timer', -1))}})
  let s:timer = timer_start(1000, {-> s:redraw()}, {'repeat': -1})
endfunction

function! s:redraw() abort
  if exists('s:win') && index(popup_list(), s:win) >= 0
    call popup_settext(s:win, s:screen())
  endif
endfunction

function! s:ensure_conf() abort
  let l:c = s:read_json(s:conf)
  if empty(get(l:c, 'token', ''))
    let l:c.token = trim(system('python3 -c "import secrets;print(secrets.token_urlsafe(18))"'))
    let l:c.port = get(l:c, 'port', 47733)
    call s:write_conf(l:c)
  endif
  return l:c
endfunction

function! s:restart() abort
  call the_note#mcp#stop()
  sleep 300m
  call the_note#mcp#start()
endfunction

function! s:filter(win, key) abort
  if a:key ==# 'q' || a:key ==# "\<Esc>"
    call popup_close(a:win)
  elseif has_key(get(s:, 'urls', {}), a:key) && s:urls[a:key] !=# ''
    call s:copy(s:urls[a:key])
    echo 'コピーしました'
  elseif a:key ==# 's'
    if s:running() | call the_note#mcp#stop() | else | call s:ensure_conf() | call the_note#mcp#start() | endif
  elseif a:key ==# 'o'
    let l:c = s:ensure_conf()
    let l:c.outside = !get(l:c, 'outside', v:true)
    call s:write_conf(l:c)
    if s:running() | call s:restart() | endif
  elseif a:key ==# 'n'
    call popup_close(a:win)
    let l:c = s:ensure_conf()
    let l:tok = inputsecret('ngrok の Authtoken（空なら ngrok をやめる）: ')
    if trim(l:tok) ==# ''
      call remove(l:c, 'ngrok')
    else
      let l:dom = input('ngrok のドメイン（〜.ngrok-free.app）: ', get(get(l:c, 'ngrok', {}), 'domain', ''))
      let l:c.ngrok = {'authtoken': trim(l:tok), 'domain': substitute(trim(l:dom), '^https\?://\|/$', '', 'g')}
    endif
    call s:write_conf(l:c)
    if s:running() | call s:restart() | endif
    redraw
    call the_note#mcp#screen()
    return 1
  else
    return 1
  endif
  call s:redraw()
  return 1
endfunction
