// 作る: dist/main（Electron の本体と preload）と dist/renderer（画面）
import { build } from 'esbuild'
import { cpSync, mkdirSync } from 'node:fs'
mkdirSync('dist/renderer', { recursive: true })
await build({ entryPoints: ['src/main/main.ts'], outfile: 'dist/main/main.cjs', bundle: true, platform: 'node', format: 'cjs', external: ['electron'], logLevel: 'warning' })
await build({ entryPoints: ['src/main/preload.ts'], outfile: 'dist/main/preload.cjs', bundle: true, platform: 'node', format: 'cjs', external: ['electron'], logLevel: 'warning' })
await build({ entryPoints: ['src/renderer/app.ts'], outfile: 'dist/renderer/app.js', bundle: true, platform: 'browser', format: 'iife', logLevel: 'warning' })
for (const f of ['index.html', 'style.css']) cpSync('src/renderer/' + f, 'dist/renderer/' + f)
