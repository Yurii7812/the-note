// 画面の試験（裏で動かす。窓は出さない）。使い方: xvfb-run -a node test/e2e/smoke.mjs 試験用のノートのフォルダ 画像の出力先
import { _electron as electron } from 'playwright-core'
const [vault, shots] = process.argv.slice(2)
const env = { ...process.env, THE_NOTE_VAULT: vault, THE_NOTE_GUI_HIDDEN: '1', THE_NOTE_LANG: process.env.THE_NOTE_LANG || 'ja' }
delete env.WAYLAND_DISPLAY
const app = await electron.launch({ args: ['.', '--ozone-platform=x11'], env })
const w = await app.firstWindow()
const log = []
w.on('console', m => log.push(m.text()))
w.on('pageerror', e => log.push('ERR ' + e.message))
await w.setViewportSize({ width: 1000, height: 760 })
await w.waitForSelector('.cm-content')
await w.waitForTimeout(2500)
const fail = []
const text = async () => w.evaluate(() => document.querySelector('.cm-content').innerText)
const tn = async () => w.evaluate(() => window.__tn())
await w.screenshot({ path: shots + '/1-diary.png' })
const today = new Date().toLocaleDateString('sv')
const d0 = await tn()
if (!d0.doc.includes('diary: ' + today)) fail.push('今日の日記が開かない: ' + d0.cur)
// 書く → 自動保存
await w.keyboard.type('GUI から書いた行')
await w.keyboard.press('Control+l')
await w.keyboard.type('区切りのあと')
const top0 = await w.evaluate(() => document.querySelector('.cm-scroller').scrollTop)
await w.waitForTimeout(4500)
if (Math.abs(await w.evaluate(() => document.querySelector('.cm-scroller').scrollTop) - top0) > 40) fail.push('整えたあとで画面が飛ぶ')
await w.screenshot({ path: shots + '/2-typed.png' })
if (await w.evaluate(() => document.querySelectorAll('.cm-rule').length) === 0) fail.push('--- が線にならない')
const fs = await import('node:fs')
const file = fs.readFileSync(vault + '/' + d0.cur + '.md', 'utf8')
if (!/\n\nGUI から書いた行\n\n---\n\n区切りのあと/.test(file)) fail.push('書いた物・区切りが保存されない（空行のあとの新しい行に）')
// Ctrl+G のメニュー
await w.keyboard.press('Control+g')
await w.waitForTimeout(300)
await w.screenshot({ path: shots + '/3-gmenu.png' })
await w.keyboard.press('i')
await w.waitForTimeout(2500)
await w.screenshot({ path: shots + '/4-index.png' })
// リンクを押して移動 → 戻る
if ((await tn()).cur !== 'index') fail.push('Ctrl+G i で Index が開かない')
const link = await w.$('.cm-link')
if (link) { await link.click(); await w.waitForTimeout(800); await w.screenshot({ path: shots + '/5-link.png' }) } else fail.push('リンクが無い')
await w.keyboard.press('Control+g'); await w.keyboard.press('Backspace')
await w.waitForTimeout(800)
await w.screenshot({ path: shots + '/6-back.png' })
if ((await tn()).cur !== 'index') fail.push('Ctrl+G ⌫ で戻らない: ' + (await tn()).cur)
console.log(JSON.stringify({ fail, log }))
await app.close()
