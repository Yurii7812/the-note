vim9script
# 長いノートで、行ごとに回す処理だけをここに置く（Vim9 は速い）。中身は the_note.vim の同じ名前の関数の説明を見る

# s:convert_marks の本体（印の前の --- と、区切り・印のまわりの空行）。リンクの #印 の形はもう直してある行を渡す
export def ConvertMarks(lines: list<string>, end: number, r0: number, r1: number, t: number, y: number, metapat: string): list<string>
  var out: list<string> = []
  var code = false
  var seen = false
  var n = len(lines)
  for i in range(n)
    var line = lines[i]
    if line =~# '^\s*```'
      code = !code
    endif
    var body = i < end && i >= y && i != t && !code && (r0 < 0 || i < r0 || i > r1)
    var mark = body && line =~# '^###\s\+\S'
    if body && line ==# '---'
      if !empty(out) && out[-1] !~# '^\s*$'
        add(out, '')
      endif
      seen = false
    elseif mark && seen
      while !empty(out) && out[-1] =~# '^\s*$'
        remove(out, -1)
      endwhile
      extend(out, ['', '---'])
      seen = false
    endif
    if mark && !empty(out) && out[-1] !~# '^\s*$' && out[-1] !~# '^\(context\|from\|group\|up\):$' && out[-1] !~# '^# '
      add(out, '')
    endif
    if body && line =~# '\S' && line !=# '---'
      seen = true
    endif
    if body && line ==# '---' && i + 1 < n && lines[i + 1] !~# '^\s*$'
      extend(out, [line, ''])
      continue
    endif
    add(out, line)
    if mark && i + 1 < n && lines[i + 1] !~# '^\s*$' && lines[i + 1] !~# metapat
      add(out, '')
    endif
  endfor
  return out
enddef
