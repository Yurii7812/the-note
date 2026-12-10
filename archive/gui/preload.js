'use strict';
const { contextBridge, ipcRenderer } = require('electron');
const call = (ch) => async (...a) => {
  const r = await ipcRenderer.invoke(ch, ...a);
  if (!r.ok) throw new Error(r.error);
  return r.value;
};
contextBridge.exposeInMainWorld('tn', {
  vault: call('vault'), list: call('list'), read: call('read'), save: call('save'), create: call('create'),
  parents: call('parents'), markToGroup: call('markToGroup'), mergeGroups: call('mergeGroups'), dissolveGroups: call('dissolveGroups'),
  addParents: call('addParents'), renameNote: call('renameNote'), makeGroup: call('makeGroup'), targets: call('targets'), linkFor: call('linkFor'), search: call('search'), today: call('today'),
  groupTreeDump: call('groupTreeDump'), groupTreeApply: call('groupTreeApply'),
  onChanged: (f) => ipcRenderer.on('changed', () => f()),
});
