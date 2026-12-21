// Assemble scratch copies of BASE to include branch reach and layout costs.
// Only the measured entry paths understand the experimental short headers.
import assert from 'node:assert/strict'
import { mkdtempSync, readFileSync, writeFileSync, cpSync, rmSync } from 'node:fs'
import { resolve } from 'node:path'
import { tmpdir } from 'node:os'
import { createHash } from 'node:crypto'

const [tecos,tas,com] = process.argv.slice(2)
const { assemble } = await import(resolve(tas,'tools/tas.mjs'))
const { symbols } = await import(resolve(tas,'tools/dbg-sym.mjs'))
const { createZ80Runtime } = await import(resolve(tecos,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const read = name => readFileSync(new URL('../'+name,import.meta.url))
const sha = data => createHash('sha256').update(data).digest('hex')
assert.equal(sha(readFileSync(com)),'d9343acb15d7b90e63702386b25e5c301e3f0a210f741b4dc2948a118e575097')
const original = read('src/base/bzexec.asm').toString('latin1')
const headers = {
  word:`  ld a,(hl)
  inc hl
  or (hl)        ; EOF if both zero
  jp z,RT_EXIT
  inc hl
`,
  sparse:`  ld a,(hl)
  inc hl
  inc a          ; FF length escape
  jr z,longRow
  dec a
  jp z,RT_EXIT
rowLabel:
`
}

function source(kind) {
  let text = original
  function patch(from,to) {
    const next = text.replace(from,to)
    assert.notEqual(next,text,String(from))
    text = next
  }
  patch('  ld hl,(ProgBase) ; the first line','firstRow:\n  ld hl,(ProgBase) ; the first line')
  if (kind === 'base') return text
  patch(/lineEnd:\n  inc hl[^\n]*\n  jp runLine\n/,'')
  patch('runLine:',`  dec hl         ; compensate on entry
lineEnd:
  inc hl
runLine:`)
  if (kind === 'fall') {
    // With no other moves this branch exceeds JR's negative range.
    patch('  jr z,lineEnd','  jp z,lineEnd')
  }
  if (headers[kind]) {
    // Put both hot destinations within reach. A colon uses the final
    // increment of runLine but does not update the label or poll again.
    const end = text.slice(text.indexOf('rstEnd:'),text.indexOf('; GO, then TO:'))
    patch(end,'')
    patch('runProg:',end.replace('jr z,nextLine','jp z,nextLine')+'runProg:')
    patch(/runNext:\n  inc hl[^\n]*\n  jp runStmt[^\n]*\n/,'')
    patch('  inc hl         ; the first token','runNext:\n  inc hl         ; the first token')
    patch(/  ld e,\(hl\) +; its length[^]*?  inc hl +; past the length\n/,headers[kind])
  }
  if (kind === 'sparse') {
    patch('runProg:',`longRow:
  inc hl
  inc hl
  jp rowLabel

runProg:`)
    patch(/nextLine:\n[^]*?  jp runLine[^\n]*\n/,`nextLine:
  ld hl,(CurLine)
  ld e,(hl)
  ld d,0
  inc e
  jr z,nextLong
  dec e
  add hl,de
  jp runLine
nextLong:
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  dec hl
  add hl,de
  jp runLine
`)
  }
  return text
}

const dir = mkdtempSync(resolve(tmpdir(),'base-entry-'))
async function build(kind) {
  writeFileSync(resolve(dir,'bzexec.asm'),source(kind),'latin1')
  const r = await assemble({dir,root:'base.asm',out:'BASE.COM',com})
  assert.equal(r.code,0,r.console.slice(-300))
  const s = Object.fromEntries(symbols(r.dbg))
  if (kind === 'base') {
    const expected = read('build/BASE.COM')
    const actual = Buffer.alloc(expected.length)
    actual.set(r.bytes)
    actual.writeUInt16LE(expected.readUInt16LE(s.BCSTAMP-256),s.BCSTAMP-256)
    assert.deepEqual(actual,expected)
  }
  return {s,bytes:r.bytes}
}

function check(kind,{s,bytes}) {
  const sparse = kind === 'sparse'
  const rt = createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0,{read:() => 255})
  const mem = Buffer.from(rt.hardware.memory.buffer), c = rt.cpu
  mem.set(bytes,256)
  const word = (p,n) => mem.writeUInt16LE(n,p)
  const start = 0x70fe, stack = 0x9000
  mem[s.CONSOLE] = 1
  function header(p,n,label) {
    const width = !sparse ? 2 : n < 255 ? 1 : 3
    if (!sparse) word(p,n)
    else if (width === 1) mem[p] = n
    else {
      mem[p] = 255
      word(p+1,n)
    }
    word(p+width,label)
    mem[p+n-1] = 0
    return p+width+2
  }
  function run(pc,hl,counter,eof=false,colon=false) {
    Object.assign(c,{pc,sp:stack,h:hl>>8,l:hl&255})
    mem[s.BRCOUNT] = counter
    let cycles=0
    do {
      cycles += rt.step().cycles
      assert(cycles < 1000,kind+' at '+c.pc)
    } while (c.pc !== (eof ? s.RT_EXIT : s.RUNSTMT))
    assert.equal(c.sp,stack)
    if (eof) assert.equal(c.a,0)
    const expected = (colon || eof) ? counter : counter === 1 ? 16 : counter-1
    assert.equal(mem[s.BRCOUNT],expected)
    return cycles
  }
  const results = {}
  for (const length of [6,254,255,256,257,511,1024]) {
    const prev = start-length
    header(prev,length,10)
    const cursor = header(start,length,63999)
    word(s.PROGBASE,start)
    const times = {}
    for (const [name,pc,hl] of [
      ['initial',s.FIRSTROW,0],['direct',s.RUNLINE,start],
      ['sequential',s.LINEEND,start-1],['statement',s.STMTEND,start-1],
      ['skip',s.NEXTLINE,0],['poll',s.STMTEND,start-1]
    ]) {
      word(s.CURLINE,prev)
      word(s.RT_CTX,10)
      times[name] = run(pc,hl,name === 'poll' ? 1 : 2)
      assert.equal(c.h*256+c.l,cursor)
      assert.equal(mem.readUInt16LE(s.CURLINE),start)
      assert.equal(mem.readUInt16LE(s.RT_CTX),63999)
    }
    const key = length < 255 ? 'ordinary' : 'extended'
    if (results[key]) assert.deepEqual(times,results[key])
    results[key] = times
  }
  const skip = {}
  for (const prevLength of [6,257]) for (const length of [6,257]) {
    const prev = start-prevLength
    const token = header(prev,prevLength,32768)
    const cursor = header(start,length,0)
    word(s.CURLINE,prev)
    mem[token] = 0xcc
    skip[prevLength+'-'+length] = run(s.STMTEND,token,2)
    assert.equal(c.h*256+c.l,cursor)
    assert.equal(mem.readUInt16LE(s.CURLINE),start)
    assert.equal(mem.readUInt16LE(s.RT_CTX),0)
  }
  results.else = skip
  // The colon must not consume the pending break check or advance a row.
  word(s.CURLINE,start-6)
  word(s.RT_CTX,32768)
  mem[start] = 58
  for (const [key,pc] of [['colon',s.STMTEND],['emptyStatement',s.RUNSTMT]]) {
    results[key] = run(pc,start,1,false,true)
    assert.equal(c.h*256+c.l,start+1)
    assert.equal(mem.readUInt16LE(s.CURLINE),start-6)
    assert.equal(mem.readUInt16LE(s.RT_CTX),32768)
  }
  word(start,0)
  results.exit = run(s.STMTEND,start-1,1,true)
  return {resident:s.IMAGEEND-256,sha256:sha(bytes),...results}
}

try {
  cpSync(new URL('../src/base/',import.meta.url),dir,{recursive:true})
  const report = {}
  for (const kind of ['base','fall','word','sparse']) report[kind] = check(kind,await build(kind))
  for (const key of ['ordinary','extended']) {
    const old = report.base[key], trial = report.sparse[key]
    assert.equal(report.fall[key].sequential,old.sequential-10)
    for (const path of ['sequential','statement','poll']) assert(trial[path] <= old[path])
  }
  for (const k of ['word','sparse']) {
    assert(report[k].colon <= report.base.colon)
    assert(report[k].emptyStatement <= report.base.emptyStatement)
    assert(report[k].else['6-6'] <= report.base.else['6-6'])
  }
  console.log(JSON.stringify(report,null,2))
} finally {
  rmSync(dir,{recursive:true,force:true})
}
