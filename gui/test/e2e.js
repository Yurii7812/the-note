// 画面の操作試験（THE_NOTE_E2E=このファイル electron . で動く。窓は出ない）
const fs = require('fs');
const path = require('path');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
module.exports = async (win, vault) => {
  const ev = (js) => win.webContents.executeJavaScript(js);
  const fail = [];
  const ok = (c, m) => { if (!c) fail.push(m); };
  await sleep(500);
  await ev("document.getElementById('today').click()"); await sleep(600);
  ok(await ev("!document.getElementById('note').hidden"), '今日の日記が開く');
  const today = new Date(); const ds = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`;
  ok(await ev("document.getElementById('title').value") === ds, '題は今日の日付');
  await ev("(() => { const t = document.getElementById('text'); t.value = '朝はりんごを食べた\\n\\n### 印のテスト\\n理由'; t.dispatchEvent(new Event('input')); })()");
  await sleep(1400);
  const f = fs.readdirSync(vault).filter((x) => /^\d{14}\.md$/.test(x)).map((x) => fs.readFileSync(path.join(vault, x), 'utf8')).find((t) => t.includes('りんご'));
  ok(f && f.includes('### 印のテスト'), '書いたものがファイルに保存される');
  // 検索
  await ev("(() => { const q = document.getElementById('q'); q.value = 'りんご'; q.dispatchEvent(new Event('input')); })()"); await sleep(500);
  ok(await ev("document.querySelectorAll('#tree .hit').length") === 1, '検索で本文の行が出る');
  await ev("document.querySelector('#tree .hit').click()"); await sleep(400);
  // 新しいノート → 題を直す
  await ev("(() => { const q = document.getElementById('q'); q.value = ''; q.dispatchEvent(new Event('input')); })()");
  await ev("document.getElementById('new').click()"); await sleep(700);
  await ev("(() => { const t = document.getElementById('title'); t.value = '友達のノート'; t.dispatchEvent(new Event('input')); })()"); await sleep(1400);
  ok(fs.readdirSync(vault).some((x) => /^\d{14}\.md$/.test(x) && fs.readFileSync(path.join(vault, x), 'utf8').includes('# 友達のノート')), '新しいノートの題が保存される');
  // 外（CUI など）からの変更が画面に出る
  const id = await ev("document.querySelector('#tree .row.sel') ? document.querySelector('#tree .row.sel').dataset.id : ''");
  ok(id, '選んでいるノートがある');
  const p = path.join(vault, id + '.md');
  fs.writeFileSync(p, fs.readFileSync(p, 'utf8').replace(/\n*$/, '\n外から追記\n'));
  await sleep(900);
  ok((await ev("document.getElementById('text').value")).includes('外から追記'), 'CUI など外からの変更が画面に反映される');
  return fail.length ? fail.join('\n') : 'ok';
};
