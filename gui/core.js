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
  let converted = false;
  for (let line of String(text).replace(/\r\n/g, '\n').split('\n')) {
    // 行の最後に * を打つと印（### 語）になる（** は太字なので変えない）
    const star = line.match(/^(?!#)(.*[^*\s])\*\s*$/);
    if (star && !/^\s*[-*+]\s*$/.test(line)) { line = '### ' + star[1].trim(); converted = true; }
    body.push(line);
    if (MARK.test(line)) {
      const k = old.metas.findIndex((m, i) => !used.has(i) && m.mark === line.trim());
      if (k >= 0) { used.add(k); body.push(...old.metas[k].lines); }
    }
  }
  while (body.length && !body[0].trim()) body.shift();
  while (body.length && !body[body.length - 1].trim()) body.pop();
  const pre = n.lines.slice(0, n.preEnd);
  if (n.isGroup && title !== undefined && title.trim() && title.trim() !== n.title) assertGroupName(loadAll(vault), title.trim().replace(/[[\]\n]/g, ''), id);
  if (title !== undefined && n.titleAt >= 0 && title.trim() && title.trim() !== n.title) {
    pre[n.titleAt] = '# ' + title.trim().replace(/[[\]\n]/g, '');
  }
  const tail = n.lines.slice(n.end);
  const lines = [...pre, '', ...body];
  if (tail.length) lines.push('', ...tail);
  writeLines(p, normalizeEnd(lines));
  const t = pre[n.titleAt] ? pre[n.titleAt].slice(2) : n.title;
  if (t !== n.title) relabelLinks(vault, id, n.title, t);
  return { mtime: fs.statSync(p).mtimeMs, title: t, converted };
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

function assertGroupName(notes, title, except = null) {
  if ([...notes.values()].some(n => n.isGroup && n.id !== except && n.title.trim() === title.trim())) throw new Error('同じ名前のグループが既にあります: ' + title);
}

function createNote(vault, { title, body = '', parents = [], isGroup = false }) {
  ensureIndex(vault);
  const notes = loadAll(vault);
  const id = newId(vault);
  const t = String(title || '').trim().replace(/[[\]\n]/g, '') || '無題';
  if (isGroup) assertGroupName(notes, t);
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


// ---- 印とグループ
const markLabel = (t) => { const m = t.trim().match(/^\[([^\]]*)\]\((?:\d{14}|index)\.md(?:#[^)]*)?\)$/); return m ? m[1] : t; };
const anchorOf = (t) => markLabel(t).replace(/[[\]()#]/g, '').replace(/ /g, '%20');

function backup(vault) {
  const d = new Date();
  const stamp = [d.getFullYear(), d.getMonth() + 1, d.getDate(), '-', d.getHours(), d.getMinutes(), d.getSeconds()].map((x) => String(x).padStart(2, '0')).join('');
  const dir = path.join(vault, '.the-note-backups', 'gui-' + stamp + '-' + (d.getMilliseconds()));
  fs.mkdirSync(dir, { recursive: true });
  for (const f of fs.readdirSync(vault)) if (NOTE_FILE.test(f)) fs.copyFileSync(path.join(vault, f), path.join(dir, f));
  return dir;
}

function marksOf(vault, id) {
  const n = parse(id, fs.readFileSync(path.join(vault, id + '.md'), 'utf8'));
  return n.lines.slice(n.preEnd, n.end).map((l, k) => ({ l, line: n.preEnd + k + 1 })).filter((x) => MARK.test(x.l) && !inMeta(n.lines, x.line - 1))
    .map((x) => ({ text: markLabel(x.l.match(MARK)[1]), line: x.line }));
}

// 印を、グループに載せる（印の下に group: を足し、グループの down: に印へのリンクを足す）
function markToGroup(vault, noteId, markText, groupId) {
  const notes = loadAll(vault);
  const g = notes.get(groupId);
  if (!g || !g.isGroup) throw new Error('グループではありません');
  const p = path.join(vault, noteId + '.md');
  const n = parse(noteId, fs.readFileSync(p, 'utf8'));
  const k = n.lines.findIndex((l, i) => i >= n.preEnd && i < n.end && MARK.test(l) && !inMeta(n.lines, i) && markLabel(l.match(MARK)[1]) === markLabel(markText));
  if (k < 0) throw new Error('印が見つかりません');
  const me = metaEnd(n.lines, k);
  const has = n.lines.slice(k + 1, me + 1).some((l) => l.includes(`](${groupId}.md)`));
  if (!has) {
    const lk = `[${g.title}](${groupId}.md)`;
    const lines = [...n.lines];
    let gh = -1;
    for (let i = k + 1; i <= me; i++) if (lines[i] === 'group:') gh = i;
    if (gh >= 0) {
      let e = gh;
      while (e + 1 <= me && !META.test(lines[e + 1])) e++;
      lines.splice(e + 1, 0, lk);
    } else {
      let at = k + 1;
      for (let i = k + 1; i <= me; i++) if (lines[i] === 'down:' || lines[i] === 'backlinks:') { at = i; break; } else at = i + 1;
      lines.splice(at, 0, 'group:', lk);
    }
    writeLines(p, normalizeEnd(lines));
  }
  // グループの down: に、印へのリンク
  const gp = path.join(vault, groupId + '.md');
  const gn = parse(groupId, fs.readFileSync(gp, 'utf8'));
  const item = `[${markLabel(markText)}](${noteId}.md#${anchorOf(markText)})`;
  if (gn.lines.includes(item)) return;
  const lines = [...gn.lines];
  const b = backAt(lines);
  let d = downAt(lines, b);
  if (d === null) {
    let at = Math.min(b, lines.length);
    while (at > 0 && !lines[at - 1].trim()) at--;
    lines.splice(at, 0, ...(at ? [''] : []), 'down:', item, ...(b < lines.length ? [''] : []));
  } else {
    let e = b;
    while (e - 1 > d && !lines[e - 1].trim()) e--;
    const last = lines[e - 1];
    lines.splice(e, 0, ...(e - 1 > d && last && !last.includes('#') ? [''] : []), item);
  }
  writeLines(gp, normalizeEnd(lines));
}

// 印の下の group: から、そのグループへのリンクを置き換える／外す（replacement が null なら外す）
function rewriteMarkGroup(vault, fromId, toId) {
  const notes = loadAll(vault);
  const to = toId && notes.get(toId);
  for (const [nid, n] of notes) {
    if (nid === fromId) continue;
    let lines = [...n.lines];
    let changed = false;
    for (let k = lines.length - 1; k >= 0; k--) {
      if (!lines[k].includes(`](${fromId}.md)`) || !inMeta(lines, k)) continue;
      const dup = to && lines.slice(Math.max(0, k - 8), k + 8).some((l, i) => l.includes(`](${toId}.md)`) && inMeta(lines, Math.max(0, k - 8) + i));
      changed = true;
      if (to && !dup) lines[k] = lines[k].split(`](${fromId}.md)`).join(`](${toId}.md)`).replace(/\[[^\]]*\]\(\d{14}\.md\)$/, `[${to.title}](${toId}.md)`);
      else {
        lines.splice(k, 1);
        if (lines[k - 1] === 'group:' && !(lines[k] || '').trimStart().startsWith('[')) lines.splice(k - 1, 1);
      }
    }
    if (changed) writeLines(path.join(vault, nid + '.md'), normalizeEnd(lines));
  }
}

function descendantsOf(notes, id) {
  const sub = new Set([id]);
  for (let ch = true; ch;) { ch = false; for (const x of notes.values()) if (!sub.has(x.id) && x.parents.some((p) => sub.has(p))) { sub.add(x.id); ch = true; } }
  return sub;
}

function deleteGroupFile(vault, id) {
  const n = loadAll(vault).get(id);
  if (!n) return;
  n.parents.forEach((p) => removeDown(vault, p, id));
  fs.unlinkSync(path.join(vault, id + '.md'));
}

// 複数のグループを一つに統合（中身＝子・印を target に集め、ほかは消す）
function mergeGroups(vault, ids, target) {
  const notes0 = loadAll(vault);
  const t = notes0.get(target);
  if (!t || !t.isGroup) throw new Error('統合先がグループではありません');
  const srcs = [...new Set(ids)].filter((x) => x !== target && notes0.get(x) && notes0.get(x).isGroup && x !== 'index');
  for (const s of srcs) if (descendantsOf(notes0, s).has(target)) throw new Error('統合先が、統合するグループの中にあります');
  backup(vault);
  for (const s of srcs) {
    const notes = loadAll(vault);
    const src = notes.get(s);
    const marksDown = src.lines.slice(downAt(src.lines, backAt(src.lines)) + 1, backAt(src.lines)).filter((l) => l.includes('.md#'));
    for (const x of notes.values()) {
      if (x.id === s || !x.parents.includes(s)) continue;
      setParents(vault, x.id, [...new Set(x.parents.map((p) => (p === s ? target : p)))].filter((p) => p !== x.id));
    }
    rewriteMarkGroup(vault, s, target);
    const tp = path.join(vault, target + '.md');
    const tn = parse(target, fs.readFileSync(tp, 'utf8'));
    for (const l of marksDown) if (!tn.lines.includes(l)) {
      const lines = [...tn.lines];
      const b = backAt(lines);
      const d = downAt(lines, b);
      if (d === null) { lines.splice(Math.min(b, lines.length), 0, 'down:', l, ''); } else { let e = b; while (e - 1 > d && !lines[e - 1].trim()) e--; lines.splice(e, 0, ...(e - 1 > d && !lines[e - 1].includes('#') ? [''] : []), l); }
      writeLines(tp, normalizeEnd(lines)); tn.lines = lines;
    }
    // 本文の中のリンクも付け替える
    for (const x of loadAll(vault).values()) {
      if (x.id === s) continue;
      const lines = x.lines.map((l, k) => (l.includes(`](${s}.md)`) && !inMeta(x.lines, k) ? l.split(`[${src.title}](${s}.md)`).join(`[${t.title}](${target}.md)`) : l));
      if (lines.join('\n') !== x.lines.join('\n')) writeLines(path.join(vault, x.id + '.md'), lines);
    }
    deleteGroupFile(vault, s);
  }
}

// グループを解体（子は元の親へ・印は親のグループへ（親が index だけなら外れる））
function dissolveGroups(vault, ids) {
  backup(vault);
  for (const id of ids) {
    const notes = loadAll(vault);
    const g = notes.get(id);
    if (!g || !g.isGroup || id === 'index') continue;
    const ps = g.parents.filter((p) => notes.has(p));
    const up = ps.length ? ps : ['index'];
    for (const x of notes.values()) {
      if (x.id === id || !x.parents.includes(id)) continue;
      setParents(vault, x.id, [...new Set(x.parents.flatMap((p) => (p === id ? up : [p])))].filter((p) => p !== x.id));
    }
    const marksDown = g.lines.slice((downAt(g.lines, backAt(g.lines)) ?? -1) + 1, backAt(g.lines)).filter((l) => l.includes('.md#'));
    const real = up.find((p) => p !== 'index');
    rewriteMarkGroup(vault, id, real || null);
    if (real) {
      const rp = path.join(vault, real + '.md');
      const rn = parse(real, fs.readFileSync(rp, 'utf8'));
      const lines = [...rn.lines];
      const b = backAt(lines);
      const d = downAt(lines, b);
      for (const l of marksDown) if (!lines.includes(l)) {
        if (downAt(lines, backAt(lines)) === null) lines.splice(Math.min(backAt(lines), lines.length), 0, 'down:', l, '');
        else { let e = backAt(lines); while (e - 1 > downAt(lines, e) && !lines[e - 1].trim()) e--; lines.splice(e, 0, l); }
      }
      void b; void d;
      writeLines(rp, normalizeEnd(lines));
    }
    deleteGroupFile(vault, id);
  }
}

function addParents(vault, ids, target, move) {
  const notes = loadAll(vault);
  const sub = new Set();
  ids.forEach((i) => descendantsOf(notes, i).forEach((x) => sub.add(x)));
  if (sub.has(target)) throw new Error('自分の中には入れられません');
  backup(vault);
  for (const id of ids) {
    const n = notes.get(id);
    if (!n || id === 'index') continue;
    setParents(vault, id, move ? [target] : [...new Set([...n.parents, target])]);
  }
}

function renameNote(vault, id, title) {
  const t = String(title).trim().replace(/[[\]\n]/g, '');
  if (!t) throw new Error('題が空です');
  const p = path.join(vault, id + '.md');
  const n = parse(id, fs.readFileSync(p, 'utf8'));
  if (n.titleAt < 0 || t === n.title) return;
  if (n.isGroup) assertGroupName(loadAll(vault), t, id);
  const lines = [...n.lines];
  lines[n.titleAt] = '# ' + t;
  writeLines(p, normalizeEnd(lines));
  relabelLinks(vault, id, n.title, t);
}

function makeGroup(vault, { title, parents = ['index'], members = [] }) {
  backup(vault);
  const gid = createNote(vault, { title, parents: parents.length ? parents : ['index'], isGroup: true });
  const notes = loadAll(vault);
  const sub = new Set();
  members.forEach((i) => descendantsOf(notes, i).forEach((x) => sub.add(x)));
  if (sub.has(gid)) throw new Error('自分の中には作れません');
  for (const id of members) {
    const n = notes.get(id);
    if (n && id !== 'index') setParents(vault, id, [gid]);
  }
  return gid;
}

// リンクを入れるときの探し先: 題・印・（本文）。q が空なら、このノートの印と新しいノート
function searchTargets(vault, q, currentId) {
  const words = String(q).toLowerCase().split(/\s+/).filter(Boolean);
  const notes = [...loadAll(vault).values()].filter((n) => n.id !== 'index').sort((a, b) => (a.id < b.id ? 1 : -1));
  const out = [];
  const hit = (s) => words.every((w) => s.toLowerCase().includes(w));
  if (!words.length) {
    if (currentId && notes.some((n) => n.id === currentId)) marksOf(vault, currentId).forEach((m) => out.push({ kind: 'mark', id: currentId, title: notes.find((n) => n.id === currentId).title, mark: m.text }));
    notes.filter((n) => n.id !== currentId).slice(0, 15).forEach((n) => out.push({ kind: 'note', id: n.id, title: n.title, isGroup: n.isGroup }));
    return out;
  }
  for (const n of notes) {
    if (hit(n.title)) out.push({ kind: 'note', id: n.id, title: n.title, isGroup: n.isGroup });
    for (const m of marksOf(vault, n.id)) if (hit(m.text)) out.push({ kind: 'mark', id: n.id, title: n.title, mark: m.text });
    if (out.length > 60) break;
  }
  return out.slice(0, 40);
}

function linkFor(item) {
  return item.kind === 'mark' ? `[${markLabel(item.mark)}](${item.id}.md#${anchorOf(item.mark)})` : `[${item.title}](${item.id}.md)`;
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

module.exports = { loadAll, readNote, saveNote, createNote, setParents, listAll, search, today, defaultVault, ensureIndex, markToGroup, marksOf, mergeGroups, dissolveGroups, addParents, renameNote, makeGroup, searchTargets, linkFor, anchorOf };
