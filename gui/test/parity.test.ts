// Python 版（bin/thenote.py・bin/the-note-browse）と同じ読み方になっているか
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { Note, backLines, blockKey, downLines, tailStart } from '../src/core/note'

const here = new URL('.', import.meta.url).pathname

function dumpTs(dir: string) {
  const out: Record<string, unknown> = {}
  for (const f of readdirSync(dir).sort()) {
    if (!/^(\d{14}|index)\.md$/.test(f)) continue
    const n = new Note(f.slice(0, -3), readFileSync(join(dir, f), 'utf8'))
    out[n.id] = {
      title: n.title, yaml: n.yaml, parents: n.parents, head: n.head, body: n.body, isGroup: n.isGroup,
      tail: tailStart(n.lines), down: downLines(n.lines), back: backLines(n.lines),
      blocks: n.blocks().map(b => ({ k: b.k, name: b.name, lines: b.lines, lo: b.lo, hi: b.hi, key: blockKey(b) })),
    }
  }
  return out
}

function dumpPy(dir: string) {
  return JSON.parse(execFileSync('python3', [join(here, 'dump.py')], { env: { ...process.env, DUMP_DIR: dir }, encoding: 'utf8' }))
}

const FIX: Record<string, string> = {
  'index': '# index\n\ngroup:\n[日記](20000101000001.md)\n',
  '20000101000001': '---\ntype: group\ncheck: on\nchecked: ["a"]\n---\n# 日記\nup:\n[index](index.md)\n\nnote:\n[2000-01-02](20000101000002.md)\n',
  '20000101000002': '---\ndiary: 2000-01-02\n---\n# 2000-01-02\nup:\n[日記](20000101000001.md)\nbacklinks:\n[x](20000101000003.md)\n\n最初の文。続き\n二行目\n\n---\n\n### 名前 A!\nup:\n[日記](20000101000001.md)\n\n本文A [リンク](20000101000003.md#名前-a)\n\n```\n---\n### コードの中\n```\n\n---\n\n### [見える字](20000101000003.md)\n\nリンク名\n\n---\n\n\n',
  '20000101000003': '# 題だけ\n\n本文 Ｆｕｌｌ　全角 %20 Test\n### 途中の印\nfrom:\n[2000-01-02](20000101000002.md)\n\n続き\n\ndown:\n[a](20000101000002.md)\n\nbacklinks:\n[b](20000101000002.md)\n',
  '20000101000004': 'no title line\n---\n\n',
}

describe('Python と同じ読み方', () => {
  it('試験用のノート', () => {
    const d = mkdtempSync(join(tmpdir(), 'tn-parity-'))
    for (const [id, t] of Object.entries(FIX)) writeFileSync(join(d, id + '.md'), t)
    expect(dumpTs(d)).toEqual(dumpPy(d))
  })
  const extra = process.env.THE_NOTE_PARITY_VAULT
  it.skipIf(!extra)('ほかのフォルダ（THE_NOTE_PARITY_VAULT。写しを使う）', () => {
    const ts = dumpTs(extra!) as Record<string, unknown>, py = dumpPy(extra!)
    for (const id of Object.keys(py)) expect([id, ts[id]]).toEqual([id, py[id]])
  })
})
