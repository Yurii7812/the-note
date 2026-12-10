// 画面の操作試験（THE_NOTE_E2E=このファイル electron . で動く。窓は出ない）
const fs = require('fs');
const path = require('path');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
module.exports = async (win, vault) => {
  const ev = (js) => win.webContents.executeJavaScript(js);
  const fail = [];
  const ok = (c, m) => { if (!c) fail.push(m); };
  const files = () => fs.readdirSync(vault).filter((x) => /^\d{14}\.md$/.test(x)).map((x) => [x.slice(0, -3), fs.readFileSync(path.join(vault, x), 'utf8')]);
  const find = (t) => files().find(([, c]) => c.includes(t));
  const click = (sel) => ev(`document.querySelector(${JSON.stringify(sel)}).click()`);
  const typeInto = (sel, v) => ev(`(() => { const t = document.querySelector(${JSON.stringify(sel)}); t.value = ${JSON.stringify(v)}; t.dispatchEvent(new Event('input')); })()`);
  const mouseup = (x, y) => ev(`document.getElementById('text').dispatchEvent(new MouseEvent('mouseup', {clientX: ${x}, clientY: ${y}, bubbles: true}))`);
  await sleep(500);
  ok(require('electron').BrowserWindow.getAllWindows().length === 1, '起動時に開く窓は1つだけ');
  ok(await ev("!!document.querySelector('#tree .row[data-id=\"index\"]')"), '左に index がある');
  ok(await ev("!document.getElementById('new')"), '「新しいノート」のボタンは無い');
  await click('#today'); await sleep(600);
  ok(await ev("!document.getElementById('note').hidden"), '今日のノートが開く');
  // 文章* → 印
  await typeInto('#text', '朝はりんごを食べた\nりんごの話*\nあかいから'); await sleep(1400);
  const m = find('### りんごの話');
  ok(m, '行末の * が印になって保存される');
  ok((await ev("document.getElementById('text').value")).includes('### りんごの話'), '画面の文章も印に変わる');
  // グループを編集 → 作る
  await click('#editgroups'); await sleep(300);
  ok(await ev("!document.getElementById('groups').hidden"), 'グループ編集の画面');
  await click('#gnew'); await sleep(200);
  await typeInto('#v', 'くだもの'); await click('#yes'); await sleep(200);
  ok(!find('# くだもの'), '反映前には保存しない');
  await click('#gtextmode'); await sleep(100);
  ok((await ev("document.getElementById('gtext').value")).includes('くだもの'), 'ツリーの編集がテキストに反映');
  await click('#gvisual'); await sleep(100);
  ok((await ev("document.getElementById('glist').textContent")).includes('くだもの'), 'テキストからツリーに戻る');
  await click('#gapply'); await sleep(800);
  ok(find('# くだもの') && find('# くだもの')[1].includes('type: group') && find('# くだもの')[1].includes('[index](index.md)'), 'グループが作れる（index の下）');
  await click('#gdone'); await sleep(200);
  // 印をクリック → グループに入れる
  const pos = (await ev("document.getElementById('text').value")).indexOf('### りんごの話') + 5;
  await ev(`(() => { const t = document.getElementById('text'); t.focus(); t.setSelectionRange(${pos}, ${pos}); })()`);
  await mouseup(200, 200); await sleep(200);
  ok(await ev("!document.getElementById('menu').hidden && document.querySelectorAll('#menu button').length === 2"), '印をクリックするとメニューが出る');
  await click('#menu [data-a=copy]'); await sleep(300);
  ok((await ev("document.getElementById('status').textContent")).includes('コピー'), 'コピーできる');
  await mouseup(200, 200); await sleep(200);
  await click('#menu [data-a=group]'); await sleep(300);
  await ev("document.querySelector('#l .item[data-id]:not([data-id=index])').click()");
  await click('#yes'); await sleep(900);
  const g = find('# くだもの');
  ok(g && g[1].includes('りんごの話') && g[1].includes('.md#りんごの話'), '印がグループに入る');
  // 範囲選択 → リンクにする（無ければ新しく作る）
  const text = await ev("document.getElementById('text').value");
  const a = text.indexOf('あかい'); 
  await ev(`(() => { const t = document.getElementById('text'); t.focus(); t.setSelectionRange(${a}, ${a + 3}); })()`);
  await mouseup(220, 220); await sleep(200);
  ok(await ev("!document.getElementById('selbtn').hidden"), '範囲選択すると「リンクにする」が出る');
  await click('#selbtn'); await sleep(400);
  await typeInto('#v', '赤色について'); await sleep(500);
  await ev("document.getElementById('v').dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', bubbles: true}))"); await sleep(1500);
  const day = files().find(([, c]) => c.includes('りんごを食べた'));
  const child = find('# 赤色について');
  ok(child && day && day[1].includes(`[あかい](${child[0]}.md)`), '選んだ文字が、新しいノートへのリンクになる: ' + (day && day[1]));
  ok(child && child[1].includes('context:'), '新しいノートは今のノートの子');
  // 外（CUI など）からの変更が画面に反映される
  const p = path.join(vault, day[0] + '.md');
  fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace('\ndown:', '\n外から追記\n\ndown:'));
  await sleep(900);
  ok((await ev("document.getElementById('text').value")).includes('外から追記'), 'CUI など外からの変更が画面に反映される');
  void m;
  return fail.length ? fail.join('\n') : 'ok';
};
