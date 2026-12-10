'use strict';
const { app, BrowserWindow, ipcMain, shell, Menu } = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');
const core = require('./core');
const groupTree = require('./group-tree');

const configDir = process.env.THE_NOTE_CONFIG || path.join(process.env.XDG_CONFIG_HOME || path.join(os.homedir(), '.config'), 'the-note');
const vault = process.env.THE_NOTE_VAULT || core.defaultVault(os.homedir(), configDir);
fs.mkdirSync(vault, { recursive: true });
core.ensureIndex(vault);

// 二重に開かない（もう開いていれば、その窓を前に出す）
if (!process.env.THE_NOTE_E2E && !app.requestSingleInstanceLock()) { app.quit(); process.exit(0); }
let win;
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
function createWindow() {
  win = new BrowserWindow({
    width: 1100, height: 720, title: 'the-note', show: !process.env.THE_NOTE_E2E, backgroundColor: '#ffffff',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false },
  });
  Menu.setApplicationMenu(null);
  win.loadFile(path.join(__dirname, 'index.html'));
  if (process.env.THE_NOTE_E2E) {
    // 試験: 窓は表に出さず、スクリプトで操作して結果を出して終わる
    win.webContents.once('did-finish-load', async () => {
      let code = 1;
      try { const r = await require(process.env.THE_NOTE_E2E)(win, vault); console.log(r); code = r === 'ok' ? 0 : 1; } catch (e) { console.log('error: ' + e.message); }
      app.exit(code);
    });
  }
  win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
}

// CUI（Vim）など、ほかから vault が変わったら画面に知らせる
let timer = null;
function watch() {
  try {
    fs.watch(vault, { persistent: false }, (ev, f) => {
      if (f && !f.endsWith('.md')) return;
      clearTimeout(timer);
      timer = setTimeout(() => { if (win && !win.isDestroyed()) win.webContents.send('changed'); }, 150);
    });
  } catch (e) { /* 監視できない環境では、手で更新 */ }
}

const wrap = (fn) => async (_e, ...a) => { try { return { ok: true, value: fn(...a) }; } catch (e) { return { ok: false, error: e.message }; } };
ipcMain.handle('vault', wrap(() => vault));
ipcMain.handle('list', wrap(() => core.listAll(vault)));
ipcMain.handle('read', wrap((id) => core.readNote(vault, id)));
ipcMain.handle('save', wrap((id, d) => core.saveNote(vault, id, d)));
ipcMain.handle('create', wrap((d) => core.createNote(vault, d)));
ipcMain.handle('parents', wrap((id, ps) => core.setParents(vault, id, ps)));
ipcMain.handle('search', wrap((q) => core.search(vault, q)));
ipcMain.handle('markToGroup', wrap((id, mark, groups) => { groups.forEach((g) => core.markToGroup(vault, id, mark, g)); }));
ipcMain.handle('mergeGroups', wrap((ids, target) => core.mergeGroups(vault, ids, target)));
ipcMain.handle('dissolveGroups', wrap((ids) => core.dissolveGroups(vault, ids)));
ipcMain.handle('addParents', wrap((ids, target, move) => core.addParents(vault, ids, target, move)));
ipcMain.handle('renameNote', wrap((id, t) => core.renameNote(vault, id, t)));
ipcMain.handle('makeGroup', wrap((d) => core.makeGroup(vault, d)));
ipcMain.handle('targets', wrap((q, cur) => core.searchTargets(vault, q, cur)));
ipcMain.handle('linkFor', wrap((item) => core.linkFor(item)));
ipcMain.handle('groupTreeDump', wrap(() => groupTree.dump(vault)));
ipcMain.handle('groupTreeApply', wrap((base, text, yes) => groupTree.apply(vault, base, text, yes)));
ipcMain.handle('today', wrap(() => core.today(vault)));

app.whenReady().then(() => { createWindow(); watch(); });
app.on('window-all-closed', () => app.quit());
