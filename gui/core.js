'use strict';
// the-note の GUI 用の核。bin/thenote.py と同じファイル形式を読み書きする（CUI と同じ vault を同時に使える）
const fs = require('fs');
const path = require('path');

const LINK = /\[([^\]]*)\]\((\d{14}|index)\.md(?:#([^)]*))?\)/g;
const HEAD = /^(context|group|up):\s*$/;
const MARK = /^###\s+(\S.*?)\s*$/;
const META = /^(context|group|down|backlinks):\s*$/;
const NOTE_FILE = /^(\d{14}|index)\.md$/;

const links = (s) => [...s.matchAll(LINK)].map((m) => ({ label: m[1], id: m[2], anchor: m[3] }));

function inMeta(lines, k) {
  let i = k - 1;
  while (i >= 0 && lines[i].trim()) {
    if (MARK.test(lines[i])) return true;
    if (!META.test(lines[i]) && !lines[i].trimStart().startsWith('[')) return false;
    i--;
  }
  return false;
}

function metaEnd(lines, i) {
  let j = i + 1;
  if (j >= lines.length || !META.test(lines[j])) return i;
  while (j + 1 < lines.length && (META.test(lines[j + 1]) || (lines[j + 1].trimStart().startsWith('[') && links(lines[j + 1]).length))) j++;
  return j;
}

function backAt(lines) {
  let b = lines.length;
  lines.forEach((l, k) => { if (l === 'backlinks:' && !inMeta(lines, k)) b = k; });
  return b;
}

function downAt(lines, b) {
  let d = null;
  for (let k = 0; k < b; k++) if (lines[k] === 'down:' && !inMeta(lines, k)) d = k;
  return d;
}

function tailStart(lines) {
  const b = backAt(lines);
  const d = downAt(lines, b);
  return d === null ? b : d;
}

// ---- 読む
function parse(id, text) {
  const lines = text.split('\n');
  let ylen = 0;
  const yaml = {};
  if (lines[0] === '---') {
    for (let i = 1; i < Math.min(lines.length, 40); i++) {
      if (lines[i] === '---') { ylen = i + 1; break; }
      const m = lines[i].match(/^([^:]*):(.*)$/);
      if (m) yaml[m[1].trim()] = m[2].trim();
    }
  }
  let titleAt = -1;
  for (let i = ylen; i < lines.length; i++) if (lines[i].startsWith('# ')) { titleAt = i; break; }
  const title = titleAt >= 0 ? lines[titleAt].slice(2).trim() || id : id;
  // 親の見出し
  let i = ylen;
  while (i < lines.length && (lines[i].startsWith('# ') || lines[i] === '#' || !lines[i].trim())) i++;
  let head = null;
  let parents = [];
  if (i < lines.length && HEAD.test(lines[i])) {
    let j = i;
    while (j + 1 < lines.length && lines[j + 1].trim() && lines[j + 1] !== 'down:') j++;
    parents = lines.slice(i, j + 1).flatMap((l) => links(l).map((x) => x.id));
    head = [i, j + 1];
  }
  const end = tailStart(lines);
  const preEnd = head ? head[1] : (titleAt >= 0 ? titleAt + 1 : ylen);
  const down = [];
  const d = downAt(lines, backAt(lines));
  if (d !== null) lines.slice(d + 1, backAt(lines)).forEach((l) => links(l).forEach((x) => { if (!down.includes(x.id)) down.push(x.id); }));
  return {
    id, lines, yaml, ylen, title, titleAt, head, parents, down, end, preEnd,
    isGroup: id === 'index' || yaml.type === 'group',
  };
}

function loadAll(vault) {
  const notes = new Map();
  for (const f of fs.readdirSync(vault).sort()) {
    if (!NOTE_FILE.test(f)) continue;
    const id = f.slice(0, -3);
    try { notes.set(id, parse(id, fs.readFileSync(path.join(vault, f), 'utf8'))); } catch (e) { /* 読めないものは飛ばす */ }
  }
  return notes;
}

function plainBody(n) {
  // 編集する本文。印のすぐ下の関係（プログラムが書く所）は隠し、保存のとき戻す
  const mid = n.lines.slice(n.preEnd, n.end);
  const out = [];
  const metas = [];
  for (let k = 0; k < mid.length; k++) {
    out.push(mid[k]);
    if (MARK.test(mid[k])) {
      const e = metaEnd(mid, k);
      if (e > k) { metas.push({ mark: mid[k].trim(), lines: mid.slice(k + 1, e + 1) }); k = e; }
    }
  }
  while (out.length && !out[0].trim()) out.shift();
  while (out.length && !out[out.length - 1].trim()) out.pop();
  return { text: out.join('\n'), metas };
}

function readNote(vault, id) {
  const p = path.join(vault, id + '.md');
  const n = parse(id, fs.readFileSync(p, 'utf8'));
  const b = plainBody(n);
  const all = loadAll(vault);
  const titleOf = (x) => (all.get(x) ? all.get(x).title : x);
  return {
    id, title: n.title, isGroup: n.isGroup, text: b.text, mtime: fs.statSync(p).mtimeMs,
    parents: n.parents.map((x) => ({ id: x, title: titleOf(x) })),
    children: n.down.filter((x) => all.has(x)).map((x) => ({ id: x, title: titleOf(x), isGroup: all.get(x).isGroup })),
    links: [...new Set(links(b.text).map((x) => x.id))].filter((x) => all.has(x)).map((x) => ({ id: x, title: titleOf(x) })),
  };
}

// ---- 書く
function writeLines(p, lines) {
  const tmp = p + '.tmp';
  fs.writeFileSync(tmp, lines.join('\n'));
  fs.renameSync(tmp, p);
}

function normalizeEnd(lines) {
  const l = [...lines];
  while (l.length && !l[l.length - 1].trim()) l.pop();
  return [...l, ''];
}

function saveNote(vault, id, { title, text }) {
  const p = path.join(vault, id + '.md');
  const n = parse(id, fs.readFileSync(p, 'utf8'));
  const old = plainBody(n);
  const used = new Set();
  const body = [];
  for (const line of String(text).replace(/\r\n/g, '\n').split('\n')) {
    body.push(line);
    if (MARK.test(line)) {
      const k = old.metas.findIndex((m, i) => !used.has(i) && m.mark === line.trim());
      if (k >= 0) { used.add(k); body.push(...old.metas[k].lines); }
    }
  }
  while (body.length && !body[0].trim()) body.shift();
  while (body.length && !body[body.length - 1].trim()) body.pop();
  const pre = n.lines.slice(0, n.preEnd);
  if (title !== undefined && n.titleAt >= 0 && title.trim() && title.trim() !== n.title) {
    pre[n.titleAt] = '# ' + title.trim().replace(/[[\]\n]/g, '');
  }
  const tail = n.lines.slice(n.end);
  const lines = [...pre, '', ...body];
  if (tail.length) lines.push('', ...tail);
  writeLines(p, normalizeEnd(lines));
  const t = pre[n.titleAt] ? pre[n.titleAt].slice(2) : n.title;
  if (t !== n.title) relabelLinks(vault, id, n.title, t);
  return { mtime: fs.statSync(p).mtimeMs, title: t };
}

// 題を変えたとき、ほかのノートのリンクの表示も変える（印の見出しのリンクは、その印の文字なので変えない）
function relabelLinks(vault, id, oldTitle, newTitle) {
  const from = `[${oldTitle}](${id}.md)`;
  const to = `[${newTitle}](${id}.md)`;
  for (const [nid, n] of loadAll(vault)) {
    if (nid === id) continue;
    let changed = false;
    const lines = n.lines.map((l) => {
      if (!l.includes(from)) return l;
      const m = l.match(MARK);
      if (m && links(m[1]).length === 1 && m[1].trim().startsWith('[') && m[1].trim().endsWith(')')) return l;
      changed = true;
      return l.split(from).join(to);
    });
    if (changed) writeLines(path.join(vault, nid + '.md'), lines);
  }
}

function newId(vault) {
  const d = new Date();
  for (;;) {
    const s = [d.getFullYear(), d.getMonth() + 1, d.getDate(), d.getHours(), d.getMinutes(), d.getSeconds()]
      .map((x, i) => String(x).padStart(i ? 2 : 4, '0')).join('');
    if (!fs.existsSync(path.join(vault, s + '.md'))) return s;
    d.setSeconds(d.getSeconds() + 1);
  }
}

function headLines(notes, parents) {
  const ok = parents.filter((p) => notes.has(p));
  const ctx = ok.filter((p) => !notes.get(p).isGroup);
  const grp = ok.filter((p) => notes.get(p).isGroup);
  const lk = (p) => `[${notes.get(p).title}](${p}.md)`;
  return [...(ctx.length ? ['context:', ...ctx.map(lk)] : []), ...(grp.length ? ['group:', ...grp.map(lk)] : [])];
}

// 親の down: に子のリンクを足す（先頭）／外す
function addDown(vault, parentId, child) {
  const p = path.join(vault, parentId + '.md');
  if (!fs.existsSync(p)) return;
  const n = parse(parentId, fs.readFileSync(p, 'utf8'));
  if (n.down.includes(child.id)) return;
  const line = `[${child.title}](${child.id}.md)`;
  const lines = [...n.lines];
  const b = backAt(lines);
  const d = downAt(lines, b);
  if (d !== null) {
    lines.splice(d + 1, 0, line);
  } else {
    let k = Math.min(b, lines.length);
    while (k > 0 && !lines[k - 1].trim()) k--;
    lines.splice(k, 0, ...(k ? [''] : []), 'down:', line, ...(b < lines.length ? [''] : []));
  }
  writeLines(p, normalizeEnd(lines));
}

function removeDown(vault, parentId, childId) {
  const p = path.join(vault, parentId + '.md');
  if (!fs.existsSync(p)) return;
  const n = parse(parentId, fs.readFileSync(p, 'utf8'));
  const b = backAt(n.lines);
  const d = downAt(n.lines, b);
  if (d === null) return;
  const keep = n.lines.filter((l, k) => !(k > d && k < b && new RegExp(`^\\[[^\\]]*\\]\\(${childId}\\.md\\)\\s*$`).test(l)));
  if (keep.length !== n.lines.length) writeLines(p, normalizeEnd(keep));
}

function ensureIndex(vault) {
  const p = path.join(vault, 'index.md');
  if (!fs.existsSync(p)) writeLines(p, ['# index', '', 'down:', '']);
}

function createNote(vault, { title, body = '', parents = [], isGroup = false }) {
  ensureIndex(vault);
  const notes = loadAll(vault);
  const id = newId(vault);
  const t = String(title || '').trim().replace(/[[\]\n]/g, '') || '無題';
  const ps = parents.filter((p) => notes.has(p));
  const lines = [...(isGroup ? ['---', 'type: group', '---'] : []), `# ${t}`, ...headLines(notes, ps), '', ...(body.trim() ? body.replace(/\n+$/, '').split('\n') : [])];
  writeLines(path.join(vault, id + '.md'), normalizeEnd(lines));
  ps.forEach((p) => addDown(vault, p, { id, title: t }));
  return id;
}

function setParents(vault, id, parents) {
  const notes = loadAll(vault);
  const n = notes.get(id);
  if (!n || id === 'index') throw new Error('所属を変えられません');
  const ps = [...new Set(parents)].filter((p) => notes.has(p) && p !== id);
  // 自分の子孫の下には入れない
  const sub = new Set([id]);
  for (let ch = true; ch;) { ch = false; for (const x of notes.values()) if (!sub.has(x.id) && x.parents.some((p) => sub.has(p))) { sub.add(x.id); ch = true; } }
  if (ps.some((p) => sub.has(p))) throw new Error('自分の中には入れられません');
  const head = headLines(notes, ps);
  const lines = [...n.lines];
  if (n.head) lines.splice(n.head[0], n.head[1] - n.head[0], ...head);
  else if (head.length) { const at = n.titleAt >= 0 ? n.titleAt + 1 : n.ylen; lines.splice(at, 0, ...head, ...(lines[at] && lines[at].trim() ? [''] : [])); }
  writeLines(path.join(vault, id + '.md'), normalizeEnd(lines));
  n.parents.filter((p) => !ps.includes(p)).forEach((p) => removeDown(vault, p, id));
  ps.filter((p) => !n.parents.includes(p)).forEach((p) => addDown(vault, p, { id, title: n.title }));
}

// ---- 一覧・検索・今日
function listAll(vault) {
  const notes = loadAll(vault);
  return [...notes.values()].map((n) => ({ id: n.id, title: n.id === 'index' ? 'index' : n.title, isGroup: n.isGroup, parents: n.parents.filter((p) => notes.has(p)) }));
}

function search(vault, q) {
  const words = String(q).toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const notes = loadAll(vault);
  const out = [];
  for (const n of [...notes.values()].sort((a, b) => (a.id < b.id ? 1 : -1))) {
    const text = n.lines.slice(n.ylen, n.end).join('\n').toLowerCase();
    const hay = (n.title + '\n' + text).toLowerCase();
    if (!words.every((w) => hay.includes(w))) continue;
    const hits = [];
    n.lines.slice(n.preEnd, n.end).forEach((l, k) => {
      if (!MARK.test(l) && l.trim() && words.some((w) => l.toLowerCase().includes(w))) hits.push({ line: n.preEnd + k + 1, text: l.trim().slice(0, 100) });
    });
    const uniq = [...new Map(hits.map((h) => [h.line, h])).values()].slice(0, 3);
    out.push({ id: n.id, title: n.title, isGroup: n.isGroup, titleHit: words.every((w) => n.title.toLowerCase().includes(w)), hits: uniq });
  }
  return out.sort((a, b) => Number(b.titleHit) - Number(a.titleHit));
}

function today(vault) {
  ensureIndex(vault);
  const d = new Date();
  const ds = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  let notes = loadAll(vault);
  const found = [...notes.values()].find((n) => n.title === ds);
  if (found) return found.id;
  let g = [...notes.values()].find((n) => n.isGroup && n.title === '日記');
  const gid = g ? g.id : createNote(vault, { title: '日記', parents: ['index'], isGroup: true });
  notes = loadAll(vault);
  return createNote(vault, { title: ds, parents: [gid] });
}

function defaultVault(home, configDir) {
  const f = path.join(configDir, 'vaults');
  try {
    const first = fs.readFileSync(f, 'utf8').split('\n')[0].trim();
    if (first) return first.replace(/^~(?=\/|$)/, home);
  } catch (e) { /* 初めて */ }
  const v = path.join(home, 'the-note-vault');
  fs.mkdirSync(v, { recursive: true });
  fs.mkdirSync(configDir, { recursive: true });
  fs.writeFileSync(f, v + '\n');
  return v;
}

module.exports = { loadAll, readNote, saveNote, createNote, setParents, listAll, search, today, defaultVault, ensureIndex };
