'use strict';
const $ = (id) => document.getElementById(id);
let all = [];            // 全ノート（題・所属）
let cur = null;          // 開いているノート {id, title, ...}
let dirty = false;
let mtime = 0;
let timer = null;
let query = '';
const open = new Set(['index']);

const byId = () => new Map(all.map((n) => [n.id, n]));
const newest = (a, b) => (a.id < b.id ? 1 : -1);
const esc = (s) => String(s).replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));

function kids(id) { return all.filter((n) => n.parents.includes(id)); }

function renderTree() {
  const el = $('tree');
  if (query) return;
  const out = [];
  const walk = (id, depth, path) => {
    const list = kids(id).sort((a, b) => (a.isGroup === b.isGroup ? newest(a, b) : a.isGroup ? -1 : 1));
    for (const n of list) {
      if (path.has(n.id)) continue;
      const has = kids(n.id).length > 0;
      const isOpen = open.has(n.id);
      out.push(`<div class="row ${n.isGroup ? 'group' : ''} ${cur && cur.id === n.id ? 'sel' : ''}" data-id="${n.id}" style="padding-left:${8 + depth * 16}px">` +
        `<span class="tw" data-tw="${n.id}">${has ? (isOpen ? '▾' : '▸') : ''}</span>${esc(n.title)}</div>`);
      if (has && isOpen) walk(n.id, depth + 1, new Set([...path, n.id]));
    }
  };
  walk('index', 0, new Set(['index']));
  const lone = all.filter((n) => n.id !== 'index' && !n.parents.length).sort(newest);
  if (lone.length) {
    out.push('<div class="sub">所属なし</div>');
    lone.forEach((n) => out.push(`<div class="row ${cur && cur.id === n.id ? 'sel' : ''}" data-id="${n.id}">${esc(n.title)}</div>`));
  }
  el.innerHTML = out.join('') || '<div class="sub">まだノートがありません。「今日の日記」を押してみてください</div>';
}

async function renderSearch() {
  const el = $('tree');
  const res = await window.tn.search(query);
  if (!res.length) { el.innerHTML = '<div class="sub">見つかりません</div>'; return; }
  el.innerHTML = res.map((r) => `<div class="row ${r.isGroup ? 'group' : ''}" data-id="${r.id}">${esc(r.title)}</div>` +
    r.hits.map((h) => `<div class="hit" data-id="${r.id}" data-line="${h.line}">${esc(h.text)}</div>`).join('')).join('');
}

function renderParents() {
  const el = $('parents');
  const m = byId();
  const have = new Set(cur.parents.map((p) => p.id));
  const opts = all.filter((n) => n.isGroup && n.id !== cur.id && !have.has(n.id)).sort((a, b) => a.title.localeCompare(b.title, 'ja'));
  el.innerHTML = '<span>所属:</span>' + cur.parents.map((p) => `<span class="chip" data-go="${p.id}">${esc(p.title)}<span class="x" data-rm="${p.id}" title="外す">×</span></span>`).join('') +
    `<select id="addp"><option value="">＋ グループに入れる</option>${opts.map((n) => `<option value="${n.id}">${esc(n.title)}</option>`).join('')}</select>`;
  void m;
}

function renderRel() {
  const part = (label, list) => (list.length ? `<span class="lab">${label}</span>` + list.map((x) => `<a data-go="${x.id}">${esc(x.title)}</a>`).join('') : '');
  $('rel').innerHTML = part('この下:', cur.children) + part('リンク:', cur.links);
  $('rel').style.display = cur.children.length + cur.links.length ? '' : 'none';
}

async function refreshList() {
  all = await window.tn.list();
  if (query) await renderSearch(); else renderTree();
}

function status(msg) { $('status').textContent = msg; }

async function openNote(id, line) {
  if (dirty) await save();
  try {
    cur = await window.tn.read(id);
  } catch (e) { status(e.message); return; }
  mtime = cur.mtime; dirty = false;
  $('empty').hidden = true; $('note').hidden = false;
  $('title').value = cur.title;
  $('text').value = cur.text;
  renderParents(); renderRel();
  let p = cur.parents[0];
  while (p) { open.add(p.id); const n = byId().get(p.id); p = n && n.parents.length ? { id: n.parents[0] } : null; }
  if (!query) renderTree(); else document.querySelectorAll('.row').forEach((r) => r.classList.toggle('sel', r.dataset.id === id));
  if (line) {
    const ta = $('text');
    const idx = ta.value.split('\n').slice(0, Math.max(0, line - 1)).join('\n').length;
    ta.focus(); ta.setSelectionRange(idx, idx);
  }
  status('');
}

async function save() {
  clearTimeout(timer);
  if (!cur || !dirty) return;
  const id = cur.id;
  const r = await window.tn.save(id, { title: $('title').value, text: $('text').value });
  dirty = false; mtime = r.mtime;
  if (cur && cur.id === id) { cur.title = r.title; status('保存しました'); }
  await refreshList();
  if (cur && cur.id === id) { const n = await window.tn.read(id); cur = n; mtime = n.mtime; renderRel(); }
}

function touch() {
  dirty = true; status('…');
  clearTimeout(timer);
  timer = setTimeout(() => save().catch((e) => status(e.message)), 700);
}

$('title').addEventListener('input', touch);
$('text').addEventListener('input', touch);
window.addEventListener('beforeunload', () => { if (dirty) save(); });

$('tree').addEventListener('click', (e) => {
  const tw = e.target.closest('[data-tw]');
  if (tw) { const id = tw.dataset.tw; if (open.has(id)) open.delete(id); else open.add(id); renderTree(); e.stopPropagation(); return; }
  const r = e.target.closest('[data-id]');
  if (r) openNote(r.dataset.id, Number(r.dataset.line) || 0);
});
$('parents').addEventListener('click', async (e) => {
  const rm = e.target.closest('[data-rm]');
  if (rm) {
    try { await window.tn.parents(cur.id, cur.parents.map((p) => p.id).filter((x) => x !== rm.dataset.rm)); } catch (er) { status(er.message); return; }
    await refreshList(); await openNote(cur.id); return;
  }
  const g = e.target.closest('[data-go]');
  if (g) openNote(g.dataset.go);
});
$('parents').addEventListener('change', async (e) => {
  if (e.target.id !== 'addp' || !e.target.value) return;
  try { await window.tn.parents(cur.id, [...cur.parents.map((p) => p.id), e.target.value]); } catch (er) { status(er.message); renderParents(); return; }
  await refreshList(); await openNote(cur.id);
});
$('rel').addEventListener('click', (e) => { const a = e.target.closest('[data-go]'); if (a) openNote(a.dataset.go); });

$('today').addEventListener('click', async () => {
  const id = await window.tn.today();
  await refreshList(); await openNote(id);
  const ta = $('text'); ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length);
});
$('new').addEventListener('click', async () => {
  if (dirty) await save();
  const parent = cur && cur.isGroup ? [cur.id] : [];
  const id = await window.tn.create({ title: '無題', parents: parent });
  await refreshList(); await openNote(id);
  $('title').focus(); $('title').select();
});
$('q').addEventListener('input', () => {
  query = $('q').value.trim();
  if (query) renderSearch(); else renderTree();
});
$('q').addEventListener('keydown', (e) => { if (e.key === 'Escape') { $('q').value = ''; query = ''; renderTree(); } });
$('title').addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); $('text').focus(); } });
document.addEventListener('keydown', (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key === 'f') { e.preventDefault(); $('q').focus(); $('q').select(); }
  if ((e.ctrlKey || e.metaKey) && e.key === 's') { e.preventDefault(); save(); }
});

// CUI（Vim）など、ほかで直されたとき
window.tn.onChanged(async () => {
  await refreshList();
  if (!cur || dirty) return;
  try {
    const n = await window.tn.read(cur.id);
    if (n.mtime !== mtime) {
      const ta = $('text'); const pos = ta.selectionStart;
      cur = n; mtime = n.mtime;
      $('title').value = n.title; ta.value = n.text; ta.setSelectionRange(pos, pos);
      renderParents(); renderRel();
    }
  } catch (e) { /* 消えた */ }
});

refreshList().then(() => { const first = all.find((n) => n.title === new Date().toISOString().slice(0, 10)); void first; });
