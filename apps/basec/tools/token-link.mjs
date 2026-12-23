// Compare the native linker with an independent full label index.
// The host owns the conversion, edit and renumbering test oracles.
import { renumber } from './token-number.mjs'
import assert from 'node:assert/strict'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'
import { convert } from './token-lines.mjs'
import { destinations, readSource } from './token-audit.mjs'
import { unpack } from './token-pack.mjs'

const [tecos,tas,com] = process.argv.slice(2)
const { assemble } = await import(resolve(tas,'tools/tas.mjs'))
const { createZ80Runtime } = await import(resolve(tecos,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const { symbols } = await import(resolve(tas,'tools/dbg-sym.mjs'))
let sym
async function assembleLink() {
  const result = await assemble({dir:resolve('test/tokens'),root:'link.asm',out:'LINK.COM',com})
  assert.equal(result.code,0,result.console)
  sym = Object.fromEntries(symbols(result.dbg))
  return result.bytes
}
const code = await assembleLink()
assert.deepEqual(await assembleLink(),code)
const rt = createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
const mem = Buffer.from(rt.hardware.memory.buffer), cpu = rt.cpu
const stack = 0xef00, stop = 0xf000, work = 0xc0ff
mem.set(code,256)

function run(doc,base,fail=0,row=0) {
  const {bytes} = doc
  const {first,records,sizes,caches,source} = unpack(bytes,true)
  const expected = Buffer.from(bytes)
  const starts = [], index = new Map()
  let p = base+first
  for (const [i,r] of records.entries()) {
    starts.push(p)
    if (r.raw === undefined) {
      if (!fail) assert(!index.has(r.number))
      index.set(r.number,p)
    }
    p += sizes[i]
  }
  assert.equal(p+2,base+bytes.length)
  assert(p+2 < work)
  if (!fail) for (const pos of caches) {
    const number = bytes.readUInt16LE(pos-2)
    assert(index.has(number),'missing '+number)
    expected.writeUInt16LE(index.get(number),pos)
  }
  mem.fill(0x5a,base-1,p+3)
  mem.set(bytes,base)
  mem.fill(0xa5,work-1,work+513)
  mem.writeUInt16LE(stop,stack-2)
  Object.assign(cpu,{pc:256,sp:stack-2,h:(base+first)>>8,l:(base+first)&255,d:work>>8,e:work&255})
  let cycles=0, low=cpu.sp
  while (cpu.pc !== stop) {
    cycles += rt.step().cycles
    low = Math.min(low,cpu.sp)
    assert(cycles<100e6,'link loop '+cpu.pc)
  }
  assert.equal(cpu.sp,stack)
  assert.equal(cpu.a,fail,source.slice(0,80))
  assert.equal(mem[base-1],0x5a)
  assert.equal(mem[p+2],0x5a)
  assert.equal(mem[work-1],0xa5)
  assert.equal(mem[work+512],0xa5)
  const result = mem.subarray(base,p+2)
  if (fail) {
    assert.equal(cpu.h*256+cpu.l,starts[row-1])
    for (const at of caches) expected.writeUInt16LE(result.readUInt16LE(at),at)
  }
  assert.deepEqual(result,expected)
  assert.equal(unpack(result,true).source,source)
  result.copy(bytes)
  // Check a 16-row editor index against every physical row, blanks included.
  const checkpoints = starts.filter((_,i)=>i%16===0)
  for (const [i,address] of starts.entries()) {
    let a = checkpoints[i>>4]
    for(let j=i&15;j;j--) a += mem[a] || mem.readUInt16BE(a+1)+2
    assert.equal(a,address)
  }
  return {bytes:bytes.length,rows:records.length,refs:caches.length,cycles,stack:stack-low,
    fullIndex:4*index.size,sparseIndex:2*checkpoints.length}
}

// Use the actual cached addresses to commit definitions and references.
// Compare against the text-based oracle before replacing the spelling
// prefix. That prefix is still prepared by the host at this stage.
function commit(doc,expected,start=10,step=10) {
  run(doc,base)
  const first = base+doc.decoded.first
  mem.writeUInt16LE(stop,stack-2)
  Object.assign(cpu,{pc:sym.RENUM,sp:stack-2,h:first>>8,l:first&255,
    d:start>>8,e:start&255,b:step>>8,c:step&255})
  let cycles=0, low=cpu.sp
  while (cpu.pc !== stop) {
    cycles+=rt.step().cycles
    low=Math.min(low,cpu.sp)
    assert(cycles<100e6)
  }
  assert.equal(cpu.sp,stack)
  assert.equal(cpu.a,1)
  const prefix = expected.decoded.first
  const end = base+doc.bytes.length
  const body = mem.subarray(first,end)
  const want = Buffer.from(expected.bytes.subarray(prefix))
  for (const at of doc.decoded.caches) want.writeUInt16LE(doc.bytes.readUInt16LE(at),base+at-first)
  assert.deepEqual(body,want)
  assert.deepEqual(mem.subarray(base,first),doc.bytes.subarray(0,first-base))
  mem.copyWithin(base+prefix,first,end)
  mem.set(expected.bytes.subarray(0,prefix),base)
  const bytes = mem.subarray(base,base+expected.bytes.length)
  assert.equal(unpack(bytes,true).source,expected.decoded.source)
  run({bytes:Buffer.from(bytes)},base)
  return {cycles,stack:stack-low,prefixChange:prefix-doc.decoded.first}
}

const base = 0x5800
function verify(source,fail,row) {
  const doc = convert(source,true)
  for (const p of doc.decoded.caches) doc.bytes.writeUInt16LE(0xabcd,p)
  const result = run(doc,base,fail,row)
  assert.deepEqual(run(doc,base+37,fail,row),result)
  assert.deepEqual(run(doc,base,fail,row),result)
  return result
}
const report = {code:code.length,sha256:createHash('sha256').update(code).digest('hex'),workspace:512,examples:{}}
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) {
  const source = readSource(name)
  const doc = convert(source,true)
  const linked = run(doc,base)
  assert.deepEqual(run(doc,base+37),linked)
  report.examples[name] = {...linked,renumber:commit(doc,renumber(doc.bytes))}
}
verify('')
verify('10 GOTO 20\r\r20 END')
verify('10 GOTO 20\r30 END',3,1)
verify('10 END\r20 GOTO 300\r30 GOSUB 600',3,2)
verify('90 END\r30 END\r90 END',2,3)
verify('0 END\r63999 END\r63999 END',2,3)
verify('30 END\r20 PRINT "draft',1,2)
verify('30 END\r20 GOTO',1,2)
for (const fragment of ['GO','ON 1','ON ERROR','ON ERROR GOTO','ON GOTO 10','RESUME','GOSUB']) {
  verify('10 END\r20 '+fragment,1,2)
}
verify('30 END\r20 GOTO 30,30',1,2)
verify('0 DEFINT A: A=1\r63999 PRINT A;1.25:GOTO 0\r20 DEF FN F(X)=X+1\r30 REM 123')
verify('90 ON ERROR GOTO 0:ON 1 GOSUB 0,32767,32768,63999\r32767 GO TO 0\r0 IF 1 THEN 32768 ELSE 63999\r32768 RESUME 63999\r63999 IF 1 GOTO 0')
verify('10 ON ERROR GOTO 0:END')
verify('10 GOTO 0',3,1)
verify('10 GOTO 32768 :END\r32768 GOTO 10')
verify('10 GOTO 20\r20 END\r30 GOTO 20')
verify('10 GOTO 20\r30 GOTO 20\r20 END')
verify('10 GOTO 20\r30 GOTO 20',3,1)
verify('20 END\r10 GOTO 20\r30 GOTO 20')
for (const length of [250,251]) {
  const doc = convert('1REM'+'x'.repeat(length)+'\r2 GOTO 1',true)
  assert.equal(doc.decoded.sizes[0],length===250 ? 255 : 258)
  run(doc,base)
  commit(doc,renumber(doc.bytes,3,32765),3,32765)
}
// Move the same packed records without touching the old address fields.
// Reuse these fields after a failed link, including the pending chain.
const move = convert('10 GOTO 20\r20 END\r30 GOTO 20',true)
run(move,base)
const { first, sizes } = move.decoded
let at = first
const records = sizes.map(n=>move.bytes.subarray(at,(at+=n)))
const sequence = []
for (const order of [[0,2,1],[0,2],[1,0,2],[0,1,2]]) {
  const bytes = Buffer.concat([move.bytes.subarray(0,first),...order.map(i=>records[i]),Buffer.alloc(2)])
  const missing = order.length===2
  run({bytes},base,missing?3:0,missing?1:0)
  let p = first
  for (const i of order) {
    bytes.copy(records[i],0,p,p+sizes[i])
    p += sizes[i]
  }
  sequence.push(missing ? 'undefined' : bytes.readUInt16LE(unpack(bytes,true).caches[0])-base)
}
assert.equal(new Set(sequence).size,4)
report.movedTargetOffsets=sequence

const original = [
  '90 ON ERROR GOTO 32768 :ON 1 GOSUB 0,32767,63999',
  '0 IF 1 THEN 32768 ELSE 63999',
  '  ',
  '32767 DATA 90,"GOTO 0":PRINT 90;"GOTO 0":REM 63999',
  '32768 ON ERROR GOTO 0:RESUME 0063999',
  '63999 GO TO 9 0',''
].join('\r')
const input = convert(original,true)
run(input,base)
const before = Buffer.from(input.bytes)
const changed = renumber(input.bytes)
assert.equal(changed.decoded.source,[
  '10 ON ERROR GOTO 40 :ON 1 GOSUB 20,30,50',
  '20 IF 1 THEN 40 ELSE 50',
  '  ',
  '30 DATA 90,"GOTO 0":PRINT 90;"GOTO 0":REM 63999',
  '40 ON ERROR GOTO 0:RESUME 50',
  '50 GO TO 10',''
].join('\r'))
report.mixed = commit(input,changed)
run(changed,base)
assert.deepEqual(renumber(changed.bytes).bytes,convert(changed.decoded.source,true).bytes)
assert.throws(()=>renumber(input.bytes,63999,1),/overflow/)
assert.throws(()=>renumber(input.bytes,10,10,changed.bytes.length-1),/document full/)
assert.deepEqual(input.bytes,before)
for (const [source,reason] of [
  ['10 END\r20 ON ERROR GOTO 10',/disable/],
  ['10 GOTO 99',/missing/],
  ['10 END\r10 END',/duplicate/],
  ['10 END\r20 GOSUB',/unfinished/],
  ['10 GOTO &H0A',/spelling/],
  ['0 REM'+'x'.repeat(250),/too long/]
]) {
  const doc = convert(source,true)
  const saved = Buffer.from(doc.bytes)
  assert.throws(()=>renumber(doc.bytes,source.startsWith('0 REM')?100:0,10),reason)
  assert.deepEqual(doc.bytes,saved)
}
report.renumbered = changed.decoded.source
console.log(JSON.stringify(report,null,2))
