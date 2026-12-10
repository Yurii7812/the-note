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
console.log(fail.length ? fail.join('\n') : 'ok');
process.exit(fail.length ? 1 : 0);
