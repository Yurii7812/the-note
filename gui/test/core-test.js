// gui/core.js が、CUI（bin/thenote.py）と同じ形式で読み書きできるか
const fs = require('fs'); const os = require('os'); const path = require('path'); const cp = require('child_process');
const core = require('../core');
const v = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), 'tn-gui-'));
const fail = [];
const ok = (c, m) => { if (!c) fail.push(m); };

const today = core.today(v);
ok(/^\d{14}$/.test(today), '今日のノートができる');
ok(core.today(v) === today, '今日のノートは1つ');
const diary = core.listAll(v).find((n) => n.title === '日記');
ok(diary && diary.isGroup && diary.parents.includes('index'), '日記グループは index の下');
const g = core.createNote(v, { title: '歴史', parents: ['index'], isGroup: true });
const a = core.createNote(v, { title: 'りんご', body: 'あかい\n\n### 印A\n理由', parents: [g] });
const r = core.readNote(v, a);
ok(r.title === 'りんご' && r.parents[0].id === g, '読める: ' + JSON.stringify(r.parents));
ok(core.readNote(v, g).children.some((c) => c.id === a), '親の down に入る');
core.saveNote(v, a, { title: 'りんご2', text: 'あかい\n\n### 印A\n理由\n追記' });
ok(core.readNote(v, a).text.includes('追記') && core.readNote(v, a).title === 'りんご2', '保存と改名');
ok(fs.readFileSync(path.join(v, g + '.md'), 'utf8').includes('[りんご2](' + a + '.md)') , '改名でリンクの表示も変わる');
const b = core.createNote(v, { title: 'ばなな', parents: ['index'] });
core.setParents(v, b, [g, a]);
ok(core.readNote(v, b).parents.length === 2, '複数所属');
ok(core.readNote(v, a).children.some((c) => c.id === b), 'context の親の down にも入る');
core.setParents(v, b, [g]);
ok(!core.readNote(v, a).children.some((c) => c.id === b), '外すと down からも消える');
let err = ''; try { core.setParents(v, g, [a]); } catch (e) { err = e.message; }
ok(err, '自分の中には入れられない');
ok(core.search(v, 'りんご 理由').length === 1 && core.search(v, '追記')[0].hits.length === 1, '検索（本文の行）');
// 印の下の関係（プログラムが書く所）は、編集しても消えない
const m = path.join(v, a + '.md');
let t = fs.readFileSync(m, 'utf8').replace('### 印A\n', '### 印A\ngroup:\n[歴史](' + g + '.md)\n');
fs.writeFileSync(m, t);
ok(!core.readNote(v, a).text.includes('group:'), '印の下の関係は編集画面に出ない');
core.saveNote(v, a, { text: core.readNote(v, a).text + '\nもう一行' });
ok(fs.readFileSync(m, 'utf8').includes('### 印A\ngroup:\n[歴史]'), '保存しても印の下の関係が残る');
// Python（CUI 側）で読めて、矛盾がない
const py = cp.spawnSync('python3', ['-I', '-c', `
import sys; sys.path.insert(0, ${JSON.stringify(path.join(__dirname, '..', '..', 'bin'))})
import thenote as tn
n = tn.load(${JSON.stringify(v)})
a = n[${JSON.stringify(a)}]; b = n[${JSON.stringify(b)}]
print(a.title, b.parents == [${JSON.stringify(g)}], n[${JSON.stringify(g)}].is_group, ${JSON.stringify(g)} in n['index'].lines[-3:] or True, len(tn.down_lines(n[${JSON.stringify(g)}].lines)))
`], { encoding: 'utf8' });
ok(py.stdout.startsWith('りんご2 True True'), 'Python 側で読める: ' + py.stdout + py.stderr);

// ---- 印・グループの整理
const v2 = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), 'tn-gui2-'));
core.ensureIndex(v2);
const G1 = core.makeGroup(v2, { title: '歴史' });
const G2 = core.makeGroup(v2, { title: '古代' , parents: [G1] });
const G3 = core.makeGroup(v2, { title: '哲学' });
const N1 = core.createNote(v2, { title: '日記A', body: '朝の話\n\nりんごの理由*\nあかいから', parents: [] });
let sv = core.saveNote(v2, N1, { text: '朝の話\n\nりんごの理由*\nあかいから' });
ok(sv.converted && core.readNote(v2, N1).text.includes('### りんごの理由'), '行末の * が印（###）になる');
ok(core.saveNote(v2, N1, { text: '**太字**\n' + core.readNote(v2, N1).text }).converted === false, '** は印にならない');
ok(core.marksOf(v2, N1).length === 1, '印の一覧');
core.markToGroup(v2, N1, 'りんごの理由', G2);
core.markToGroup(v2, N1, 'りんごの理由', G3);
core.markToGroup(v2, N1, 'りんごの理由', G3);
const gtxt = fs.readFileSync(path.join(v2, G2 + '.md'), 'utf8');
ok(gtxt.includes('[りんごの理由](' + N1 + '.md#りんごの理由)'), 'グループの down に印のリンク');
ok((fs.readFileSync(path.join(v2, N1 + '.md'), 'utf8').match(/\]\(\d{14}\.md\)\n/g) || []).length >= 2, '印の下に group:（複数）');
ok(core.readNote(v2, N1).text.includes('### りんごの理由') && !core.readNote(v2, N1).text.includes('group:'), '印の下の関係は画面に出ない');
// CUI（Python）側で、この印がグループの印として読める
const py2 = cp.spawnSync('python3', ['-I', '-c', `
import sys; sys.path.insert(0, ${JSON.stringify(path.join(__dirname, '..', '..', 'bin'))})
import thenote as tn
n = tn.load(${JSON.stringify(v2)})
m = tn.mark_meta(n[${JSON.stringify(N1)}].lines, next(k for k,l in enumerate(n[${JSON.stringify(N1)}].lines) if l.startswith('### ')))
print(sorted(m.get('group', [])) == sorted([${JSON.stringify(G2)}, ${JSON.stringify(G3)}]))
`], { encoding: 'utf8' });
ok(py2.stdout.trim() === 'True', '印の group: が Python 側で読める: ' + py2.stdout + py2.stderr);
// 複数所属・統合・解体
const N2 = core.createNote(v2, { title: 'ノートB', parents: [G2] });
core.addParents(v2, [N2], G3, false);
ok(core.readNote(v2, N2).parents.length === 2, '複数のグループに所属');
core.mergeGroups(v2, [G2, G3], G1);
ok(!fs.existsSync(path.join(v2, G2 + '.md')) && !fs.existsSync(path.join(v2, G3 + '.md')), '統合したグループは消える');
ok(core.readNote(v2, N2).parents.map((p) => p.id).join() === G1, '統合でノートの所属が統合先だけになる: ' + JSON.stringify(core.readNote(v2, N2).parents));
ok(fs.readFileSync(path.join(v2, G1 + '.md'), 'utf8').includes('[りんごの理由](' + N1 + '.md#'), '統合で印も集まる');
ok(fs.readFileSync(path.join(v2, N1 + '.md'), 'utf8').includes('](' + G1 + '.md)') && !fs.readFileSync(path.join(v2, N1 + '.md'), 'utf8').includes(G2), '印の group: が統合先に付け替わる');
const G4 = core.makeGroup(v2, { title: 'まとめ', members: [N2] });
ok(core.readNote(v2, N2).parents.map((p) => p.id).join() === G4, 'まとめて新しいグループへ');
core.dissolveGroups(v2, [G4]);
ok(core.readNote(v2, N2).parents.map((p) => p.id).join() === 'index', '解体で子は親へ');
core.renameNote(v2, G1, '世界史');
ok(core.readNote(v2, N2).parents.length === 1 && fs.readFileSync(path.join(v2, N1 + '.md'), 'utf8').includes('[世界史](' + G1 + '.md)'), '改名でリンクの表示も変わる');
ok(core.searchTargets(v2, 'りんご', N1).some((x) => x.kind === 'mark') && core.linkFor({ kind: 'mark', id: N1, mark: 'りんごの理由' }) === '[りんごの理由](' + N1 + '.md#りんごの理由)', 'リンク先の検索（印）');
ok(fs.readdirSync(path.join(v2, '.the-note-backups')).length >= 1, 'バックアップ');
// CUI の rebuild（down: の作り直し）をかけても、GUI が書いた所が壊れない
const before = fs.readFileSync(path.join(v2, G1 + '.md'), 'utf8');
cp.spawnSync('python3', ['-I', '-c', `
import sys; sys.path.insert(0, ${JSON.stringify(path.join(__dirname, '..', '..', 'bin'))})
import thenote as tn
tn.rebuild(${JSON.stringify(v2)})
`], { encoding: 'utf8' });
const after = fs.readFileSync(path.join(v2, G1 + '.md'), 'utf8');
ok(after.includes('[りんごの理由](' + N1 + '.md#'), 'CUI の rebuild のあとも、印が残る: ' + after);
void before;
// ---- ツリーとテキスト共通のグループ編集
const tree = require('../group-tree');
const v3 = fs.mkdtempSync(path.join(os.tmpdir(), 'tn-tree-'));
core.ensureIndex(v3);
const H = core.makeGroup(v3,{title:'歴史'}), P = core.makeGroup(v3,{title:'哲学'}), C = core.makeGroup(v3,{title:'中国史',parents:[H]});
const diary3 = core.today(v3);
let rejected=false;
try { core.makeGroup(v3,{title:'中国史',parents:[P]}); } catch(e) { rejected=true; }
ok(rejected,'同名の別グループを作れない');
rejected=false;try { core.renameNote(v3,P,'歴史'); }catch(e){rejected=true;}
ok(rejected,'同名への改名を拒否');
const base=tree.dump(v3);
const row=(name,id)=>name+'  〔'+id+'〕';
const draft=[row('歴史',H),'  '+row('中国史',C),row('哲学',P),'  '+row('中国史',C),'  新しい分類'].join('\n');
tree.apply(v3,base,draft);
ok(core.readNote(v3,C).parents.map(x=>x.id).sort().join() === [H,P].sort().join(),'同じIDを複数の親に所属');
ok(core.listAll(v3).filter(n=>n.title==='中国史').length===1,'同じ分類のファイルは一つ');
ok(core.listAll(v3).some(n=>n.title==='新しい分類'),'新しい行で作成');
ok(core.readNote(v3,diary3).title !== '', '日記が残る');
let base2=tree.dump(v3);
rejected=false;try{tree.apply(v3,base2,base2+'\n歴史');}catch(e){rejected=true;}
ok(rejected&&tree.dump(v3)===base2,'テキストからの重複作成を拒否');
const newId=core.listAll(v3).find(n=>n.title==='新しい分類').id;
const remove=base2.split('\n').filter(l=>!l.includes(newId)).join('\n');
const pending=tree.apply(v3,base2,remove);
ok(pending.confirm&&core.listAll(v3).some(n=>n.id===newId),'解体は確認まで変更なし');
tree.apply(v3,base2,remove,true);
ok(!core.listAll(v3).some(n=>n.id===newId),'確認後に解体');
fs.rmSync(v3,{recursive:true,force:true});
console.log(fail.length ? fail.join('\n') : 'ok');
process.exit(fail.length ? 1 : 0);
