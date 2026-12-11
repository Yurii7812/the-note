import { contextBridge, ipcRenderer } from 'electron'

const api = {
  vault: () => ipcRenderer.invoke('vault') as Promise<string>,
  read: (id: string) => ipcRenderer.invoke('read', id) as Promise<string | null>,
  writeRaw: (id: string, text: string) => ipcRenderer.invoke('writeRaw', id, text) as Promise<boolean>,
  tidy: (id: string, text: string) => ipcRenderer.invoke('tidy', id, text) as Promise<{ id: string } | null>,
  diary: () => ipcRenderer.invoke('diary') as Promise<{ id: string }>,
  index: () => ipcRenderer.invoke('index') as Promise<{ id: string }>,
  list: () => ipcRenderer.invoke('list') as Promise<{ id: string; text: string; mtime: number }[]>,
  locale: () => ipcRenderer.invoke('locale') as Promise<string>,
}
contextBridge.exposeInMainWorld('theNote', api)
export type Api = typeof api
