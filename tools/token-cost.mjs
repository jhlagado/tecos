// Component timings only. Supply Tecos, TAS and the pinned TAS.COM.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs'
import { resolve } from 'node:path'
import { tmpdir } from 'node:os'
import { createHash } from 'node:crypto'
import { sample } from './token-formats.mjs'
import { pack, unpack } from './token-pack.mjs'

const [tecos,tas,com] = process.argv.slice(2)
const { assemble } = await import(resolve(tas,'tools/tas.mjs'))
const { symbols } = await import(resolve(tas,'tools/dbg-sym.mjs'))
const { createZ80Runtime } = await import(resolve(tecos,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const read = file => readFileSync(new URL('../'+file,import.meta.url))
const sha = bytes => createHash('sha256').update(bytes).digest('hex')
assert.equal(sha(readFileSync(com)),'d9343acb15d7b90e63702386b25e5c301e3f0a210f741b4dc2948a118e575097')
const s = JSON.parse(read('build/symbols.json'))
const base = read('build/BASE.COM')
const rt = createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
const mem = Buffer.from(rt.hardware.memory.buffer), cpu = rt.cpu
mem.set(base,256)
assert.equal(mem.subarray(s.IADDR,s.IADDR+5).toString('hex'),'7efe0537c0')
const bindings = { iSum:s.ISUM, AR_ONE:s.AR_ONE, CurLine:s.CURLINE, RT_CTX:s.RT_CTX, RT_EXIT:s.RT_EXIT, BrCount:s.BRCOUNT,
  brCheck:s.BRCHECK, VarBase:s.VARBASE, iopVar:s.IOPVAR, arrBody:s.IADDR+5 }
const dir = mkdtempSync(resolve(tmpdir(),'base-access-'))
let z, probe
try {
  writeFileSync(resolve(dir,'access.asm'),read('test/tokens/access.asm'))
  // Reassemble the same scalar body close enough for a relative jump.
  const scalar = read('src/base/bzint.asm').toString().split('\niopVar:\n')[1].split('\n\n')[0]
  writeFileSync(resolve(dir,'scalar.inc'),scalar+'\n')
  writeFileSync(resolve(dir,'bound.inc'),Object.entries(bindings)
    .map(([k,n]) => k.padEnd(10)+'EQU   '+n+'\n').join(''))
  const build = async () => {
    const r = await assemble({dir,root:'access.asm',out:'ACCESS.COM',com})
    assert.equal(r.code,0,r.console)
    return r
  }
  const {bytes,dbg} = await build()
  assert.deepEqual((await build()).bytes,bytes)
  z = Object.fromEntries(symbols(dbg))
  assert.equal(z.PROBEEND,256+bytes.length)
  assert(z.TAILEND === 512 && z.PROBEEND < s.CURLINE)
  assert.deepEqual(Buffer.from(bytes.slice(z.SCALAR-256)),base.subarray(s.IOPVAR-256,s.IADDR-256))
  probe = bytes
} finally {
  rmSync(dir,{recursive:true,force:true})
}
// The isolated probe occupies unused runtime space for these calls. No BDOS or
// interrupts. A return address above the TPA terminates a direct call.
mem.set(probe.subarray(256),512)
const stop = 0xf000, sp = 0xef00
function run(pc,hl,until=stop) {
  mem.writeUInt16LE(stop,sp-2)
  Object.assign(cpu,{pc,sp:sp-2,h:hl>>8,l:hl&255,a:0,d:0xee,e:0xee})
  cpu.flags.C=1
  let cycles=0
  while (cpu.pc !== until) {
    cycles += rt.step().cycles
    assert(cycles < 2000, 'unexpected path from '+pc+' at '+cpu.pc)
  }
  assert.equal(cpu.sp,until === stop ? sp : sp-2)
  return {cycles,hl:cpu.h*256+cpu.l,de:cpu.d*256+cpu.e,carry:cpu.flags.C}
}

const data = 0x6000
function operands() {
  const tests = {}
  for (const p of [s.ISUM,s.ISUM+13]) assert.equal(mem.readUInt16LE(p+1),s.IOPND)
  // Install the same RST 18 vector as a running BASE session.
  mem[0x18] = 0xc3
  mem.writeUInt16LE(s.VARCELL,0x19)
  mem.writeUInt16LE(data+512,data+256)
  mem.set([1,2,4,0, 1,0, 2,0, 0xcd,0xab, 4,0],data+512)
  mem.writeUInt16LE(2,data+264)
  for (const [name,bytes,expected] of [
    ['scalar',[2,1],0xabcd],['word',[8,255,127],32767],
    ['byte',[11,255],255],['fallback',[10,0],null],['arrayCheck',[5,0,0],null],
    ['arrayScalar',[5,0,40,2,2,41],0xabcd],
    ['arrayLiteral',[5,0,40,8,2,0,41],0xabcd],
    ['arrayByte',[5,0,40,11,2,41],0xabcd],
    ['arraySum',[5,0,40,11,1,0xaa,11,1,41],0xabcd]
  ]) {
    const times = {}
    mem.writeUInt16LE(data+256,s.VARBASE)
    mem.writeUInt16LE(0xabcd,data+260)
    for (const [key,entry] of [['base',s.IOPND],['test',z.OPERAND],['local',z.LOCALINT]]) {
      let b = bytes
      if (key === 'base' && name === 'byte') b = [8,255,0]
      if (key === 'base' && name === 'arrayByte') b = [5,0,40,8,2,0,41]
      if (key === 'base' && name === 'arraySum') b = [5,0,40,8,1,0,0xaa,8,1,0,41]
      // Route both recursive operand calls through this variant.
      for (const p of [s.ISUM,s.ISUM+13]) {
        assert.equal(mem[p],0xcd)
        mem.writeUInt16LE(entry,p+1)
      }
      mem.set(b,data)
      const r = run(entry,data)
      assert.equal(r.carry,Number(expected === null))
      if (expected !== null) {
        assert.equal(r.de,expected)
        assert.equal(r.hl,data+b.length)
      }
      times[key] = r.cycles
    }
    assert(times.local <= times.base,name)
    tests[name] = times
  }
  // All compact values and both endpoints of the remaining word range.
  for (let n=0;n<=255;n++) {
    mem.set([11,n,0xff],data)
    const r = run(z.LOCALINT,data)
    assert.deepEqual([r.hl,r.de,r.carry],[data+2,n,0])
  }
  for (const n of [256,32767]) {
    mem.set([8,n&255,n>>8],data)
    const r = run(z.LOCALINT,data)
    assert.deepEqual([r.hl,r.de,r.carry],[data+3,n,0])
  }
  const branches = {}
  for (const [key,pc,b] of [
    ['base',s.LINEREF,[13,0x55,0x66]],
    ['marked',z.MARKED,[13,255,249,0x55,0x66]],
    ['direct',z.DIRECT,[255,249,0x55,0x66]]
  ]) {
    mem.set(b,data)
    const r = run(pc,data)
    assert.equal(r.hl,0x6655)
    branches[key] = r.cycles
  }
  return {tests, branches}
}

function walk(input,style) {
  const buf = pack(input,3,true,style)
  const front = style === 'front'
  const {sizes,source} = unpack(buf)
  assert.equal(source,input.source)
  assert(data+buf.length < sp-2)
  mem.set(buf,data)
  const entry = {tail:z.TAILEND,front:z.FRONTEND,list:z.LISTEND}[style]
  const end = front ? z.FRONTOUT : z.TAILSTOP
  let address = data+buf.length-2-sizes.reduce((a,b) => a+b,0)
  let previous, total=0, extended=0, fast, slow
  for (const [i,length] of sizes.entries()) {
    const tail = input.modes[input.mode].tails[i].length
    const wide = mem[address] === 255
    const start = address+(wide ? (front ? 5+tail : 3) : 1)+2
    mem[s.BRCOUNT]=2
    const r = run(i ? entry : (front ? z.FRONTROW : z.TAILROW),i ? previous : address,end)
    assert.equal(r.hl,start)
    assert.equal(mem.readUInt16LE(s.CURLINE),address)
    assert.equal(mem.readUInt16LE(s.RT_CTX),input.records[i].number)
    assert.equal(mem[s.BRCOUNT],1)
    if (wide) extended++
    if (i && wide) slow = r.cycles
    if (i && !wide) fast = r.cycles
    total += r.cycles
    address += length
    previous = address-1-(style === 'tail' ? tail : 0)
    assert.equal(mem[previous],0)
  }
  assert.equal(address,data+buf.length-2)
  run(entry,previous,s.RT_EXIT)
  return {bytes:buf.length,extended,fast,slow,total}
}

const timings = operands()
mem.set([0,5,0,10,0,0],data)
mem[s.BRCOUNT]=2
const normal = run(s.LINEEND,data,s.RUNSTMT)
assert.equal(normal.hl,data+5)
assert.equal(mem.readUInt16LE(s.RT_CTX),10)
const examples = {}
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) {
  const input = sample(name)
  const tail = walk(input,'tail')
  const front = walk(input,'front')
  const list = walk(input,'list')
  assert(list.fast <= normal.cycles)
  examples[name] = {rows:input.records.length,tail,front,list}
}
// A legal 255-character PRINT line whose token form exceeds 254 bytes.
const long = {records:[{number:0,tokens:[{tag:0x80}]},
  {number:10,tokens:[{tag:0x99},...Array.from({length:123},() => [{tag:8,payload:0},{tag:59}]).flat()]},
  {number:63999,tokens:[{tag:0x80}]}],dict:[0,0],mode:0,modes:[{tails:[[],[],[]]}],
  source:'0 END\r10 PRINT '+'0;'.repeat(123)+'\r63999 END'}
const extended = {}
for (const style of ['tail','front','list']) {
  extended[style] = walk(long,style)
  assert.equal(extended[style].extended,1)
}
// Exercise both escaped counts in the sparse list. The final row has
// 64 question mark aliases, each with a one-byte replacement span.
const count = 255
const sparse = {dict:[0,0],mode:0,modes:[{tails:Array.from({length:count},() => [])}],
  records:Array.from({length:count},(_,number) => ({number,tokens:[{tag:0x80}]}))}
sparse.records[count-1].tokens = Array.from({length:64},() => ({tag:0x99}))
sparse.modes[0].tails[count-1] = Array.from({length:64},(_,i) => [0,i+1,1,63]).flat()
sparse.source = sparse.records.map(({number},i) =>
  number+(i === count-1 ? '?'.repeat(64) : ' END')).join('\r')
const sparseCheck = walk(sparse,'list')
assert.equal(sparseCheck.extended,0)
const code = {
  stockHeader:s.RUNSTMT-s.RUNLINE+s.NEXTLINE-s.LINEEND,
  tail:z.LISTEND-z.TAILEND-1, list:z.LISTEND-z.TAILROW-1+z.FRONTEND-z.LISTEND,
  front:z.MARKED-z.FRONTEND-1,
  marked:z.OPERAND-z.MARKED, direct:z.OPERAND-z.DIRECT,
  stockInteger:s.IOPVAR-s.IOPND, integer:z.LOCALINT-z.OPERAND,
  localInteger:z.SCALAR-z.LOCALINT+z.BYTEINT-z.WIDEINT
}
console.log(JSON.stringify({probe:sha(probe),code,normal:normal.cycles,...timings,examples,extended,sparseCheck},null,2))
