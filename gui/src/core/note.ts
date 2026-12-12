// the-note のノートを読む核。bin/thenote.py と bin/the-note-browse の読み方をそのまま移したもの。
// 同じ結果になることを test/parity.test.ts で Python とくらべて確かめる。直すときは両方を直す。

export const LINK = /\[([^\]]*)\]\((\d{14}|index)\.md(?:#([^)]*))?\)/g
const LINK1 = /\[([^\]]*)\]\((\d{14}|index)\.md(?:#([^)]*))?\)/
const HEAD = /^(context|from|group|up|backlinks):\s*$/
const HEAD_G = /^(context|from|up|backlinks):\s*$/ // グループの group: は子の一覧
const TAIL = /^(down|group|note):\s*$/
export const MARK = /^###\s+(\S.*?)\s*$/
const META = /^(context|from|up|group|down|backlinks):\s*$/
const DOWN_NOTE = /^(down|note):\s*$/

const strip = (s: string) => s.trim()
const lstrip = (s: string) => s.replace(/^\s+/, '')

/** k 行目が印（### 語）のすぐ下の関係のかたまりの中か */
export function inMeta(lines: string[], k: number): boolean {
  let i = k - 1
  while (i >= 0 && strip(lines[i])) {
    if (MARK.test(lines[i])) return true
    if (!META.test(lines[i]) && !lstrip(lines[i]).startsWith('[')) return false
    i--
  }
  return false
}

/** 印の行 i のすぐ下のかたまりの最後の行（無ければ i） */
export function metaEnd(lines: string[], i: number): number {
  let j = i + 1
  if (j >= lines.length || !META.test(lines[j])) return i
  while (j + 1 < lines.length && (META.test(lines[j + 1]) || (lstrip(lines[j + 1]).startsWith('[') && LINK1.test(lines[j + 1])))) j++
  return j
}

export function stripMeta(lines: string[]): string[] {
  const out: string[] = []
  let i = 0
  while (i < lines.length) {
    out.push(lines[i])
    i = (MARK.test(lines[i]) ? metaEnd(lines, i) : i) + 1
  }
  return out
}

export function yamlLen(lines: string[]): number {
  if (lines.length && lines[0] === '---') {
    for (let i = 1; i < Math.min(lines.length, 30); i++) if (lines[i] === '---') return i + 1
  }
  return 0
}

export function isGroupLines(lines: string[]): boolean {
  const n = yamlLen(lines)
  if (n && lines.slice(1, n - 1).some(l => strip(l) === 'type: group')) return true
  return lines.slice(n, n + 4).some(l => l === '# index')
}

/** 親の見出しのかたまり [最初の行, 最後の行]（無ければ null） */
export function headRange(lines: string[]): [number, number] | null {
  const pat = isGroupLines(lines) ? HEAD_G : HEAD
  for (let i = yamlLen(lines); i < lines.length; i++) {
    if (pat.test(lines[i])) {
      let j = i
      while (j + 1 < lines.length && strip(lines[j + 1]) && !DOWN_NOTE.test(lines[j + 1])) j++
      return [i, j]
    }
    if (strip(lines[i]) && !lines[i].startsWith('# ')) return null
  }
  return null
}

function backAt(lines: string[]): number {
  const r = headRange(lines)
  const backs: number[] = []
  lines.forEach((l, k) => {
    if (l === 'backlinks:' && !inMeta(lines, k) && !(r && r[0] <= k && k <= r[1])) backs.push(k)
  })
  return backs.length ? backs[backs.length - 1] : lines.length
}

function downAt(lines: string[], b: number): number | null {
  const r = headRange(lines)
  const start = r ? r[1] + 1 : yamlLen(lines)
  for (let k = start; k < b; k++) if (TAIL.test(lines[k]) && !inMeta(lines, k)) return k
  return null
}

/** プログラムが書く所（down: と backlinks:）の始まり。無ければ len */
export function tailStart(lines: string[]): number {
  const b = backAt(lines)
  const d = downAt(lines, b)
  return d === null ? b : d
}

export function downLines(lines: string[]): string[] {
  const b = backAt(lines)
  const d = downAt(lines, b)
  return d === null ? [] : lines.slice(d, b).filter(l => !TAIL.test(l))
}

export function backLines(lines: string[]): string[] {
  const b = backAt(lines)
  return b < lines.length ? lines.slice(b + 1) : []
}

/** 見出しが内部リンク1つだけなら、見える文字を名前にする */
export function markLabel(t: string): string {
  const m = strip(t).match(new RegExp('^' + LINK1.source + '$'))
  return m ? m[1] : t
}

// 印へのリンクの # のあと（スラッグ）: 小文字・記号なし・空白は -
const PUNCT = new RegExp('[\\x00-\\x1f\\x21-\\x2c\\x2e\\x2f\\x3a-\\x40\\x5b-\\x5e\\x60\\x7b-\\x7f' +
  '\\u00a1-\\u00a9\\u00ab-\\u00b4\\u00b6-\\u00b9\\u00bb-\\u00bf\\u2000-\\u206f' +
  '\\u3000-\\u3004\\u3008-\\u3020\\u3030\\u30fb\\uff01-\\uff0f\\uff1a-\\uff20' +
  '\\uff3b-\\uff40\\uff5b-\\uff65]', 'g')

export const slug = (t: string) => t.replaceAll('%20', ' ').toLowerCase().replace(PUNCT, '').replaceAll(' ', '-')
export const anchor = (t: string) => slug(markLabel(t))
export const anchorKey = (a: string) => slug(markLabel(a || ''))

/** 表示用: リンクは文字だけ */
export const plain = (l: string) => strip(l.replace(LINK, (_m, t) => t))

export interface Block { k: number; name: string; lines: [number, string][]; lo: number; hi: number }

export class Note {
  id: string
  lines: string[]
  yaml: Record<string, string> = {}
  ylen = 0
  title: string
  parents: string[] = []
  head: [number, number] = [0, 0]
  body: string[]

  constructor(id: string, text: string) {
    this.id = id
    this.lines = text.split('\n')
    const L = this.lines
    if (L.length && L[0] === '---') {
      for (let i = 1; i < Math.min(L.length, 40); i++) {
        if (L[i] === '---') { this.ylen = i + 1; break }
        const c = L[i].indexOf(':')
        const k = c < 0 ? L[i] : L[i].slice(0, c)
        this.yaml[strip(k)] = c < 0 ? '' : strip(L[i].slice(c + 1))
      }
    }
    this.title = (L.slice(this.ylen).find(l => l.startsWith('# ')) ?? '').slice(2).trim() || id
    let i = this.ylen
    while (i < L.length && (L[i].startsWith('# ') || L[i] === '#' || !strip(L[i]))) i++
    if (i < L.length && (isGroupLines(L) ? HEAD_G : HEAD).test(L[i])) {
      let j = i
      while (j + 1 < L.length && strip(L[j + 1]) && !DOWN_NOTE.test(L[j + 1])) j++
      let ups = L.slice(i, j + 1)
      const b = ups.indexOf('backlinks:')
      if (b >= 0) ups = ups.slice(0, b)
      this.parents = ups.flatMap(l => [...l.matchAll(LINK)].map(m => m[2]))
      this.head = [i, j + 1]
    }
    const end = tailStart(L)
    const [h0, h1] = this.head
    const body = stripMeta(L.slice(0, end).filter((l, k) => k >= this.ylen && !(h0 <= k && k < h1) &&
      !(k < (h0 || end) && l.startsWith('# '))))
    while (body.length && !strip(body[body.length - 1])) body.pop()
    while (body.length && !strip(body[0])) body.shift()
    this.body = body
  }

  get isGroup() { return this.id === 'index' || this.yaml.type === 'group' }
  get isJournal() { return !!this.yaml.diary }

  /** 本文の行の範囲 [start, end)（0 から） */
  bodyRange(): [number, number] {
    const end = tailStart(this.lines)
    if (this.head[0] !== 0 || this.head[1] !== 0) return [this.head[1], end]
    for (let k = this.ylen; k < end; k++) if (this.lines[k].startsWith('# ')) return [k + 1, end]
    return [this.ylen, end]
  }

  /** 本文を --- で区切ったブロック。k は代表の行（1 から）、lo..hi はブロックの行（0 から・hi は含まない） */
  blocks(): Block[] {
    if (this.isGroup) return []
    const L = this.lines
    const [start, end] = this.bodyRange()
    const segs: [number, number][] = []
    let lo = start, code = false
    for (let k = start; k < end; k++) {
      if (lstrip(L[k]).startsWith('```')) code = !code
      if (!code && strip(L[k]) === '---') { segs.push([lo, k]); lo = k + 1 }
    }
    segs.push([lo, end])
    const out: Block[] = []
    for (const [lo, hi] of segs) {
      let k = lo
      while (k < hi && !strip(L[k])) k++
      let name = '', nk: number | null = null
      if (k < hi) {
        const m = L[k].match(MARK)
        if (m) { name = markLabel(m[1]); nk = k; k = metaEnd(L, k) + 1 }
      }
      const lines: [number, string][] = []
      while (k < hi) {
        const l = L[k]
        if (MARK.test(l) && !inMeta(L, k)) { k = metaEnd(L, k) + 1; continue }
        if (strip(l) && !l.startsWith('# ')) lines.push([k + 1, l])
        k++
      }
      if (!name && !lines.length) continue
      out.push({ k: nk !== null ? nk + 1 : lines[0][0], name, lines, lo, hi })
    }
    return out
  }
}

/** リンクだけの行か（リンクが並んでいるだけの行も）。文の中にリンクがある行は違う */
export function linkOnly(l: string): boolean {
  return new RegExp(LINK.source).test(l) && !l.replace(LINK, '').replace(/[\s、，,・|/／*_>\-–—]+/g, '')
}

/** 代表の文: 名前があれば名前。無ければ空行とリンクだけの行を飛ばした最初の文。文が無ければ最初のリンクの表示名。
 *  表示と名前の初期値だけに使う（ブロックの位置・識別 key は変えない） */
export function repText(b: Block): string {
  if (b.name) return b.name
  const r = b.lines.find(([, l]) => !linkOnly(l))
  if (r) return r[1]
  const m = b.lines.length ? b.lines[0][1].match(LINK1) : null
  return m ? m[1] : (b.lines[0]?.[1] ?? '')
}

/** ブロックを指す # の key: 名前か、名前がなければ最初の行（全部） */
export function blockKey(b: Block): string {
  if (b.name) return anchorKey(b.name)
  return b.lines.length ? anchorKey(plain(b.lines[0][1]).replaceAll('[', '').replaceAll(']', '')) : ''
}
