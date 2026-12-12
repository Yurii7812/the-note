import { contextBridge, ipcRenderer } from 'electron'

export interface BrowseRow { kind: string; id: string; k: number; text: string }
export interface BrowseView { rows: BrowseRow[]; prompt: string; state: Record<string, unknown> }

const api = {
  vault: () => ipcRenderer.invoke('vault') as Promise<string>,
  read: (id: string) => ipcRenderer.invoke('read', id) as Promise<string | null>,
  writeRaw: (id: string, text: string) => ipcRenderer.invoke('writeRaw', id, text) as Promise<boolean>,
  tidy: (id: string, text: string) => ipcRenderer.invoke('tidy', id, text) as Promise<{ id: string } | null>,
  diary: () => ipcRenderer.invoke('diary') as Promise<{ id: string }>,
  index: () => ipcRenderer.invoke('index') as Promise<{ id: string }>,
  list: () => ipcRenderer.invoke('list') as Promise<{ id: string; text: string; mtime: number }[]>,
  locale: () => ipcRenderer.invoke('locale') as Promise<string>,
  browseStart: (act: string, self: string, line: number, q = '') => ipcRenderer.invoke('browseStart', act, self, line, q) as Promise<BrowseView>,
  browseQuery: (q: string, w: 'b' | 'g' = 'b') => ipcRenderer.invoke('browseQuery', q, w) as Promise<BrowseView>,
  browseAct: (a: string) => ipcRenderer.invoke('browseAct', a) as Promise<BrowseView>,
  browseInto: (g: string | null) => ipcRenderer.invoke('browseInto', g) as Promise<BrowseView>,
  groupsStart: () => ipcRenderer.invoke('groupsStart') as Promise<BrowseView>,
  groupsMove: (into: string | null) => ipcRenderer.invoke('groupsMove', into) as Promise<BrowseView>,
  putMark: (id: string, k: number, name: string) => ipcRenderer.invoke('putMark', id, k, name) as Promise<{ id: string; result?: unknown }>,
  intoGroup: (g: string, items: [string, string, number][], move: boolean) => ipcRenderer.invoke('intoGroup', g, items, move) as Promise<{ id: string; result?: unknown }>,
  newGroup: (title: string, parent: string) => ipcRenderer.invoke('newGroup', title, parent) as Promise<{ id: string }>,
  newChild: (title: string, parent: string) => ipcRenderer.invoke('newChild', title, parent) as Promise<{ id: string; result?: unknown }>,
  attach: () => ipcRenderer.invoke('attach') as Promise<string | null>,
}
contextBridge.exposeInMainWorld('theNote', api)
export type Api = typeof api
