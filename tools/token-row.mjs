// One physical row per scanner invocation. The probe reuses the released
// scanner in a separate emulator, so its high-water costs are reported
// separately from the packed arena.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { decode } from './token-audit.mjs'
import { pending, incomplete } from './token-lines.mjs'
import { format } from './token-formats.mjs'
import { packedRow } from './token-pack.mjs'

const { createZ80Runtime } = await import(resolve(process.argv[2],'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const s = JSON.parse(readFileSync('build/symbols.json'))
const z = createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
const m = Buffer.from(z.hardware.memory.buffer), c=z.cpu
const word = p=>m.readUInt16LE(p)
const put = (p,v)=>m.writeUInt16LE(v,p)
const bytes = (p,n)=>m.subarray(p,p+n)
m.set(readFileSync('build/BASE.COM'),256)
const start = 0x6000, win=0xb600, stop=0xf000
export const scanCosts = {maxOutput:0,maxStack:0,maxNames:0}
export const environment = () => ({keys:Buffer.alloc(0),defaults:Buffer.alloc(26),names:[[],[]]})

export function scan(line,env) {
  assert(line.length<=255 && /^[\t -~]*$/.test(line))
  const raw = () => ({bytes:packedRow({raw:line}),tails:[[],[]],raw:true})
  if (pending(line)) return raw()
  m.fill(0,s.LOADTOP,s.LOADTOP+57)
  m.set(env.defaults,s.DEFTAB)
  m.set(env.keys,win-env.keys.length)
  m[s.NSLOTS]=env.keys.length/4
  m[s.NNUM]=env.names[0].length
  m[s.NSTR]=env.names[1].length
  put(s.MEMTOP,win-env.keys.length)
  put(s.WIN,win)
  put(s.PROGBASE,start)
  put(s.PEND,start)
  put(s.FIRSTD,0)
  put(s.TEXTEND,s.TEXTBASE+line.length)
  m.write(line+'\r',s.TEXTBASE,'ascii')
  put(s.BZSTKTOP-2,stop)
  Object.assign(c,{pc:s.EDTOKEN,h:s.TEXTBASE>>8,l:s.TEXTBASE&255,sp:s.BZSTKTOP-2})
  const positions = new Map(), directives=[], comments=[]
  let cycles=0
  while (c.pc!==stop) {
    if (c.pc===s.FAIL) return raw()
    const pos=c.h*256+c.l-s.TEXTBASE
    if (c.pc===s.TKLOOP || c.pc===s.TKFNUP) positions.set(c.d*256+c.e-start,pos)
    if (c.pc===s.TDDONE) {
      const begin=positions.get(word(c.sp)-start)
      directives.push({row:0,pos:begin,text:line.slice(begin,pos)})
    }
    if (c.pc===s.TKREM && !comments.length) {
      const text=line.slice(pos)
      if (text.includes('\t')) return raw()
      comments.push({row:0,text})
    }
    cycles+=z.step().cycles
    scanCosts.maxStack=Math.max(scanCosts.maxStack,s.BZSTKTOP-c.sp)
    assert(cycles<5e6 && c.sp>=s.BZSTACK)
  }
  assert.equal(c.sp,s.BZSTKTOP)
  const end=word(s.PEND), slots=m[s.NSLOTS]
  scanCosts.maxOutput=Math.max(scanCosts.maxOutput,end-start)
  scanCosts.maxNames=Math.max(scanCosts.maxNames,slots*4)
  const row=decode({read:p=>m[p]},start,end,line,word,bytes,positions)
  if (incomplete(row.tokens,line)) return raw()
  const names=env.names.map(list=>list.slice())
  const probe={records:[row],comments,directives,slots,stream:end-start+2}
  const input=format({source:line+'\r',lines:[line],probe},true,{names,profile:env.profile})
  env.names=names
  env.keys=Buffer.from(bytes(win-slots*4,slots*4))
  env.defaults=Buffer.from(bytes(s.DEFTAB,26))
  return {bytes:packedRow(row),tails:input.modes.map(mode=>mode.tails[0]),
    profile:input.profile,def:directives.length>0}
}
