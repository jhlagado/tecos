import { compilerSource } from '../tools/sources.mjs'
// Run from the BASEC root after building the development card.
import { readFileSync as read } from 'node:fs'
import { createHash } from 'node:crypto'
import { resolve } from 'node:path'
import assert from 'node:assert/strict'
const root = resolve(process.argv[2] ?? '../tecos')
const { Machine, symbolsFromD8 } = await import(root + '/host/machine.mjs')
const { parseContainer, findVolume, volumePayload } = await import(
  root + '/tools/lib/container.mjs'
)
const { CpmVolume } = await import(root + '/tools/lib/cpmfs.mjs')
const rom = read(root + '/dist/tecos.rom'),
  symbols = symbolsFromD8(JSON.parse(read(root + '/dist/tecos.d8.json'))),
  card = read(process.argv[3] ?? 'build/basec.img'),
  s = JSON.parse(read('build/symbols.json'))
const sha = (b) => createHash('sha256').update(b).digest('hex')
function vol(image, label = 'BASIC') {
  let v = findVolume(parseContainer(image), label)
  return new CpmVolume(volumePayload(image, v), v.g)
}
// Restore the historical tools only in the audit's in-memory copy.
for (const name of ['BAZ.COM', 'BAZC.COM', 'BAZC.RTL']) {
  const disk = vol(card)
  if (disk.list().some(f => f.name === name)) disk.erase(name)
  disk.write(name, read('oracle/' + name))
}
function boot(image) {
  const m = new Machine({
    rom,
    symbols,
    sdImage: image,
    tms: true,
    matrix: true,
    clock: new Date('2026-01-01T12:00:00Z'),
  })
  m.runUntil(() => m.ready(), 100e6, 'boot')
  m.command('CD A:BASIC')
  return m
}
const fresh = () => new Uint8Array(card)
const has = (v, name) => v.list().some((f) => f.name === name)
const clean = (x) => x.replace(/.\x08/g, '').trim()
const results = {}
function audit(id, src, mode = 'both') {
  const img = fresh(),
    v = vol(img),
    name = src ? 'PROBE' : id,
    bas = name + '.BAS',
    com = name + '.COM'
  if (src) v.write(bas, Buffer.from(src + '\n'), { text: true })
  const a = results[id] = {
    src,
    sourceBytes: v.read(bas).length,
    sourceSHA: sha(v.read(bas)),
  }
  if (has(v, com)) v.erase(com)
  const m = boot(img), t = m.cycles
  a.compile = clean(m.command('BAZC ' + name, { maxCycles: 1500e6 }))
  a.compileCycles = m.cycles - t
  if (has(v, com)) {
    const b = v.read(com)
    a.bytes = b.length
    a.sha = sha(b)
    if (mode === 'both') {
      const copy = fresh(), w = vol(copy)
      for (
        const file of ['BASE.COM', 'BAZ.COM', 'BAZC.COM', 'BAZC.RTL', bas, com]
      ) if (has(w, file)) w.erase(file)
      w.write(com, b)
      const p = boot(copy), start = p.cycles
      a.native = p.command(name, { maxCycles: 100e6 })
      a.nativeCycles = p.cycles - start
    }
  }
  if (mode === 'both') {
    const p = boot(img)
    p.type('BASE ' + name + '\r')
    p.runUntil(
      () =>
        p.pc === s.EDKEY &&
        p.read(p.cpu.cpu.sp) + 256 * p.read(p.cpu.cpu.sp + 1) === s.EDWAIT + 3,
      80e6,
      'open',
    )
    const from = p.output.length, start = p.cycles
    p.type('\x12')
    p.runUntil(() => p.pc === s.EDKEY, 150e6, 'run')
    a.base = p.text(from)
    a.baseCycles = p.cycles - start
  }
}
// Use the legacy session marker only to inspect the old compiler's
// diagnostics. All changes are confined to a copy of the card.
function diagnostics() {
  const image = fresh(), a = vol(image), b = vol(image, 'WORK')
  const rows = []
  function attempt(src) {
    if (src) b.write('TEST.BAS', Buffer.from(src + '\n'), { text: true })
    const m = boot(image), cpu = m.cpu.cpu, returns = []
    m.mvWatch = (pc) => {
      if (pc === 5 && cpu.c === 108) returns.push(cpu.d * 256 + cpu.e)
    }
    const output = clean(m.command('BAZC B:TEST'))
    const record = has(a, 'TED.ERR')
      ? Buffer.from(a.read('TED.ERR')).toString('latin1').split('\x1a')[0]
      : null
    const binary = has(b, 'TEST.COM') ? sha(b.read('TEST.COM')) : null
    rows.push({ src, output, returns, record, binary })
  }
  attempt('10 PRINT "OLD"')
  attempt('10 REM TEST\n900 A=')
  a.write('TED.SES', Buffer.alloc(128))
  attempt('10 REM TEST\n900 A=')
  attempt('10 REM TEST\n900 OPEN 1,"B:S.DAT","W"')
  attempt('10 REM TEST\n900 GOTO 999')
  attempt('10 REM TEST\n10 END')
  attempt('10 PRINT "NEW"')
  b.erase('TEST.BAS')
  attempt(null)
  // An old read-only diagnostic can survive a successful build.
  a.write('TED.ERR', Buffer.from(rows[2].record), {
    text: true,
    readOnly: true,
  })
  attempt('10 PRINT "CORRECTED"')
  a.erase('TED.ERR', 0, { force: true })
  a.erase('BAZC.RTL')
  attempt('10 PRINT "NEW"')
  return rows
}
const build = JSON.parse(read('src/compiler/compiler-build.json'))
const inputs = {
  compilerBytes: vol(card).read('BAZC.COM').length,
  libraryBytes: vol(card).read('BAZC.RTL').length,
  includes: Object.keys(build.includeSourceHashes).length,
  rom: sha(rom),
  card: sha(card),
  base: sha(vol(card).read('BASE.COM')),
  compiler: sha(vol(card).read('BAZC.COM')),
  library: sha(vol(card).read('BAZC.RTL')),
}
assert.equal(inputs.compiler, build.compilerSha256)
assert.equal(inputs.library, build.librarySha256)
assert.equal(inputs.base, sha(read('build/BASE.COM')))
assert.equal(sha(read(compilerSource('bazc.asm'))), build.sourceSha256)
for (const [name, hash] of Object.entries(build.includeSourceHashes)) {
  assert.equal(sha(read(compilerSource(name))), hash, name)
}
const exits = diagnostics()
const old = exits[0].binary, updated = exits[6].binary
assert(old && updated && old !== updated)
const corrected = exits[8].binary
assert(corrected && corrected !== updated)
assert.equal(exits[8].record, exits[2].record)
for (const [i, r] of exits.entries()) {
  assert.deepEqual(r.returns, [[0, 6, 8].includes(i) ? 0 : 0xff00])
  assert.equal(r.binary, i < 6 ? old : i < 8 ? updated : corrected)
  if (i >= 2 && i <= 5) assert.match(r.record, /^TEST\.BAS:2:1:/)
  else if (i < 7) assert.equal(r.record, null)
  else if (i !== 8) assert.doesNotMatch(r.record, /TEST\.BAS:/)
}
audit(
  'call',
  '10 DEF CALL change=128:POKE 128,54:POKE 129,90:POKE 130,201\n20 A$="AB":CALL change,HL=A$:PRINT A$',
)
audit('hello', '10 PRINT "HELLO WORLD"')
audit(
  'disk',
  '10 OPEN 1,"B:TEST.DAT","W":PRINT#1,42:CLOSE 1\n20 OPEN 1,"B:TEST.DAT","R":INPUT#1,X%:CLOSE 1:PRINT X%',
)
for (const id of ['TIMES', 'LIFE', 'BOUNCE', 'CAVERNS']) {
  audit(id, null, 'compile')
}
for (const n of [100, 1000]) {
  audit('integer' + n, '10 S%=0:FOR I%=1 TO ' + n + ':S%=S%+1:NEXT:PRINT S%')
  audit('float' + n, '10 X=0:FOR I%=1 TO ' + n + ':X=X+.25:NEXT:PRINT X')
}
for (
  const [id, stmt] of Object.entries({
    end: 'END',
    integer: 'I%=7:PRINT I%',
    float: 'X=.5:PRINT X',
    sqrt: 'PRINT SQR(2)',
    sin: 'PRINT SIN(.5)',
    power: 'PRINT 2^3',
    math: 'PRINT SIN(.5),SQR(2),2^3',
    fn: 'DEF FNH(X)=SQR(X^2+9)\n20 PRINT FNH(4)',
    rnd: 'PRINT RND(-1)',
    data: 'DATA 1,"two"\n20 READ I%,A$:PRINT I%,A$',
    string: 'A$="ABC":PRINT LEFT$(A$,2),LEN(A$)',
    overflow: 'I%=32767:PRINT I%+1',
    floor: 'X=-3:K%=X/2:PRINT K%',
    err: 'ON ERROR GOTO 30\n20 PRINT 1/0\n30 PRINT ERR,ERL',
    divzero: 'PRINT "BEFORE"\n20 PRINT 1/0',
    fre: 'PRINT FRE(0)',
    pos: 'PRINT POS(0)',
    varptr: 'I%=7:PRINT PEEK(VARPTR(I%))',
    tty: 'OPEN 2,"TTY:":CLOSE 2',
    syntax: 'PRINT 1\n20 A=',
    swap: 'A%=1:B%=2:SWAP A%,B%:PRINT A%,B%',
  })
) audit(id, '10 ' + stmt)
for (
  const stmt of [
    'WAIT 85,1',
    'OUT 85,0',
    'PRINT INP(85)',
    'POKE 40000,1',
    'PRINT REG("A")',
    'INPUT A$',
    'INPUT X',
    'GET A$',
    'PRINT#1,42',
    'INPUT#1,A$',
    'GET#1,A$',
    'CLOSE 1',
  ]
) audit(stmt, '10 ' + stmt, 'compile')
for (const [id, r] of Object.entries(results)) {
  const rejected = [
    'disk',
    'tty',
    'syntax',
    'PRINT#1,42',
    'INPUT#1,A$',
    'GET#1,A$',
    'CLOSE 1',
  ].includes(id)
  assert.equal(Boolean(r.bytes), !rejected, id)
  if (!r.native) continue
  const output = r.native.replace(/^PROBE\r\r\n/, '').replace(
    /A:BASIC>$/,
    '',
  )
  const interpreted = r.base.replace(/^\x1b\[2J\x1b\[H/, '').replace(
    /\[Edit\]$/,
    '',
  )
  r.sameOutput = output === interpreted
  assert.equal(r.sameOutput, !['fre', 'swap'].includes(id), id)
}
assert.match(results.disk.base, / 42 /)
assert.match(results.disk.compile, /Not implemented/)
process.stdout.write(
  JSON.stringify(
    { inputs, allocation: build.allocation, exits, results },
    null,
    2,
  ),
)
