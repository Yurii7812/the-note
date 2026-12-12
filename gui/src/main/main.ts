// the-note GUI の本体（Electron のメインプロセス）。ノートのフォルダは Vim 版と同じ。
import { app, BrowserWindow, dialog, ipcMain } from 'electron'
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs'
import { homedir, tmpdir } from 'node:os'
import { basename, extname, join } from 'node:path'
import { execFileSync } from 'node:child_process'
import { Engine } from './engine'

// the-note の置き場（gui/ の親）
const ROOT = process.env.THE_NOTE_ROOT || join(__dirname, '..', '..', '..')

function vaultDir(): string {
  if (process.env.THE_NOTE_VAULT) return process.env.THE_NOTE_VAULT
  try {
    const first = readFileSync(join(homedir(), '.config/the-note/vaults'), 'utf8').split('\n')[0].trim()
    if (first) return first.replace(/^~/, homedir())
  } catch { /* 無ければ既定 */ }
  return join(homedir(), 'notes')
}

const VAULT = vaultDir()
const engine = new Engine(ROOT, VAULT)
const notePath = (id: string) => join(VAULT, id + '.md')
const okId = (id: string) => /^(\d{14}|index)$/.test(id)

ipcMain.handle('vault', () => VAULT)
ipcMain.handle('read', (_e, id: string) => {
  if (!okId(id) || !existsSync(notePath(id))) return null
  return readFileSync(notePath(id), 'utf8')
})
// 書いている間: そのまま書く（整えない）。Vim の挿入モード中の保存と同じ
ipcMain.handle('writeRaw', (_e, id: string, text: string) => {
  if (!okId(id)) return false
  writeFileSync(notePath(id), text)
  return true
})
// 手を止めたとき・ほかへ移るとき: Vim 本体で保存して整える
ipcMain.handle('tidy', (_e, id: string, text: string) => okId(id) ? engine.save(id, text) : null)
ipcMain.handle('diary', () => engine.diary())
ipcMain.handle('index', () => engine.index())
ipcMain.handle('list', () => readdirSync(VAULT).filter(f => /^(\d{14}|index)\.md$/.test(f))
  .map(f => ({ id: f.slice(0, -3), text: readFileSync(join(VAULT, f), 'utf8'), mtime: statSync(join(VAULT, f)).mtimeMs })))
ipcMain.handle('locale', () => process.env.THE_NOTE_LANG || app.getLocale())

// ---- 探す・リンク・分類の一覧: Vim と同じ部品（bin/the-note-browse）で作る。状態は JSON のファイル ----
const TMP = mkdtempSync(join(tmpdir(), 'the-note-gui-browse-'))
const BROWSE = join(ROOT, 'bin', 'the-note-browse')
const py = (...a: string[]) => execFileSync('python3', ['-I', BROWSE, ...a], { encoding: 'utf8', maxBuffer: 64 << 20 })
// eslint-disable-next-line no-control-regex
const plainText = (t: string) => t.replace(/\x1b\[[0-9;]*m/g, '')
type Row = { kind: string; id: string; k: number; text: string }
// 一覧（b）と、分類先のグループ（g）の状態。検索の文字もそれぞれ
const ST = { b: join(TMP, 'st.json'), g: join(TMP, 'st.g') }
const Q = { b: '', g: '' }
type W = keyof typeof ST
function rows(w: W): Row[] {
  return py('list', ST[w], Q[w]).split(w === 'g' ? '\n' : '\0').filter(Boolean).map(r => {
    const [kind, id, k, ...rest] = r.split('\t')
    return { kind, id, k: Number(k), text: plainText(rest.join('\t')) }
  })
}
const readSt = (w: W) => JSON.parse(readFileSync(ST[w], 'utf8'))
const writeSt = (w: W, s: unknown) => writeFileSync(ST[w], JSON.stringify(s))
const view = (w: W) => ({ rows: rows(w), prompt: plainText(py('prompt', ST[w])).trim(), state: readSt(w) })
// act: go（探す）/ link / group。self: 開いているノート。line: カーソルの行（ファイルの行）
ipcMain.handle('browseStart', (_e, act: string, self: string, line: number, q: string) => {
  writeSt('b', { vault: VAULT, special: 'blocks', scope: 'note', mode: 0, gstack: [], unc: false, split: null, focus: null,
    focus_on: true, stack: [], act, self, cur: line })
  Q.b = q || ''
  return view('b')
})
ipcMain.handle('browseQuery', (_e, q: string, w: W = 'b') => { Q[w] = q; return view(w) })
// Tab（範囲）/ inner（Ctrl+O）/ unc
ipcMain.handle('browseAct', (_e, a: string) => { py('act', ST.b, a); return view('b') })
// グループの中へ・外へ
ipcMain.handle('browseInto', (_e, g: string | null) => {
  const s = readSt('b')
  if (g) { s.scope = 'groups'; s.gstack = [...(s.gstack || []), g] } else if (s.gstack?.length) s.gstack.pop()
  writeSt('b', s); Q.b = ''
  return view('b')
})
// 分類先のグループの一覧（Vim の gc の 2 つ目の画面と同じ）
ipcMain.handle('groupsStart', () => {
  py('init', ST.g, VAULT, '*', '0', '0', '0', '', 'groupadd', '0', '', '0')
  Q.g = ''
  return view('g')
})
ipcMain.handle('groupsMove', (_e, into: string | null) => { py('act', ST.g, into ? 'enter' : 'up', into || ''); Q.g = ''; return view('g') })
// 名前を付ける・グループに入れる・新しいノート（Vim 本体の処理を使う）
ipcMain.handle('putMark', (_e, id: string, k: number, name: string) => engine.call('the_note#put_mark_at', id, k, name))
ipcMain.handle('intoGroup', (_e, g: string, items: [string, string, number][], move: boolean) => engine.call('the_note#items_into_group', g, items, move ? 1 : 0))
ipcMain.handle('newGroup', (_e, title: string, parent: string) => engine.call('the_note#create_group', title, parent))
ipcMain.handle('newChild', (_e, title: string, parent: string) => engine.call('the_note#create_child', title, parent))
// 添付: ファイルを選んで attachments/ に写す。本文に入れる行を返す
ipcMain.handle('attach', async () => {
  const r = await dialog.showOpenDialog({ properties: ['openFile'] })
  if (r.canceled || !r.filePaths[0]) return null
  const src = r.filePaths[0], ext = extname(src).toLowerCase()
  const d = join(VAULT, 'attachments')
  mkdirSync(d, { recursive: true })
  const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14)
  let name = stamp + ext, i = 1
  while (existsSync(join(d, name))) name = `${stamp}-${i++}${ext}`
  copyFileSync(src, join(d, name))
  return ['.png', '.jpg', '.jpeg', '.gif', '.webp', '.svg', '.bmp'].includes(ext)
    ? `<img src="attachments/${encodeURIComponent(name)}" width="50%">`
    : `[${basename(src)}](attachments/${encodeURIComponent(name)})`
})

function createWindow() {
  const win = new BrowserWindow({
    width: 1000, height: 800, title: 'the-note', backgroundColor: '#1e1f1c',
    show: !process.env.THE_NOTE_GUI_HIDDEN,
    webPreferences: { preload: join(__dirname, 'preload.cjs'), contextIsolation: true, sandbox: false },
  })
  win.setMenuBarVisibility(false)
  win.loadFile(join(__dirname, '..', 'renderer', 'index.html'))
}

app.whenReady().then(createWindow)
app.on('window-all-closed', () => { engine.stop(); app.quit() })
