// the-note GUI の画面。普通の文章エディターに、the-note の操作をボタンと Ctrl のキーで足しただけ（docs/GUI.md）
import { EditorState, StateField, Transaction, Annotation, type Range } from '@codemirror/state'
import { EditorView, Decoration, type DecorationSet, WidgetType, keymap } from '@codemirror/view'
import { defaultKeymap, history, historyKeymap } from '@codemirror/commands'
import { Note, LINK, MARK, anchor, anchorKey, blockKey, repText, tailStart, markLabel } from '../core/note'
import { T, setLang } from './i18n'
import type { Api, BrowseRow, BrowseView } from '../main/preload'

const api = (window as unknown as { theNote: Api }).theNote
const remote = Annotation.define<boolean>()   // 読み込み・整えた結果の入れ替え（保存しない）
const REL = /^(context|from|up|group|down|backlinks|note):\s*$/
const ICON: Record<string, string> = { from: '↖', up: '▣', backlinks: '⇆', group: '▤', note: '☰', down: '☰', context: '⋯' }

let vault = ''
let cur = ''                     // 開いているノートの ID
interface Place { id: string; pos: number; top: number }
const back: Place[] = []
const fwd: Place[] = []

// ---- 見せ方: YAML は隠す・リンクは文字だけ・--- は線・### は小見出し・関係はアイコン ----
class Hidden extends WidgetType { toDOM() { return document.createElement('span') } }
class Rule extends WidgetType { toDOM() { const s = document.createElement('span'); s.className = 'cm-rule'; return s } }
class RelIcon extends WidgetType {
  constructor(readonly kind: string) { super() }
  eq(o: RelIcon) { return o.kind === this.kind }
  toDOM() {
    const s = document.createElement('span')
    s.className = 'cm-rel-icon'
    s.textContent = ICON[this.kind] ?? '·'
    s.title = (T as unknown as Record<string, string>)['rel_' + this.kind] ?? this.kind
    return s
  }
}
class Img extends WidgetType {
  constructor(readonly src: string, readonly width: string) { super() }
  eq(o: Img) { return o.src === this.src && o.width === this.width }
  toDOM() {
    const i = document.createElement('img')
    i.src = /^[a-z]+:/.test(this.src) ? this.src : 'file://' + vault + '/' + this.src
    i.style.width = this.width || '50%'
    i.className = 'cm-img'
    return i
  }
}

function build(state: EditorState): DecorationSet {
  const doc = state.doc
  const lines = doc.toString().split('\n')
  const n = new Note(cur || 'x', lines.join('\n'))
  const tail = tailStart(lines)
  const sel = state.selection.main
  const out: Range<Decoration>[] = []
  const onLine = (k: number) => { const l = doc.line(k + 1); return sel.from <= l.to && sel.to >= l.from }
  // YAML（最初の --- から --- まで）
  if (n.ylen > 0 && n.ylen <= lines.length) {
    out.push(Decoration.replace({ block: true, widget: new Hidden() }).range(doc.line(1).from, doc.line(n.ylen).to))
  }
  let code = false
  for (let k = n.ylen; k < lines.length; k++) {
    const l = lines[k]
    const line = doc.line(k + 1)
    if (l.trimStart().startsWith('```')) { code = !code; continue }
    if (code) continue
    if (l.startsWith('# ')) {
      out.push(Decoration.line({ class: 'cm-title' }).range(line.from))
      if (!onLine(k)) out.push(Decoration.replace({}).range(line.from, line.from + 2))
    } else if (REL.test(l)) {
      const kind = l.replace(/:.*/, '')
      out.push(Decoration.line({ class: 'cm-rel' }).range(line.from))
      if (!onLine(k)) out.push(Decoration.replace({ widget: new RelIcon(kind) }).range(line.from, line.to))
    } else if (l.trim() === '---' && k < tail) {
      out.push(Decoration.line({ class: 'cm-hr' }).range(line.from))
      if (!onLine(k)) out.push(Decoration.replace({ widget: new Rule() }).range(line.from, line.to))
    } else if (MARK.test(l)) {
      out.push(Decoration.line({ class: 'cm-mark' }).range(line.from))
      if (!onLine(k)) out.push(Decoration.replace({}).range(line.from, line.from + l.indexOf(l.trim().slice(3).trim())))
    } else if (k >= tail || (n.head[1] > 0 && k >= n.head[0] && k < n.head[1])) {
      out.push(Decoration.line({ class: 'cm-rel' }).range(line.from))
    }
    // リンク: カーソルが中にない間は、文字だけ見せる
    for (const m of l.matchAll(LINK)) {
      const a = line.from + m.index!, b = a + m[0].length
      const target = m[2] + (m[3] ? '#' + m[3] : '')
      const t0 = a + 1, t1 = t0 + m[1].length
      if (sel.from <= b && sel.to >= a) {
        out.push(Decoration.mark({ class: 'cm-link-raw' }).range(a, b))
        continue
      }
      out.push(Decoration.replace({}).range(a, t0))
      if (t1 > t0) out.push(Decoration.mark({ class: 'cm-link', attributes: { 'data-link': target } }).range(t0, t1))
      out.push(Decoration.replace({}).range(t1, b))
    }
    // 画像 <img src="..." width="50%">（1行だけのとき）
    const im = l.trim().match(/^<img\s[^>]*src="([^"]+)"[^>]*?(?:width="([^"]+)")?[^>]*>$/)
    if (im && !onLine(k)) out.push(Decoration.replace({ widget: new Img(im[1], im[2] ?? '') }).range(line.from, line.to))
  }
  return Decoration.set(out, true)
}

const deco = StateField.define<DecorationSet>({
  create: s => build(s),
  update: (v, tr) => (tr.docChanged || tr.selection ? build(tr.state) : v),
  provide: f => EditorView.decorations.from(f),
})

// ---- 保存: 書いている間はそのまま書く。手を止めたら Vim 本体で整える ----
let rawTimer = 0, tidyTimer = 0, dirty = false, tidying = false
function status(s: string) { document.getElementById('status')!.textContent = s }

function changed() {
  dirty = true
  status(T.saving)
  clearTimeout(rawTimer); clearTimeout(tidyTimer)
  const id = cur
  rawTimer = window.setTimeout(async () => { await api.writeRaw(id, view.state.doc.toString()); status(T.saved) }, 500)
  tidyTimer = window.setTimeout(() => tidy(), 2500)
}

async function tidy() {
  if (!dirty || tidying || !cur) return
  tidying = true
  clearTimeout(rawTimer); clearTimeout(tidyTimer)
  const id = cur, sent = view.state.doc.toString()
  status(T.tidying)
  try {
    await api.tidy(id, sent)
    dirty = false
    const now = await api.read(id)
    // 整えている間に書き足していなければ、整えた結果に入れ替える（カーソルの行と桁は保つ）
    if (now !== null && cur === id && view.state.doc.toString() === sent && now !== sent) replaceKeep(now)
    else if (view.state.doc.toString() !== sent) changed()
    status(T.saved)
  } catch {
    status(T.error)
  } finally { tidying = false }
}

/** 整えた結果に入れ替える。変わった所だけを入れ替えるので、カーソルと画面の位置は動かない */
function replaceKeep(text: string) {
  const old = view.state.doc.toString()
  let a = 0
  while (a < old.length && a < text.length && old[a] === text[a]) a++
  let b = 0
  while (b < old.length - a && b < text.length - a && old[old.length - 1 - b] === text[text.length - 1 - b]) b++
  const top = view.scrollDOM.scrollTop
  view.dispatch({ changes: { from: a, to: old.length - b, insert: text.slice(a, text.length - b) },
    annotations: [remote.of(true), Transaction.addToHistory.of(false)] })
  view.scrollDOM.scrollTop = top
}

async function flush() {
  if (dirty && cur) await tidy()
}

// ---- 開く・戻る ----
function setDoc(id: string, text: string, pos: number, top?: number) {
  cur = id
  view.setState(EditorState.create({ doc: text, extensions: exts(), selection: { anchor: Math.min(pos, text.length) } }))
  requestAnimationFrame(() => {
    if (top !== undefined) view.scrollDOM.scrollTop = top
    else view.dispatch({ effects: EditorView.scrollIntoView(view.state.selection.main.head, { y: 'center' }) })
    view.focus()
  })
  dirty = false
  status(T.saved)
}

const here = (): Place => ({ id: cur, pos: view.state.selection.main.head, top: view.scrollDOM.scrollTop })

/** # のあと（印の名前・ブロックの最初の文）の行の位置。無ければ本文の初め */
function findAnchor(text: string, a: string): number {
  const n = new Note(cur, text)
  const lines = text.split('\n')
  const off = (k: number) => lines.slice(0, k).reduce((s, l) => s + l.length + 1, 0)
  if (a) {
    const key = anchorKey(a)
    const b = n.blocks().find(b => blockKey(b) === key)
    if (b) return off(b.k - 1)
    const k = lines.findIndex(l => { const m = l.match(MARK); return !!m && anchorKey(markLabel(m[1])) === key })
    if (k >= 0) return off(k)
  }
  return off(n.bodyRange()[0])
}

async function go(target: string, push = true) {
  const [id, a = ''] = target.split('#')
  if (id === cur) {
    if (push) { back.push(here()); fwd.length = 0 }
    const p = findAnchor(view.state.doc.toString(), decodeURIComponent(a))
    view.dispatch({ selection: { anchor: p }, effects: EditorView.scrollIntoView(p, { y: 'start' }) })
    return
  }
  await flush()
  const text = await api.read(id)
  if (text === null) return
  if (push && cur) { back.push(here()); fwd.length = 0 }
  cur = id
  setDoc(id, text, findAnchor(text, decodeURIComponent(a)))
}

async function walk(from: Place[], to: Place[], empty: string) {
  const p = from.pop()
  if (!p) { status(empty); return }
  to.push(here())
  await flush()
  if (p.id !== cur) {
    const text = await api.read(p.id)
    if (text === null) return walk(from, to, empty)
    setDoc(p.id, text, p.pos, p.top)
  } else {
    view.dispatch({ selection: { anchor: Math.min(p.pos, view.state.doc.length) } })
    view.scrollDOM.scrollTop = p.top
  }
}

/** 日記: 本文の最後（区切りのあと・生成領域の手前）から書く。Index など: 本文の初め */
async function openResult(r: { id: string }, atEnd: boolean) {
  const text = await api.read(r.id)
  if (text === null) return
  if (cur && r.id !== cur) { back.push(here()); fwd.length = 0 }
  const lines = text.split('\n')
  if (!atEnd) { setDoc(r.id, text, findAnchor(text, '')); return }
  // Vim の gj と同じ: 本文との間に空行を1つ空けた新しい行から書く（書くまでは保存しない）
  const t = tailStart(lines)
  let k = t
  while (k > 0 && /^\s*$/.test(lines[k - 1])) k--
  const head = lines.slice(0, k), rest = lines.slice(t)
  const nw = head.length && head[head.length - 1] === '---' ? [''] : ['', '']
  const shown = head.concat(nw, rest.length ? [''].concat(rest) : []).join('\n')
  setDoc(r.id, text, findAnchor(text, ''))
  const pos = head.concat(nw).join('\n').length
  view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: shown }, selection: { anchor: pos },
    annotations: [remote.of(true), Transaction.addToHistory.of(false)], scrollIntoView: true })
}

async function diary() { await flush(); await openResult(await api.diary(), true) }
async function index() { await flush(); await openResult(await api.index(), false) }

// ---- 区切る（Vim の Ctrl+L / Ctrl+J と同じ） ----
function divider(v: EditorView) {
  const s = v.state, line = s.doc.lineAt(s.selection.main.head)
  const blank = (t: string) => /^\s*$/.test(t)
  const nw = (blank(line.text) ? [] : ['']).concat(['---'])
  const last = line.number === s.doc.lines
  if (last || !blank(s.doc.line(line.number + 1).text)) nw.push('')
  const ins = '\n' + nw.join('\n')
  const curLine = line.number + nw.length + (nw[nw.length - 1] === '---' ? 1 : 0)
  v.dispatch({ changes: { from: line.to, insert: ins } })
  const target = v.state.doc.line(Math.min(curLine, v.state.doc.lines))
  v.dispatch({ selection: { anchor: target.from }, scrollIntoView: true })
  return true
}

function dividerEnd(v: EditorView) {
  const lines = v.state.doc.toString().split('\n')
  const t = tailStart(lines)
  const d = t >= lines.length ? -1 : t
  const end = d < 0 ? lines.length : d
  let last = end
  while (last > 1 && /^\s*$/.test(lines[last - 1])) last--
  const nw = (lines[last - 1] === '---' ? [''] : ['', '---', '']).concat([''])
  const keep = lines.slice(0, last), rest = lines.slice(end)
  const text = keep.concat(nw, d < 0 ? [] : [''], rest).join('\n')
  const pos = keep.concat(nw.slice(0, -1)).join('\n').length + 1
  v.dispatch({ changes: { from: 0, to: v.state.doc.length, insert: text }, selection: { anchor: pos }, scrollIntoView: true })
  return true
}

// ---- 名前（Vim の ga。名前の無いブロックだけ。変えるのは名前の行をそのまま直す） ----
function defaultName(line: string) {
  let t = line.replace(LINK, (_m, s) => s).replace(/[\][#*`|]/g, '').trim().replace(/^(?:[-+>]|\d+\.)\s+/, '')
  const m = t.match(/^.*?[。．！？!?]/)
  t = m ? m[0].replace(/[。．]$/, '') : t
  return t.trim()
}

function nameBlock() {
  const text = view.state.doc.toString(), lines = text.split('\n')
  const n = new Note(cur, text)
  const ln = view.state.doc.lineAt(view.state.selection.main.head).number - 1
  const b = n.blocks().find(b => b.lo <= ln && ln < Math.max(b.hi, b.lo + 1)) ?? n.blocks().find(b => ln < b.hi)
  if (!b) return
  if (b.name) { status(T.hasName); return }
  const first = b.lines[0], rep = repText(b)
  ask(T.askName, defaultName(rep), name => {
    name = name.trim() || defaultName(rep)
    if (!name) return
    const have = lines.map(l => l.match(MARK)).filter(Boolean).map(m => anchorKey(markLabel(m![1])))
    let nm = name
    for (let i = 2; have.includes(anchorKey(nm)); i++) nm = `${name} ${i}`
    const k = first[0] - 1
    const nw = (k > 0 && !/^\s*$/.test(lines[k - 1]) ? [''] : []).concat(['### ' + nm, ''])
    const at = view.state.doc.line(k + 1).from
    view.dispatch({ changes: { from: at, insert: nw.join('\n') + '\n' } })
    view.focus()
  })
}

// 下の行の入力欄（別の窓は出さない）
function ask(label: string, init: string, done: (v: string) => void) {
  const bar = document.getElementById('ask')!, inp = bar.querySelector('input')!
  bar.querySelector('label')!.textContent = label + '  ' + T.cancel
  inp.value = ''
  inp.placeholder = init
  bar.hidden = false
  inp.focus()
  const end = (ok: boolean) => { bar.hidden = true; inp.onkeydown = null; if (ok) done(inp.value); else view.focus() }
  inp.onkeydown = e => {
    if (e.isComposing) return
    if (e.key === 'Enter') { e.preventDefault(); end(true) }
    if (e.key === 'Escape') { e.preventDefault(); end(false) }
  }
}

// ---- 探す・リンク・分類（Vim の gs / gl / gc と同じ一覧。画面いっぱいに出し、下に短いキーのバー） ----
type Act = 'go' | 'link' | 'group'
interface Finder {
  act: Act; v: BrowseView; i: number; sel: [string, string, number][]
  mode: 'list' | 'name' | 'groups'; naming?: BrowseRow; move: boolean; groups?: BrowseView; gi: number; timer: number
}
let F: Finder | null = null
const fEl = () => document.getElementById('finder')!
const fInput = () => fEl().querySelector('input')!

/** カーソルの行（ファイルの行。1 から） */
const curLine = () => view.state.doc.lineAt(view.state.selection.main.head).number

async function finder(act: Act) {
  await flush()
  if (!cur) return
  const v = await api.browseStart(act, cur, curLine())
  F = { act, v, i: 0, sel: [], mode: 'list', move: false, gi: 0, timer: 0 }
  // カーソルのあるブロックを選んでおく（Vim と同じ）
  const ln = curLine()
  let best = -1
  v.rows.forEach((r, j) => { if (r.kind === 'block' && r.id === cur && r.k <= ln) best = j })
  F.i = Math.max(0, best)
  fEl().hidden = false
  fInput().value = ''
  fInput().focus()
  draw()
}

function closeFinder() {
  F = null
  fEl().hidden = true
  view.focus()
}

function keysBar(): string {
  if (!F) return ''
  const k = (a: string, b: string) => `<b>${a}</b> ${b}`
  if (F.mode === 'name') return [k('Enter', T.fDecide), k('Esc', T.fStop)].join('　')
  if (F.mode === 'groups') return `<b>C+(</b> ${k('X', T.fMove)} <b>)</b>　` + [k('→', T.fInto), k('←', T.fUp)].join('　')
  const ctrl = [k('O', T.fInner)].concat(F.act === 'group' ? [k('A', T.fPick)] : [])
  return `<b>C+(</b> ${ctrl.join('　')} <b>)</b>　` + [k('Tab', T.fScope)].concat(F.act === 'group' ? [k('S-Tab', T.fUnc)] : []).join('　')
}

function draw() {
  if (!F) return
  const list = fEl().querySelector('.flist')!, pv = fEl().querySelector('.fpreview') as HTMLElement
  const rowsOf = F.mode === 'groups' ? F.groups!.rows : F.mode === 'name' ? [F.naming!] : F.v.rows
  const at = F.mode === 'groups' ? F.gi : F.mode === 'name' ? 0 : F.i
  list.innerHTML = ''
  rowsOf.forEach((r, j) => {
    const d = document.createElement('div')
    d.className = 'frow' + (j === at ? ' on' : '') + (r.kind === 'group' || r.kind === 'new' ? ' fgroup' : '')
    const picked = F!.sel.some(x => x[1] === r.id && x[2] === r.k)
    d.textContent = (picked ? '● ' : '') + r.text
    d.onclick = () => { if (F!.mode === 'groups') F!.gi = j; else F!.i = j; enter() }
    list.appendChild(d)
  })
  list.querySelector('.on')?.scrollIntoView({ block: 'nearest' })
  const prompt = F.mode === 'name' ? T.fName : F.mode === 'groups'
    ? (F.groups!.prompt || T.classify) + (F.move ? ' ｜ ' + T.fMoving : '') : F.v.prompt + (F.sel.length ? ` ｜ ${T.fPicked} ${F.sel.length}` : '')
  fEl().querySelector('.fprompt')!.textContent = prompt.replace(/>\s*$/, '') + ' >'
  fEl().querySelector('.fkeys')!.innerHTML = keysBar()
  const r = rowsOf[at]
  pv.textContent = ''
  if (r && r.kind !== 'group' && r.kind !== 'new') void preview(r, pv)
}

async function preview(r: BrowseRow, pv: HTMLElement) {
  const text = await api.read(r.id)
  if (text === null || !F) return
  const lines = text.split('\n')
  const k = Math.max(0, r.k - 1)
  pv.innerHTML = ''
  const y = new Note(r.id, text).ylen   // YAML は見せない
  lines.forEach((l, j) => {
    if (j < y) return
    const d = document.createElement('div')
    d.textContent = l || ' '
    if (j === k) d.className = 'fhere'
    pv.appendChild(d)
  })
  pv.querySelector('.fhere')?.scrollIntoView({ block: 'center' })
}

async function refresh(p: Promise<BrowseView>) {
  if (!F) return
  F.v = await p
  F.i = Math.min(F.i, Math.max(0, F.v.rows.length - 1))
  draw()
}

async function linkFor(r: BrowseRow, name: string): Promise<string> {
  if (r.kind === 'block') return `[${markLabel(name).replace(/[[\]]/g, '')}](${r.id}.md#${anchor(name)})`
  const text = (await api.read(r.id)) ?? ''
  return `[${new Note(r.id, text).title}](${r.id}.md)`
}

/** 今のノートのカーソルの行の下に、行を足す */
function insertBelow(texts: string[]) {
  const line = view.state.doc.lineAt(view.state.selection.main.head)
  const ins = '\n' + texts.join('\n')
  view.dispatch({ changes: { from: line.to, insert: ins }, selection: { anchor: line.to + ins.length }, scrollIntoView: true })
}

/** 外（Vim 本体）で今のノートが変わったら読み直す */
async function reloadCur() {
  const now = await api.read(cur)
  if (now !== null && now !== view.state.doc.toString()) replaceKeep(now)
}

async function named(r: BrowseRow): Promise<string> {
  const text = await api.read(r.id)
  const b = text === null ? undefined : new Note(r.id, text).blocks().find(b => b.k === r.k)
  return b?.name ?? ''
}

async function enter() {
  if (!F) return
  if (F.mode === 'name') {
    const r = F.naming!, inp = fInput()
    const first = r.text.split('\n')[0]
    const want = inp.value.trim() || defaultName(first)
    if (!want) return
    const res = await api.putMark(r.id, r.k, want)
    const name = String(res.result || want)
    if (r.id === cur) await reloadCur()
    F.mode = 'list'
    inp.value = ''
    return chosen({ ...r }, name)
  }
  if (F.mode === 'groups') {
    const g = F.groups!.rows[F.gi]
    if (!g) return
    let gid = g.id
    if (g.kind === 'new') {
      const title = fInput().value.trim()
      if (!title) return
      gid = (await api.newGroup(title, g.id)).id
      const res = await api.read(gid)
      if (res === null) return
    }
    const items = F.sel.length ? F.sel : []
    await api.intoGroup(gid, items, F.move)
    await reloadCur()
    status(T.fDone)
    closeFinder()
    return
  }
  const r = F.v.rows[F.i]
  if (!r) return
  if (r.kind === 'group' && F.act === 'group') return refresh(api.browseInto(r.id))
  if (F.act === 'group' && F.sel.length) return openGroups()
  if (r.kind === 'block' && F.act !== 'go' && !(await named(r))) {
    F.mode = 'name'; F.naming = r
    fInput().value = ''
    fInput().placeholder = defaultName(r.text.split('\n')[0])
    draw()
    return
  }
  return chosen(r, r.kind === 'block' ? await named(r) : '')
}

async function chosen(r: BrowseRow, name: string) {
  if (!F) return
  if (F.act === 'go') {
    closeFinder()
    await go(r.id)
    if (r.kind === 'block') {
      const p = view.state.doc.line(Math.min(r.k, view.state.doc.lines)).from
      view.dispatch({ selection: { anchor: p }, effects: EditorView.scrollIntoView(p, { y: 'center' }) })
    }
    return
  }
  if (F.act === 'link') {
    closeFinder()
    insertBelow([await linkFor(r, name)])
    return
  }
  // 分類: これをグループに入れる
  F.sel = [[r.kind, r.id, r.k]]
  return openGroups()
}

async function openGroups() {
  if (!F) return
  F.groups = await api.groupsStart()
  F.mode = 'groups'; F.gi = 0
  fInput().value = ''
  fInput().placeholder = ''
  draw()
}

function finderKey(e: KeyboardEvent) {
  if (!F || e.isComposing) return
  const rowsLen = F.mode === 'groups' ? F.groups!.rows.length : F.v.rows.length
  const move = (d: number) => {
    if (F!.mode === 'groups') F!.gi = Math.max(0, Math.min(rowsLen - 1, F!.gi + d))
    else if (F!.mode === 'list') F!.i = Math.max(0, Math.min(rowsLen - 1, F!.i + d))
    draw()
  }
  const k = e.key, c = e.ctrlKey && !e.altKey
  let done = true
  if (k === 'Escape') {
    if (F.mode === 'list') closeFinder()
    else { F.mode = 'list'; fInput().value = ''; fInput().placeholder = ''; draw() }
  } else if (k === 'Enter') void enter()
  else if (k === 'ArrowDown' || (c && k === 'n')) move(1)
  else if (k === 'ArrowUp' || (c && k === 'p')) move(-1)
  else if (F.mode === 'list' && k === 'Tab' && !e.shiftKey) void refresh(api.browseAct('scope'))
  else if (F.mode === 'list' && k === 'Tab' && e.shiftKey && F.act === 'group') void refresh(api.browseAct('unc'))
  else if (F.mode === 'list' && c && k.toLowerCase() === 'o') void refresh(api.browseAct('inner'))
  else if (F.mode === 'list' && c && k.toLowerCase() === 'a' && F.act === 'group') {
    const r = F.v.rows[F.i]
    if (r && (r.kind === 'block' || r.kind === 'note')) {
      const j = F.sel.findIndex(x => x[1] === r.id && x[2] === r.k)
      if (j >= 0) F.sel.splice(j, 1); else F.sel.push([r.kind, r.id, r.k])
      move(1)
    }
  } else if (F.mode === 'list' && k === 'ArrowRight' && fInput().value === '' && F.v.rows[F.i]?.kind === 'group') void refresh(api.browseInto(F.v.rows[F.i].id))
  else if (F.mode === 'list' && k === 'ArrowLeft' && fInput().value === '') void refresh(api.browseInto(null))
  else if (F.mode === 'groups' && k === 'ArrowRight' && fInput().value === '' && F.groups!.rows[F.gi]?.kind === 'group') void api.groupsMove(F.groups!.rows[F.gi].id).then(v => { F!.groups = v; F!.gi = 0; draw() })
  else if (F.mode === 'groups' && k === 'ArrowLeft' && fInput().value === '') void api.groupsMove(null).then(v => { F!.groups = v; F!.gi = 0; draw() })
  else if (F.mode === 'groups' && c && k.toLowerCase() === 'x') { F.move = !F.move; draw() }
  else done = false
  if (done) { e.preventDefault(); e.stopPropagation() }
}

function finderInput() {
  if (!F || F.mode === 'name') return
  clearTimeout(F.timer)
  F.timer = window.setTimeout(async () => {
    if (!F) return
    const q = fInput().value
    if (F.mode === 'groups') { F.groups = await api.browseQuery(q, 'g'); F.gi = 0; draw() }
    else { F.v = await api.browseQuery(q); F.i = 0; draw() }
  }, 80)
}

// ---- 新しいノート（Vim の gn）・添付 ----
function newNote() {
  ask(T.askTitle, '', async title => {
    title = title.trim()
    if (!title || !cur) { view.focus(); return }
    await flush()
    const r = await api.newChild(title, cur)
    const id = String(r.result || '')
    if (!/^\d{14}$/.test(id)) { status(T.error); return }
    insertBelow([`[${title}](${id}.md)`])
    await flush()
    await go(id)
  })
}

async function attach() {
  const line = await api.attach()
  if (line) { insertBelow([line]); view.focus() }
}

// ---- Ctrl+G ○（Vim の g○） ----
const G: Record<string, [keyof typeof T, () => void]> = {
  j: ['diary', diary], i: ['index', index], a: ['name', nameBlock],
  Backspace: ['back', () => walk(back, fwd, T.noBack)], '.': ['forward', () => walk(fwd, back, T.noForward)],
  s: ['search', () => finder('go')], l: ['link', () => finder('link')], c: ['classify', () => finder('group')],
  n: ['newNote', newNote], f: ['attach', attach],
}
let gWait = false
function gMenu(on: boolean) {
  gWait = on
  const m = document.getElementById('gmenu')!
  m.hidden = !on
  if (on) m.innerHTML = `<b>${T.gMenu}</b>` + Object.entries(G).map(([k, [t]]) => `<div><kbd>${k === 'Backspace' ? '⌫' : k}</kbd> ${T[t]}</div>`).join('')
}
window.addEventListener('keydown', e => {
  if (F) { finderKey(e); return }
  if (gWait) {
    if (['Control', 'Shift'].includes(e.key)) return
    e.preventDefault(); e.stopPropagation()
    gMenu(false)
    G[e.key]?.[1]()
    return
  }
  if (e.ctrlKey && !e.altKey && e.key.toLowerCase() === 'g') { e.preventDefault(); e.stopPropagation(); gMenu(true) }
}, true)
// マウスの戻る・進むボタン
window.addEventListener('mouseup', e => {
  if (e.button === 3) { e.preventDefault(); walk(back, fwd, T.noBack) }
  if (e.button === 4) { e.preventDefault(); walk(fwd, back, T.noForward) }
})

function exts() {
  return [
    history(),
    keymap.of([
      { key: 'Ctrl-l', run: divider, preventDefault: true },
      { key: 'Ctrl-j', run: dividerEnd, preventDefault: true },
      ...defaultKeymap, ...historyKeymap,
    ]),
    deco,
    EditorView.lineWrapping,
    EditorView.updateListener.of(u => {
      if (u.docChanged && !u.transactions.some(t => t.annotation(remote))) changed()
    }),
    EditorView.domEventHandlers({
      mousedown(e) {
        const a = (e.target as HTMLElement).closest('.cm-link') as HTMLElement | null
        if (a && !e.shiftKey && e.button === 0) { e.preventDefault(); go(a.dataset.link!); return true }
        return false
      },
      blur() { flush() },
    }),
  ]
}

const view = new EditorView({ parent: document.getElementById('editor')!, state: EditorState.create({ doc: '', extensions: exts() }) })

// ツールバー（ボタンはキーと同じ動き）
const tools: [string, string, () => void][] = [
  ['back', '←', () => walk(back, fwd, T.noBack)], ['forward', '→', () => walk(fwd, back, T.noForward)],
  ['diary', '📅', diary], ['index', '▤', index], ['search', '🔍', () => finder('go')],
  ['split', '―', () => { divider(view); view.focus() }], ['name', '✎', nameBlock], ['link', '🔗', () => finder('link')],
  ['classify', '▣+', () => finder('group')], ['newNote', '＋', newNote], ['attach', '📎', attach],
]

// 試験用: 今のノートと中身
;(window as unknown as Record<string, unknown>).__tn = () => ({ cur, doc: view.state.doc.toString(), head: view.state.selection.main.head, finder: F ? { mode: F.mode, rows: (F.mode === 'groups' ? F.groups!.rows : F.v.rows).length, prompt: F.v.prompt } : null })

async function main() {
  setLang(await api.locale())
  vault = await api.vault()
  const bar = document.getElementById('tools')!
  for (const [k, icon, fn] of tools) {
    const b = document.createElement('button')
    b.textContent = icon
    b.title = (T as unknown as Record<string, string>)[k]
    b.dataset.tool = k
    b.onclick = () => fn()
    bar.appendChild(b)
  }
  fInput().addEventListener('input', finderInput)
  window.addEventListener('beforeunload', () => { if (dirty && cur) api.writeRaw(cur, view.state.doc.toString()) })
  await diary()
}
main()
