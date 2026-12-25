import { pressEnd } from './keys.mjs'
import assert from 'node:assert/strict'

// Drive the real editor and CCP. Never inject a result into the editor.
export function checkBuild({ card, boot, edit, quit, volume, sha, s, run, editorKey }) {
  const img = card.slice(),
    work = volume(img, 'WORK'),
    basic = volume(img, 'BASIC')
  const m = boot(img)
  const status = []
  m.mvWatch = (pc) => {
    const cpu = m.cpu.cpu
    if (pc === 5 && cpu.c === 108) status.push(cpu.d * 256 + cpu.e)
  }
  function cursor(p) {
    return p.read(s.CURSOR) + 256 * p.read(s.CURSOR + 1) - s.TEXTBASE
  }
  function build(p, pattern, keys = '', code = 0) {
    const from = p.output.length
    p.type('\x02' + keys)
    p.runUntil(() => editorKey(p) || p.ready(), 300e6, 'compiler return')
    const out = p.text(from)
    assert.equal(p.pc, s.EDKEY, out.slice(-400))
    assert.match(out.split('\r\n').at(-1), pattern)
    assert.equal(p.read(s.BUILDERR), code, out.slice(-300))
    edit(p, ' ')
    return out
  }
  edit(m, 'BASE\r')
  edit(m, '10 PRINT 42')
  edit(m, '\x02\r')
  assert.equal(m.read(s.DIRTY), 1)
  assert.equal(work.list().length, 0)
  build(m, /COM WRITTEN/, 'B:TRIAL.BAS\r')
  assert.equal(cursor(m), 11)
  const good = sha(work.read('TRIAL.COM'))
  assert.match(m.screen()[0], /B:TRIAL.BAS/)
  edit(m, '\r\r10 PRINT 7')
  build(m, /LINE NUMBERS MUST ASCEND/, '', 3)
  assert.equal(cursor(m), 16)
  assert.equal(sha(work.read('TRIAL.COM')), good)
  edit(m, '\x19')
  edit(m, '900 A=')
  const reply = build(m, /SYNTAX ERROR IN 900/, '', 1)
  assert.equal(cursor(m), 17)
  assert.equal(sha(work.read('TRIAL.COM')), good)
  pressEnd(m, s)
  edit(m, '7:PRINT A')
  build(m, /COM WRITTEN/)
  assert.notEqual(sha(work.read('TRIAL.COM')), good)
  assert.deepEqual(status, [0, 0xff00, 0xff00, 0])
  run(m, /42\s+7/)
  build(m, /COM WRITTEN/)
  quit(m)
  assert.match(m.command('B:TRIAL'), /42\s+7/)
  // Replay the old response after the source changed.
  const stale = reply.match(/A:BASIC>(BASE B:TRIAL\.BAS [^\r]+)/)[1]
  const mark = m.output.length
  m.type(stale + '\r')
  m.expect(/Source changed/, { from: mark })
  edit(m, ' ')
  assert.equal(cursor(m), 0)
  quit(m)
  edit(m, 'BASE TIMES\r')
  edit(m, '\x13B:TIMES.BAS\r')
  build(m, /COM WRITTEN/)
  assert.equal(
    sha(work.read('TIMES.COM')),
    '516ee501be1f3deb32d1f3598351003ad8f040ed543fd0a5e18343c68c24147f',
  )
  quit(m)
  console.log('Native return, correction, changed source and TIMES passed')
  // A pending command replayed against changed text cannot publish.
  const command = reply.match(/A:BASIC>(BASEC B:TRIAL\.BAS [^\r]+)/)[1]
  const compiled = sha(work.read('TRIAL.COM'))
  const start = m.output.length
  m.type(command + '\r')
  m.expect(/Source changed/, { from: start })
  edit(m, ' ')
  assert.equal(sha(work.read('TRIAL.COM')), compiled)
  quit(m)

  // A reserved output stem must not replace the running tools.
  const reserved = card.slice(), tools = volume(reserved, 'BASIC')
  const q = boot(reserved)
  edit(q, 'BASE\r')
  edit(q, '10 END')
  build(q, /OUTPUT IS READ-ONLY/, 'BASE.BAS\r', 5)
  assert.equal(sha(tools.read('BASE.COM')), sha(basic.read('BASE.COM')))
  // Ctrl-B rereads two records. A mismatched copy must stay in edit.
  const bad = card.slice(), other = volume(bad, 'BASIC')
  const damaged = other.read('BASE.COM')
  damaged[158 * 128] ^= 1
  other.write('BASE.COM', damaged)
  const r = boot(bad)
  edit(r, 'BASE\r')
  edit(r, '10 END')
  build(r, /FILE I\/O/)
  assert.equal(r.read(s.DIRTY), 1)
  for (
    const [missing, pattern, code] of [
      [null, /NOT IMPLEMENTED/, 2],
      ['BASEC.RTL', /BASEC.RTL NOT FOUND/, 6],
      ['BASEC.COM', /No BASEC.COM/, 0],
    ]
  ) {
    const trial = card.slice(), disk = volume(trial, 'BASIC')
    if (missing) disk.erase(missing)
    const p = boot(trial)
    edit(p, 'BASE\r')
    edit(p, '10 REM START\r20 LIST')
    const before = cursor(p)
    build(p, pattern, missing === 'BASEC.COM' ? '' : 'B:TEST.BAS\r', code)
    assert.equal(cursor(p), missing ? before : 16)
    assert.equal(p.read(s.DIRTY), missing === 'BASEC.COM' ? 1 : 0)
  }
  const full = img.slice(), disk = volume(full, 'WORK')
  const previous = sha(disk.read('TRIAL.BAS'))
  disk.write('FILL.DAT', new Uint8Array(disk.freeBytes()))
  const p = boot(full)
  edit(p, 'BASE B:TRIAL.BAS\r')
  pressEnd(p, s)
  edit(p, '3')
  const out = build(p, /FILE I\/O/)
  assert(!out.includes('A:BASIC>'))
  assert.equal(p.read(s.DIRTY), 1)
  assert.equal(sha(disk.read('TRIAL.BAS')), previous)
  assert.deepEqual(basic.verify(), [])
  console.log('Unsupported feature, absent tools and failed save passed')
}
