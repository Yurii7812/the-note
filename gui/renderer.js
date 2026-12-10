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

// ---------------------------------------------------------------- グループを編集（同じ下書きをツリーとテキストで編集）
let gBase='', gModel=new Map(), gMode='visual', gSel=null, gDrag=null, gBusy=false;
const gClosed=new Set();
const gSay=m=>{ $('gstatus').textContent=m; };
const gKey=(id,p)=>JSON.stringify([id,p]);
function gParse(text) {
  const map=new Map(), stack=[], names=new Map();
  for(const raw of text.split(/\r?\n/)) {
    const b=raw.trim(); if(!b||b.startsWith('#')) continue;
    const ind=raw.match(/^[ \t]*/)[0].replace(/\t/g,'  ').length,d=ind/2;
    if(ind%2||d>stack.length) throw Error('字下げは半角スペース2つ単位: '+b);
    stack.length=d;
    const m=b.match(/^(.*?)\s*〔(\d{14})〕$/), name=m?m[1].trim():b,id=m?m[2]:'new:'+name;
    if(!name||/[\[\]〔〕]/.test(name)|| (m&&!all.some(n=>n.id===id&&n.isGroup))) throw Error('使えないグループ行: '+b);
    if((names.has(name)&&names.get(name)!==id)||(map.has(id)&&map.get(id).name!==name)) throw Error('グループ名またはIDが重複: '+name);
    names.set(name,id);
    if(!map.has(id)) map.set(id,{id,name,parents:new Set()});
    map.get(id).parents.add(d?stack[d-1]:'index'); stack.push(id);
  }
  const visiting=new Set(),done=new Set();
  function visit(id) {
    if(id==='index'||done.has(id)) return;
    if(visiting.has(id)) throw Error('所属が循環しています: '+map.get(id).name);
    visiting.add(id); for(const p of map.get(id).parents) visit(p); visiting.delete(id); done.add(id);
  }
  for(const id of map.keys()) visit(id);
  return map;
}
function gSerialize() {
  const seen=new Set(),out=[];
  function walk(p,d) {
    for(const n of gModel.values()) if(n.parents.has(p)) {
      out.push('  '.repeat(d)+n.name+(n.id.startsWith('new:')?'':'  〔'+n.id+'〕'));
      if(!seen.has(n.id)){seen.add(n.id);walk(n.id,d+1);}
    }
  }
  walk('index',0);
  return out.join('\n');
}
const gText=()=>gMode==='text'?$('gtext').value:gSerialize();
const gKids=p=>[...gModel.values()].filter(n=>n.parents.has(p));
const gName=id=>id==='index'?'最上位':(gModel.get(id)||{}).name||id;
function gNameCheck(name,except) {
  if(!name||name.startsWith('#')||/[\[\]〔〕\r\n]/.test(name)||['index','日記','トピックインデックス'].includes(name)) throw Error('使えないグループ名です');
  if([...gModel.values()].some(n=>n.id!==except&&n.name===name)||all.some(n=>n.isGroup&&n.id!==except&&n.title.trim()===name)) throw Error('同じ名前のグループが既にあります: '+name);
}
function gCanMove(id,p) {
  if(id===p) return false;
  const visited=new Set();
  function up(x){if(x===id)return true;if(x==='index'||visited.has(x))return false;visited.add(x);return [...(gModel.get(x)||{parents:[]}).parents].some(up);}
  return !up(p);
}
function renderGroups() {
  if(gMode!=='visual') return;
  const q=$('gq').value.trim().toLowerCase(),out=[],seen=new Set();
  const row=(n,parent,d,trail,root=false)=>{
    const key=gKey(n.id,parent),has=gKids(n.id).length,sel=gSel&&gSel.id===n.id&&gSel.parent===parent;
    out.push('<div class="grow '+(root?'groot ':'')+(sel?'gselected':'')+'" data-gid="'+esc(n.id)+'" data-parent="'+esc(parent)+'" draggable="'+(!root)+'" tabindex="0" style="--depth:'+d+'">'
      +'<button data-act="toggle" aria-label="展開・折りたたみ">'+(root?'':has?(gClosed.has(key)?'▸':'▾'):'·')+'</button>'
      +'<span aria-hidden="true">'+(root?'▤':'▣')+'</span><span class="gname">'+esc(n.name)+(q&&!root?'<span class="gpath">　'+esc(trail)+'</span>':'')+'</span>'
      +(!root&&n.parents.size>1?'<span class="gcount">↗ '+n.parents.size+'</span>':'')
      +'<button data-act="new" title="下位グループを作る" aria-label="下位グループを作る">＋</button>'
      +(!root?'<button data-act="more" title="操作" aria-label="操作">⋯</button>':'')+'</div>');
  };
  function walk(p,d,trail) {
    for(const n of gKids(p)) {
      const alias=seen.has(n.id);
      if(!q||(n.name+' '+trail).toLowerCase().includes(q))row(n,p,q?0:d,trail);
      if(!alias&&(q||!gClosed.has(gKey(n.id,p)))) {seen.add(n.id);walk(n.id,d+1,trail+' › '+n.name);}
    }
  }
  row({id:'index',name:'index（最上位）',parents:new Set()},'',0,'',true);walk('index',0,'index');
  $('glist').innerHTML=out.join('');
  const n=gSel&&gModel.get(gSel.id);
  if(!n){$('gdetail').innerHTML='<span class="hint">行を選ぶと操作できます。＋で下位グループを作ります。</span>';return;}
  const b=(a,t,cl='')=>'<button data-act="'+a+'" class="'+cl+'">'+t+'</button>';
  $('gdetail').innerHTML='<b>'+esc(n.name)+'</b>　<span class="hint">所属：'+esc([...n.parents].map(gName).join('、'))+'</span><div class="gactions">'
    +b('rename','名前変更')+b('move','移動')+b('add','別の親にも所属')+(n.parents.size>1?b('detach','この所属を解除'):'')+b('dissolve','解体','danger')+'</div>';
}
function gChanged(){renderGroups();gSay('未反映の変更があります');}
async function gNew(parent) {
  const t=await ask('グループ名'); if(!t)return;
  gNameCheck(t,null);const id='new:'+t;gModel.set(id,{id,name:t,parents:new Set([parent])});gSel={id,parent};gChanged();
}
function gPick(id,label) {
  return modal('<h3>'+esc(label)+'</h3><input id="v" type="search" placeholder="グループを検索"><div id="l" class="list"></div><div class="btns"><button id="no">やめる</button></div>',(b,done)=>{
    const i=b.querySelector('#v'),l=b.querySelector('#l');
    const choices=[{id:'index',name:'index（最上位）'},...gModel.values()].filter(x=>gCanMove(id,x.id));
    function draw(){const q=i.value.trim().toLowerCase();l.innerHTML=choices.filter(x=>x.name.toLowerCase().includes(q)).map(x=>'<div class="item" data-id="'+esc(x.id)+'">'+esc(x.name)+'</div>').join('');}
    draw();i.focus();i.oninput=draw;l.onclick=e=>{const x=e.target.closest('[data-id]');if(x)done(x.dataset.id);};b.querySelector('#no').onclick=()=>done(null);i.onkeydown=e=>{if(e.key==='Escape')done(null);};
  });
}
function gMove(id,from,to,add) {
  if(gBusy)return;
  if(!gCanMove(id,to))throw Error('自分の下には移せません');
  const n=gModel.get(id);if(!n)return;
  if(!add&&from!==to)n.parents.delete(from);
  n.parents.add(to);gSel={id,parent:to};gChanged();
}
async function gAction(a,id,parent) {
  if(gBusy)return;
  try{
    if(a==='new'){await gNew(id);return;}
    const n=gModel.get(id);if(!n)return;
    if(a==='rename'){
      const t=await ask('新しい名前',n.name);if(!t||t===n.name)return;gNameCheck(t,id);
      if(id.startsWith('new:')){const next='new:'+t;gModel.delete(id);n.id=next;gModel.set(next,n);for(const x of gModel.values())if(x.parents.delete(id))x.parents.add(next);gSel={id:next,parent};}
      n.name=t;gChanged();
    }else if(a==='move'||a==='add'){
      const to=await gPick(id,a==='move'?'移動先':'追加する所属先');if(to)gMove(id,parent,to,a==='add');
    }else if(a==='detach'&&n.parents.size>1){n.parents.delete(parent);gSel=null;gChanged();}
    else if(a==='dissolve'){
      for(const x of gModel.values())if(x.parents.delete(id))for(const p of n.parents)if(p!==x.id)x.parents.add(p);
      gModel.delete(id);gSel=null;gChanged();
    }
  }catch(e){gSay(e.message);}
}
$('glist').addEventListener('click',e=>{
  const row=e.target.closest('[data-gid]');if(!row)return;const id=row.dataset.gid,p=row.dataset.parent,a=e.target.closest('[data-act]')?.dataset.act;
  if(a==='toggle'){const k=gKey(id,p);if(gClosed.has(k))gClosed.delete(k);else gClosed.add(k);renderGroups();return;}
  gSel={id,parent:p};renderGroups();if(a==='new')gAction('new',id,p);
});
$('glist').addEventListener('dblclick',e=>{const row=e.target.closest('[data-gid]');if(row&&row.dataset.gid!=='index'&&!e.target.closest('button'))gAction('rename',row.dataset.gid,row.dataset.parent);});
$('glist').addEventListener('dragstart',e=>{const row=e.target.closest('[data-gid]');if(!row||row.dataset.gid==='index'||gBusy){e.preventDefault();return;}gDrag={id:row.dataset.gid,parent:row.dataset.parent};e.dataTransfer.setData('text/plain',gDrag.id);e.dataTransfer.effectAllowed='copyMove';});
$('glist').addEventListener('dragover',e=>{const row=e.target.closest('[data-gid]');if(!row||!gDrag||!gCanMove(gDrag.id,row.dataset.gid))return;e.preventDefault();e.dataTransfer.dropEffect=e.ctrlKey||e.metaKey?'copy':'move';document.querySelectorAll('.gdrop').forEach(x=>x.classList.remove('gdrop'));row.classList.add('gdrop');});
$('glist').addEventListener('drop',e=>{const row=e.target.closest('[data-gid]');if(!row||!gDrag)return;e.preventDefault();try{gMove(gDrag.id,gDrag.parent,row.dataset.gid,e.ctrlKey||e.metaKey);}catch(er){gSay(er.message);}gDrag=null;});
$('glist').addEventListener('dragend',()=>{gDrag=null;document.querySelectorAll('.gdrop').forEach(x=>x.classList.remove('gdrop'));});
$('gdetail').addEventListener('click',e=>{const a=e.target.closest('[data-act]');if(a&&gSel)gAction(a.dataset.act,gSel.id,gSel.parent);});
$('gnew').onclick=()=>gAction('new','index','');
$('gq').oninput=renderGroups;
function gSwitch(mode) {
  if(gBusy||mode===gMode)return;
  try{if(mode==='text')$('gtext').value=gSerialize();else gModel=gParse($('gtext').value);}
  catch(e){gSay(e.message);return;}
  gMode=mode;$('gvisualpane').hidden=mode!=='visual';$('gtextpane').hidden=mode!=='text';
  $('gvisual').setAttribute('aria-pressed',String(mode==='visual'));$('gtextmode').setAttribute('aria-pressed',String(mode==='text'));
  if(mode==='visual')renderGroups();else $('gtext').focus();
}
$('gvisual').onclick=()=>gSwitch('visual');$('gtextmode').onclick=()=>gSwitch('text');
$('gtext').oninput=()=>gSay('未反映の変更があります');
$('gtext').onkeydown=e=>{if(e.key==='Tab'&&!e.shiftKey){e.preventDefault();const t=$('gtext');t.setRangeText('  ',t.selectionStart,t.selectionEnd,'end');gSay('未反映の変更があります');}};
$('editgroups').onclick=async()=>{if(editing)return;try{if(dirty)await save();gBase=await window.tn.groupTreeDump();gModel=gParse(gBase);gSel=null;$('gq').value='';$('gtext').value=gBase;show('groups');gSay('');renderGroups();}catch(e){gSay(e.message);status(e.message);}};
async function gClose(){if(gBusy)return false;if(gText()!==gBase&&!await sure('未反映の変更を破棄しますか？'))return false;show(cur?'note':'empty');renderTree();if(cur)await openNote(cur.id);return true;}
$('gdone').onclick=gClose;
async function gApply(){
  if(gBusy)return;gBusy=true;$('gapply').disabled=true;$('gtext').readOnly=true;
  try{
    const text=gText();let r=await window.tn.groupTreeApply(gBase,text,false);
    if(r.confirm){if(!await sure('次のグループを解体します（子と印は親へ）：'+r.confirm.join('、')))return;r=await window.tn.groupTreeApply(gBase,text,true);}
    gBase=r.text;all=await window.tn.list();if(cur&&!all.some(n=>n.id===cur.id)){cur=null;dirty=false;}gModel=gParse(gBase);$('gtext').value=gBase;gSel=null;await refreshList();gSay(r.message);
  }catch(e){gSay(e.message);}finally{gBusy=false;$('gapply').disabled=false;$('gtext').readOnly=false;}
}
$('gapply').onclick=gApply;

// ---------------------------------------------------------------- 配線
$('title').addEventListener('input', touch);
$('text').addEventListener('input', touch);
window.addEventListener('beforeunload', () => { if (dirty) save(); });
$('tree').addEventListener('click', (e) => {
  const tw = e.target.closest('[data-tw]');
  if (tw) { const id = tw.dataset.tw; if (open.has(id)) open.delete(id); else open.add(id); renderTree(); e.stopPropagation(); return; }
  const r = e.target.closest('[data-id]');
  if (r) { const id=r.dataset.id,line=Number(r.dataset.line)||0; if(editing){gClose().then(ok=>{if(ok)openNote(id,line);});}else openNote(id,line); }
});
$('rel').addEventListener('click', (e) => { const a = e.target.closest('[data-go]'); if (a) openNote(a.dataset.go); });
$('today').addEventListener('click', async () => {
  if(editing && !await gClose()) return;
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
  if (mod && e.key === 's') { e.preventDefault(); if(editing)gApply();else save(); }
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
