'use strict';
const $ = (id) => document.getElementById(id);
let all = [];            // 全ノート（題・所属）
let cur = null;          // 開いているノート
let dirty = false;
let mtime = 0;
let timer = null;
let query = '';
let editing = false;     // グループ編集の画面か
const open = new Set(['index']);

const newest = (a, b) => (a.id < b.id ? 1 : -1);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const kids = (id) => all.filter((n) => n.parents.includes(id));
const title = (id) => { const n = all.find((x) => x.id === id); return n ? (id === 'index' ? 'index' : n.title) : id; };
const status = (m) => { $('status').textContent = m || ''; };

// ---------------------------------------------------------------- 左の木
function renderTree() {
  if (query) return;
  const out = [];
  const row = (n, depth, has, isOpen) => `<div class="row ${n.isGroup ? 'group' : ''} ${cur && cur.id === n.id ? 'sel' : ''}" data-id="${n.id}" style="padding-left:${8 + depth * 16}px">` +
    `<span class="tw" data-tw="${n.id}">${has ? (isOpen ? '▾' : '▸') : ''}</span>${esc(n.id === 'index' ? 'index' : n.title)}</div>`;
  const walk = (id, depth, path) => {
    const list = kids(id).sort((a, b) => (a.isGroup === b.isGroup ? newest(a, b) : a.isGroup ? -1 : 1));
    for (const n of list) {
      if (path.has(n.id)) continue;
      const has = kids(n.id).length > 0;
      const isOpen = open.has(n.id);
      out.push(row(n, depth, has, isOpen));
      if (has && isOpen) walk(n.id, depth + 1, new Set([...path, n.id]));
    }
  };
  const root = all.find((n) => n.id === 'index');
  if (root) {
    out.push(row(root, 0, kids('index').length > 0, open.has('index')));
    if (open.has('index')) walk('index', 1, new Set(['index']));
  }
  const lone = all.filter((n) => n.id !== 'index' && !n.parents.length).sort(newest);
  if (lone.length) {
    out.push('<div class="sub">index に入っていないノート</div>');
    lone.forEach((n) => out.push(row(n, 0, false, false)));
  }
  $('tree').innerHTML = out.join('');
}

async function renderSearch() {
  const res = await window.tn.search(query);
  $('tree').innerHTML = res.length ? res.map((r) => `<div class="row ${r.isGroup ? 'group' : ''}" data-id="${r.id}">${esc(r.title)}</div>` +
    r.hits.map((h) => `<div class="hit" data-id="${r.id}" data-line="${h.line}">${esc(h.text)}</div>`).join('')).join('') : '<div class="sub">見つかりません</div>';
}

async function refreshList() {
  all = await window.tn.list();
  if (editing) renderGroups(); else if (query) await renderSearch(); else renderTree();
}

// ---------------------------------------------------------------- ノート
function renderRel() {
  const part = (label, list) => (list.length ? `<span class="lab">${label}</span>` + list.map((x) => `<a data-go="${x.id}">${esc(x.title)}</a>`).join('') : '');
  $('rel').innerHTML = part('この下:', cur.children) + part('リンク:', cur.links);
  $('rel').style.display = cur.children.length + cur.links.length ? '' : 'none';
}

function show(which) {
  editing = which === 'groups';
  $('empty').hidden = which !== 'empty';
  $('note').hidden = which !== 'note';
  $('groups').hidden = which !== 'groups';
}

async function openNote(id, line) {
  if (dirty) await save();
  let n;
  try { n = await window.tn.read(id); } catch (e) { status(e.message); return; }
  cur = n; mtime = n.mtime; dirty = false;
  show('note');
  $('title').value = n.title;
  $('text').value = n.text;
  renderRel();
  const byId = new Map(all.map((x) => [x.id, x]));
  let p = n.parents[0] && n.parents[0].id;
  while (p && !open.has(p)) { open.add(p); const x = byId.get(p); p = x && x.parents[0]; }
  if (!query) renderTree(); else document.querySelectorAll('.row').forEach((r) => r.classList.toggle('sel', r.dataset.id === id));
  hideFloat();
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
  if (cur && cur.id === id) {
    cur.title = r.title;
    if (r.converted) { const n = await window.tn.read(id); const ta = $('text'); const pos = ta.selectionStart; ta.value = n.text; ta.setSelectionRange(pos, pos); cur = n; mtime = n.mtime; }
    status('保存しました');
  }
  await refreshList();
  if (cur && cur.id === id) { const n = await window.tn.read(id); cur = n; mtime = n.mtime; renderRel(); }
}

function touch() {
  dirty = true; status('…');
  clearTimeout(timer);
  timer = setTimeout(() => save().catch((e) => status(e.message)), 700);
}

// ---------------------------------------------------------------- 小さな部品（メニュー・ダイアログ）
function hideFloat() { $('menu').hidden = true; $('selbtn').hidden = true; }

function modal(html, setup) {
  return new Promise((resolve) => {
    $('box').innerHTML = html;
    $('modal').hidden = false;
    const done = (v) => { $('modal').hidden = true; $('box').innerHTML = ''; resolve(v); };
    setup($('box'), done);
  });
}
const ask = (label, value = '') => modal(`<h3>${esc(label)}</h3><input type="text" id="v" value="${esc(value)}"><div class="btns"><button id="no">やめる</button><button id="yes" class="primary">決める</button></div>`, (b, done) => {
  const i = b.querySelector('#v'); i.focus(); i.select();
  b.querySelector('#yes').onclick = () => done(i.value.trim() || null);
  b.querySelector('#no').onclick = () => done(null);
  i.onkeydown = (e) => { if (e.key === 'Enter') done(i.value.trim() || null); if (e.key === 'Escape') done(null); };
});
const sure = (label) => modal(`<h3>${esc(label)}</h3><div class="btns"><button id="no">やめる</button><button id="yes" class="primary">実行する</button></div>`, (b, done) => {
  b.querySelector('#yes').onclick = () => done(true); b.querySelector('#no').onclick = () => done(false);
});

// グループを選ぶ（multi なら複数）。only があれば、その中から
function pickGroup(label, { multi = false, only = null, exclude = [] } = {}) {
  return modal(`<h3>${esc(label)}</h3><input type="search" id="v" placeholder="名前で探す"><div class="list" id="l"></div><div class="btns"><button id="no">やめる</button>${multi ? '<button id="yes" class="primary">決める</button>' : ''}</div>`, (b, done) => {
    const chosen = new Set();
    const groups = all.filter((n) => n.isGroup && (!only || only.includes(n.id)) && !exclude.includes(n.id));
    const list = b.querySelector('#l'); const inp = b.querySelector('#v');
    const draw = () => {
      const q = inp.value.trim().toLowerCase();
      let items = [];
      if (q || only) items = groups.filter((n) => !q || (n.id === 'index' ? 'index' : n.title).toLowerCase().includes(q));
      else { const walk = (id, d, path) => kids(id).filter((n) => n.isGroup && !exclude.includes(n.id) && !path.has(n.id)).sort(newest).forEach((n) => { items.push({ ...n, d }); walk(n.id, d + 1, new Set([...path, n.id])); }); items.push({ ...all.find((n) => n.id === 'index'), d: 0 }); walk('index', 1, new Set(['index'])); items = items.filter((x) => x.id); }
      list.innerHTML = items.map((n) => `<div class="item ${chosen.has(n.id) ? 'on' : ''}" data-id="${n.id}" style="padding-left:${10 + (n.d || 0) * 16}px">${multi ? (chosen.has(n.id) ? '☑ ' : '☐ ') : ''}${esc(n.id === 'index' ? 'index' : n.title)}</div>`).join('') || '<div class="item">ありません</div>';
    };
    draw();
    inp.focus();
    inp.oninput = draw;
    list.onclick = (e) => {
      const it = e.target.closest('[data-id]'); if (!it) return;
      if (!multi) return done(it.dataset.id);
      if (chosen.has(it.dataset.id)) chosen.delete(it.dataset.id); else chosen.add(it.dataset.id);
      draw();
    };
    b.querySelector('#no').onclick = () => done(null);
    if (multi) b.querySelector('#yes').onclick = () => done(chosen.size ? [...chosen] : null);
    inp.onkeydown = (e) => { if (e.key === 'Escape') done(null); };
  });
}

// リンク先を選ぶ（glと同じ。印も出る。無ければ新しく作る）
function pickLink(label, sel) {
  return modal(`<h3>${esc(label)}</h3><input type="search" id="v" placeholder="ノート・印の名前を打つ"><div class="list" id="l"></div><div class="btns"><button id="no">やめる</button></div>`, (b, done) => {
    const list = b.querySelector('#l'); const inp = b.querySelector('#v');
    let items = []; let pos = 0; let seq = 0;
    const draw = () => {
      list.innerHTML = items.map((x, i) => `<div class="item ${i === pos ? 'on' : ''}" data-i="${i}">${x.kind === 'new' ? `<span>＋「${esc(x.title)}」を新しいノートにして、リンクを入れる</span>` : x.kind === 'mark' ? `<span>・${esc(x.mark)}</span><span class="k">${esc(x.title)} の印</span>` : `<span>${x.isGroup ? '▣ ' : ''}${esc(x.title)}</span>`}</div>`).join('') || '<div class="item">ありません</div>';
    };
    const load = async () => {
      const my = ++seq; const q = inp.value.trim();
      const r = await window.tn.targets(q, cur && cur.id);
      if (my !== seq) return;
      items = r.filter((x) => !(x.kind === 'note' && cur && x.id === cur.id));
      if (q) items.push({ kind: 'new', title: q });
      pos = 0; draw();
    };
    load();
    inp.focus();
    inp.oninput = load;
    inp.onkeydown = (e) => {
      if (e.key === 'Escape') done(null);
      if (e.key === 'ArrowDown') { pos = Math.min(items.length - 1, pos + 1); draw(); e.preventDefault(); }
      if (e.key === 'ArrowUp') { pos = Math.max(0, pos - 1); draw(); e.preventDefault(); }
      if (e.key === 'Enter' && items[pos]) done(items[pos]);
    };
    list.onclick = (e) => { const it = e.target.closest('[data-i]'); if (it) done(items[Number(it.dataset.i)]); };
    b.querySelector('#no').onclick = () => done(null);
    void sel;
  });
}

// ---------------------------------------------------------------- 印をクリック → メニュー
function copyText(t) {
  const ta = document.createElement('textarea'); ta.value = t; document.body.appendChild(ta); ta.select();
  try { document.execCommand('copy'); } finally { ta.remove(); }
}
const lineAt = (ta, pos) => { const s = ta.value.lastIndexOf('\n', pos - 1) + 1; let e = ta.value.indexOf('\n', pos); if (e < 0) e = ta.value.length; return ta.value.slice(s, e); };

$('text').addEventListener('mouseup', (e) => {
  const ta = $('text');
  hideFloat();
  if (ta.selectionStart !== ta.selectionEnd) {
    const b = $('selbtn'); b.hidden = false; b.style.left = Math.min(e.clientX, innerWidth - 120) + 'px'; b.style.top = (e.clientY + 14) + 'px';
    return;
  }
  const line = lineAt(ta, ta.selectionStart);
  const m = line.match(/^###\s+(\S.*?)\s*$/);
  if (!m || !cur) return;
  const mark = m[1].replace(/^\[([^\]]*)\]\([^)]*\)$/, '$1');
  const menu = $('menu');
  menu.innerHTML = '<button data-a="group">グループに入れる</button><button data-a="copy">コピーする（リンクとして貼り付けられる）</button>';
  menu.hidden = false; menu.style.left = Math.min(e.clientX, innerWidth - 260) + 'px'; menu.style.top = (e.clientY + 14) + 'px';
  menu.onclick = async (ev) => {
    const a = ev.target.closest('[data-a]'); if (!a) return;
    hideFloat();
    if (dirty) await save();
    if (a.dataset.a === 'copy') {
      copyText(await window.tn.linkFor({ kind: 'mark', id: cur.id, mark }));
      status('コピーしました。貼り付けたい所で Ctrl+V');
    } else {
      const gs = await pickGroup(`「${mark}」を入れるグループ（いくつでも）`, { multi: true, exclude: ['index'] });
      if (!gs) return;
      try { await window.tn.markToGroup(cur.id, mark, gs); status('グループに入れました'); await refreshList(); } catch (er) { status(er.message); }
    }
  };
});
$('text').addEventListener('keydown', hideFloat);
document.addEventListener('mousedown', (e) => { if (!e.target.closest('#menu') && !e.target.closest('#selbtn')) hideFloat(); });

// ---------------------------------------------------------------- リンク（gl）
async function insertLink(selected) {
  if (!cur) return;
  const ta = $('text');
  const start = ta.selectionStart; const end = ta.selectionEnd;
  const it = await pickLink(selected ? `「${selected}」を、どこへのリンクにする？` : 'どこへのリンクを入れる？');
  ta.focus();
  if (!it) return;
  if (dirty) await save();
  let target = it;
  if (it.kind === 'new') {
    const id = await window.tn.create({ title: it.title, parents: [cur.id] });
    target = { kind: 'note', id, title: it.title };
    await refreshList();
  }
  let link = await window.tn.linkFor(target);
  if (selected) link = link.replace(/^\[[^\]]*\]/, `[${selected}]`);
  ta.value = ta.value.slice(0, start) + link + ta.value.slice(end);
  ta.setSelectionRange(start + link.length, start + link.length);
  touch();
}
$('selbtn').addEventListener('click', () => { const ta = $('text'); const s = ta.value.slice(ta.selectionStart, ta.selectionEnd); hideFloat(); insertLink(s); });
$('linkbtn').addEventListener('click', () => { const ta = $('text'); insertLink(ta.value.slice(ta.selectionStart, ta.selectionEnd)); });

// ---------------------------------------------------------------- グループを編集
function renderGroups() {
  const keep = new Set([...document.querySelectorAll('#glist input:checked')].map((c) => c.dataset.id));
  const out = [];
  const walk = (id, d, path) => kids(id).filter((n) => n.isGroup).sort(newest).forEach((n) => {
    if (path.has(n.id)) return;
    out.push(`<label style="padding-left:${6 + d * 20}px"><input type="checkbox" data-id="${n.id}" ${keep.has(n.id) ? 'checked' : ''}>${esc(n.title)}</label>`);
    walk(n.id, d + 1, new Set([...path, n.id]));
  });
  walk('index', 0, new Set(['index']));
  $('glist').innerHTML = out.join('') || '<div class="sub">まだグループがありません。「新しいグループを作る」を押してください</div>';
  gstate();
}
const selected = () => [...document.querySelectorAll('#glist input:checked')].map((c) => c.dataset.id).filter((v, i, a) => a.indexOf(v) === i);
function gstate() {
  const n = selected().length;
  const en = { new: true, gather: n >= 1, addp: n >= 1, move: n >= 1, merge: n >= 2, rename: n === 1, dissolve: n >= 1 };
  document.querySelectorAll('#gbar button').forEach((b) => { b.disabled = !en[b.dataset.op]; });
}
$('glist').addEventListener('change', gstate);
$('editgroups').addEventListener('click', async () => { if (dirty) await save(); show('groups'); $('gstatus').textContent = ''; renderGroups(); });
$('gdone').addEventListener('click', () => { show(cur ? 'note' : 'empty'); renderTree(); });
$('gbar').addEventListener('click', async (e) => {
  const b = e.target.closest('button'); if (!b || b.disabled) return;
  const ids = selected();
  const names = ids.map(title).join('、');
  const say = (m) => { $('gstatus').textContent = m; };
  try {
    if (b.dataset.op === 'new') {
      const t = await ask('新しいグループの名前'); if (!t) return;
      const parent = ids.length === 1 ? ids[0] : 'index';
      await window.tn.makeGroup({ title: t, parents: [parent] }); say(`「${t}」を作りました（${title(parent)} の下）`);
    } else if (b.dataset.op === 'gather') {
      const t = await ask(`「${names}」をまとめる、新しいグループの名前`); if (!t) return;
      await window.tn.makeGroup({ title: t, parents: ['index'], members: ids }); say(`「${t}」にまとめました`);
    } else if (b.dataset.op === 'addp' || b.dataset.op === 'move') {
      const move = b.dataset.op === 'move';
      const g = await pickGroup(move ? `「${names}」を移す先` : `「${names}」を所属させるグループ（今の所属は残る）`, { exclude: ids }); if (!g) return;
      await window.tn.addParents(ids, g, move); say(`${move ? '移しました' : '所属させました'}（${title(g)}）`);
    } else if (b.dataset.op === 'merge') {
      const keep = await pickGroup('ひとつにまとめる。どのグループに残す？（ほかは、中身がここに集まって消えます）', { only: ids }); if (!keep) return;
      if (!await sure(`「${names}」を「${title(keep)}」に統合します`)) return;
      await window.tn.mergeGroups(ids, keep); say('統合しました');
    } else if (b.dataset.op === 'rename') {
      const t = await ask('新しい名前', title(ids[0])); if (!t) return;
      await window.tn.renameNote(ids[0], t); say('名前を変えました');
    } else if (b.dataset.op === 'dissolve') {
      if (!await sure(`「${names}」を解体します（中のノートと印は、ひとつ上のグループへ移ります）`)) return;
      await window.tn.dissolveGroups(ids); say('解体しました');
    }
  } catch (er) { say(er.message); }
  await refreshList();
});

// ---------------------------------------------------------------- 配線
$('title').addEventListener('input', touch);
$('text').addEventListener('input', touch);
window.addEventListener('beforeunload', () => { if (dirty) save(); });
$('tree').addEventListener('click', (e) => {
  const tw = e.target.closest('[data-tw]');
  if (tw) { const id = tw.dataset.tw; if (open.has(id)) open.delete(id); else open.add(id); renderTree(); e.stopPropagation(); return; }
  const r = e.target.closest('[data-id]');
  if (r) { if (editing) show(cur ? 'note' : 'empty'); openNote(r.dataset.id, Number(r.dataset.line) || 0); }
});
$('rel').addEventListener('click', (e) => { const a = e.target.closest('[data-go]'); if (a) openNote(a.dataset.go); });
$('today').addEventListener('click', async () => {
  const id = await window.tn.today();
  await refreshList(); await openNote(id);
  const ta = $('text'); ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length);
});
$('q').addEventListener('input', () => { query = $('q').value.trim(); if (query) renderSearch(); else renderTree(); });
$('q').addEventListener('keydown', (e) => { if (e.key === 'Escape') { $('q').value = ''; query = ''; renderTree(); } });
$('title').addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); $('text').focus(); } });
document.addEventListener('keydown', (e) => {
  const mod = e.ctrlKey || e.metaKey;
  if (mod && e.key === 'f') { e.preventDefault(); $('q').focus(); $('q').select(); }
  if (mod && e.key === 's') { e.preventDefault(); save(); }
  if (mod && e.key === 'l' && cur && !editing) { e.preventDefault(); const ta = $('text'); insertLink(ta.value.slice(ta.selectionStart, ta.selectionEnd)); }
});

// CUI（Vim）など、ほかで直されたとき
window.tn.onChanged(async () => {
  await refreshList();
  if (!cur || dirty || editing) return;
  try {
    const n = await window.tn.read(cur.id);
    if (n.mtime !== mtime) {
      const ta = $('text'); const pos = ta.selectionStart;
      cur = n; mtime = n.mtime; $('title').value = n.title; ta.value = n.text; ta.setSelectionRange(pos, pos); renderRel();
    }
  } catch (e) { /* 消えた */ }
});

refreshList();
