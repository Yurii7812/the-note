// the-note GUI の本体（Electron のメインプロセス）。ノートのフォルダは Vim 版と同じ。
import { app, BrowserWindow, ipcMain } from 'electron'
import { existsSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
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
