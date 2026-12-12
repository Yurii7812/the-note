// 整える処理は Vim 本体だけが持つ（docs/GUI.md）。裏で vim -es を1つ動かし続け、Ex のコマンドを送る。
// 1つずつ順に実行する。結果は Vim に JSON でファイルへ書かせて受け取る。
import { spawn, type ChildProcess } from 'node:child_process'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

// Vim の中ではリンク先や YAML が隠れている（画面用）。中身は必ずファイルから読む。ここで返すのは ID だけ
export interface EngineResult { id: string; result?: unknown }

const q = (s: string) => "'" + s.replaceAll("'", "''") + "'"

export class Engine {
  private p: ChildProcess | null = null
  private queue: Promise<unknown> = Promise.resolve()
  private tmp = mkdtempSync(join(tmpdir(), 'the-note-gui-'))

  constructor(private root: string, private vault: string) {}

  private start() {
    if (this.p && this.p.exitCode === null) return this.p
    this.p = spawn('vim', ['-Nu', 'NONE', '-i', 'NONE', '-n', '-es',
      '--cmd', 'set rtp^=' + this.root.replaceAll(' ', '\\ '),
      '--cmd', 'let g:the_note_dir = ' + q(this.vault), '--cmd', 'let g:the_note_mcp = 0',
      '-c', 'runtime plugin/the_note.vim'], { stdio: ['pipe', 'ignore', 'ignore'] })
    this.p.on('exit', () => { this.p = null })
    return this.p
  }

  /** Ex のコマンドを順に実行し、最後に開いているノートの中身を返す */
  run(cmds: string[], timeout = 30000): Promise<EngineResult> {
    const job = this.queue.then(() => this.exec(cmds, timeout))
    this.queue = job.catch(() => undefined)
    return job
  }

  private async exec(cmds: string[], timeout: number): Promise<EngineResult> {
    const out = join(this.tmp, 'out.json')
    rmSync(out, { force: true })
    const p = this.start()
    // 結果（g:the_note_result）があれば一緒に返す
    const tail = `call writefile([json_encode({'id': expand('%:t:r'), 'result': get(g:, 'the_note_result', '')})], ${q(out)})`
    p.stdin!.write(['unlet! g:the_note_result', ...cmds.map(c => 'silent! ' + c), tail, 'silent! %bwipeout!', ''].join('\n'))
    const t = Date.now()
    while (!existsSync(out)) {
      if (Date.now() - t > timeout) { p.kill(); throw new Error('engine timeout') }
      await new Promise(r => setTimeout(r, 10))
    }
    await new Promise(r => setTimeout(r, 5))
    return JSON.parse(readFileSync(out, 'utf8'))
  }

  path(id: string) { return join(this.vault, id + '.md') }

  /** 今日の日記（無ければ作る）。Vim の gj と同じ */
  diary() { return this.run(['TheNoteDiary', 'write']) }
  index() { return this.run(['TheNoteIndex']) }

  /** 書いた中身を Vim 本体で保存し直す（保存の処理で down・backlinks・ほかのノートを整える）。
   * ファイルにそのまま書いてから Vim で開いて保存する（人が Vim で開いて :w するのと同じ） */
  save(id: string, text: string) {
    writeFileSync(this.path(id), text)
    return this.run([`execute 'edit! ' . fnameescape(${q(this.path(id))})`, 'write'])
  }

  /** Vim の関数を呼ぶ（引数は JSON から Vim の値に） */
  call(fn: string, ...args: unknown[]) {
    return this.run([`call ${fn}(${args.map(a => 'json_decode(' + q(JSON.stringify(a)) + ')').join(', ')})`])
  }

  stop() { this.p?.stdin?.end(); this.p = null; rmSync(this.tmp, { recursive: true, force: true }) }
}
