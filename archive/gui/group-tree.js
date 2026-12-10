'use strict';
const fs = require('fs'), path = require('path'), os = require('os'), core = require('./core');
const editable = n => n.isGroup && n.id !== 'index' && !['日記','トピックインデックス'].includes(n.title);
const file = /^(?:index|\d{14})\.md$/;
function dump(v) {
  const ns=core.loadAll(v), seen=new Set(), out=[];
  function walk(p,d,trail) {
    for (const n of [...ns.values()].filter(n=>editable(n)&&n.parents.includes(p)).sort((a,b)=>b.id.localeCompare(a.id))) {
      if (trail.has(n.id)) continue;
      out.push('  '.repeat(d)+n.title+'  〔'+n.id+'〕');
      if (!seen.has(n.id)) { seen.add(n.id); walk(n.id,d+1,new Set([...trail,n.id])); }
    }
  }
  walk('index',0,new Set(['index']));
  return out.join('\n');
}
function plan(ns, baseline, text) {
  const es=new Map(), names=new Map(), stack=[];
  for (const raw of text.split(/\r?\n/)) {
    const b=raw.trim(); if (!b || b.startsWith('#')) continue;
    const ind=raw.match(/^[ \t]*/)[0].replace(/\t/g,'  ').length, d=ind/2;
    if (ind%2 || d>stack.length) throw Error('字下げは半角スペース2つ単位: '+b);
    stack.length=d;
    const m=b.match(/^(.*?)\s*〔(\d{14})〕$/), t=m?m[1].trim():b, id=m?m[2]:'new:'+t;
    if (!t || /[\[\]〔〕]/.test(t) || (m&&(!ns.has(id)||!editable(ns.get(id))))) throw Error('使えないグループ行: '+b);
    if ([...ns.values()].some(n=>n.isGroup&&n.id!==id&&n.title.trim()===t) || (names.has(t)&&names.get(t)!==id)) throw Error('同じ名前のグループが既にあります: '+t);
    if (es.has(id)&&es.get(id).title!==t) throw Error('同じIDの名前が一致しません: '+t);
    names.set(t,id);
    if (!es.has(id)) es.set(id,{title:t,parents:new Set()});
    es.get(id).parents.add(d?stack[d-1]:'index'); stack.push(id);
  }
  const active=new Set(), done=new Set(), order=[];
  function visit(id) {
    if (id==='index'||done.has(id)) return;
    if (active.has(id)) throw Error('循環した所属: '+es.get(id).title);
    active.add(id); for (const p of es.get(id).parents) visit(p);
    active.delete(id); done.add(id); order.push(id);
  }
  for (const id of es.keys()) visit(id);
  const shown=[...new Set([...baseline.matchAll(/〔(\d{14})〕/g)].map(m=>m[1]))];
  return {es,order,shown,missing:shown.filter(id=>!es.has(id))};
}
const snap=v=>new Map(fs.readdirSync(v).filter(f=>file.test(f)).map(f=>[f,fs.readFileSync(path.join(v,f))]));
const same=(a,b)=>a.size===b.size&&[...a].every(([f,bf])=>b.has(f)&&bf.equals(b.get(f)));
function put(v,f,b) { const p=path.join(v,f), tmp=p+'.gui-tree-tmp'; fs.writeFileSync(tmp,b); try{fs.renameSync(tmp,p);}finally{if(fs.existsSync(tmp))fs.unlinkSync(tmp);} }
function apply(v,baseline,text,yes=false) {
  if(dump(v)!==baseline) throw Error('別の画面で分類が変わりました。開き直してください。');
  const before=snap(v), ns=core.loadAll(v), {es,order,shown,missing}=plan(ns,baseline,text);
  if(missing.length&&!yes) return {confirm:missing.map(id=>ns.get(id).title)};
  if(text===baseline) return {text:baseline,message:'変更はありません'};
  const stage=fs.mkdtempSync(path.join(os.tmpdir(),'tn-group-tree-'));
  try {
    for(const [f,b] of before) fs.writeFileSync(path.join(stage,f),b);
    for(const id of missing) {
      const cur=core.loadAll(stage), n=cur.get(id);
      if(!n) continue;
      const targets=n.parents.length?n.parents:['index'];
      const marks=n.lines.map(l=>l.trim().match(/^\[[^\]]*\]\((\d{14})\.md#([^)]*)\)$/)).filter(Boolean);
      if(core.readNote(stage,id).text.trim() || [...cur.values()].some(x=>x.id!==id&&core.readNote(stage,x.id).text.includes(']('+id+'.md'))) throw Error('本文がある、または本文から参照されるグループは解体できません: '+n.title);
      if(marks.length&&targets.includes('index')) throw Error('印を index に直接移せません: '+n.title);
      if([...cur.values()].some(x=>x.head&&x.lines.slice(x.head[0],x.head[1]).some(l=>l.includes(']('+id+'.md#')))) throw Error('印を親にしたノートが存在します: '+n.title);
      core.dissolveGroups(stage,[id]);
      for(const m of marks) {
        const mark=core.marksOf(stage,m[1]).find(x=>core.anchorOf(x.text)===m[2]);
        if(!mark) throw Error('参照先の印が見つかりません: '+m[2]);
        for(const p of targets) core.markToGroup(stage,m[1],mark.text,p);
      }
    }
    const ids=new Map();
    for(const id of order) if(id.startsWith('new:')) ids.set(id,core.createNote(stage,{title:es.get(id).title,parents:['index'],isGroup:true}));
    const actual=id=>ids.get(id)||id;
    const changes=[];
    for(const id of order) {
      const gid=actual(id), n=core.loadAll(stage).get(gid), e=es.get(id);
      const ps=[...new Set([...e.parents].map(actual).concat(n.parents.filter(p=>p!=='index'&&!shown.includes(p)&&! [...ids.values()].includes(p))))];
      if(ps.slice().sort().join()!==n.parents.slice().sort().join()) changes.push({gid,ps});
    }
    for(const {gid} of changes) core.setParents(stage,gid,[]);
    for(const {gid,ps} of changes) core.setParents(stage,gid,ps);
    for(const id of order) core.renameNote(stage,actual(id),es.get(id).title);
    const after=snap(stage);
    if(!same(before,snap(v))) throw Error('編集中にノートが変わりました。再度お試しください。');
    const backup=path.join(v,'.the-note-backups','gui-tree-'+Date.now());
    fs.mkdirSync(backup,{recursive:true});
    for(const [f,b] of before) fs.writeFileSync(path.join(backup,f),b);
    const touched=[];
    try {
      for(const [f,b] of after) if(!before.has(f)||!before.get(f).equals(b)) { touched.push(f); put(v,f,b); }
      for(const f of before.keys()) if(!after.has(f)){ touched.push(f); fs.unlinkSync(path.join(v,f)); }
    } catch(e) {
      for(const f of touched) { if(before.has(f)) put(v,f,before.get(f)); else if(fs.existsSync(path.join(v,f))) fs.unlinkSync(path.join(v,f)); }
      throw e;
    }
    return {text:dump(v),message:'グループを整理しました'};
  } finally { fs.rmSync(stage,{recursive:true,force:true}); }
}
module.exports={dump,apply,plan};
