// Emulated editor arena. Keep the entry points and stack outside the
// document budget. The formatter and scanner are still probe services.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'

const [tecos,tas,com]=process.argv.slice(2)
const { assemble }=await import(resolve(tas,'tools/tas.mjs'))
const { symbols }=await import(resolve(tas,'tools/dbg-sym.mjs'))
const { createZ80Runtime }=await import(resolve(tecos,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const s=JSON.parse(readFileSync('build/symbols.json'))
export const base=s.TEXTBASE, ceiling=0xb600
const images=[], entries={}
export const components={}
for (const name of ['link','page']) {
  const build=async()=>{
    const r=await assemble({dir:resolve('test/tokens'),root:name+'.asm',out:name.toUpperCase()+'.COM',com})
    assert.equal(r.code,0,r.console)
    return r
  }
  const {bytes,dbg}=await build()
  assert.deepEqual((await build()).bytes,bytes)
  const z=Object.fromEntries(symbols(dbg))
  const start=name==='page'?z.ADVANCE:z.LINK
  const code=bytes.subarray(start-256)
  assert(!images.length || images.at(-1).start+images.at(-1).code.length<=start)
  images.push({start,code})
  Object.assign(entries,z)
  components[name]={bytes:code.length,sha256:createHash('sha256').update(code).digest('hex')}
}

// Relocate both components into the scanner space of the execution
// experiment. All three phases then use the same machine and addresses.
export async function install({s,bytes}) {
  const dir=mkdtempSync(resolve(tmpdir(),'packed-code-'))
  let at=s.LOADBASE
  const labels={}
  try {
    for(const name of ['link','page']) {
      const root=name+'.asm'
      const source=readFileSync('test/tokens/'+root,'utf8')
      writeFileSync(resolve(dir,root),source.replace(/  ORG .*(?:\n  DS .*)?/,
        '  ORG $0100\n  DS '+at+'-$'))
      const build=()=>assemble({dir,root,out:name.toUpperCase()+'.COM',com})
      const r=await build()
      assert.equal(r.code,0,r.console)
      assert.deepEqual((await build()).bytes,r.bytes)
      const code=r.bytes.subarray(at-256)
      assert.equal(code.length,components[name].bytes)
      bytes.set(code,at-256)
      Object.assign(labels,Object.fromEntries(symbols(r.dbg)))
      at+=code.length
    }
    assert.equal(at,s.LOADEND)
    return labels
  } finally {rmSync(dir,{recursive:true,force:true})}
}

export class Arena {
  constructor(capacity=ceiling-base,machine,labels=entries) {
    this.labels=labels
    this.shared=!!machine
    this.rt=machine?.cpu??createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
    this.mem=Buffer.from(this.rt.hardware.memory.buffer)
    this.high=base+capacity
    assert(capacity>=519 && this.high<=ceiling)
    if (!machine) for (const {start,code} of images) this.mem.set(code,start)
    if (!machine) this.mem[base-1]=this.mem[this.high]=0xa5
    this.costs={}
  }

  call(name,hl=0,de=0,bc=0) {
    const c=this.rt.cpu, sp=s.BZSTKTOP, stop=0xf000
    this.mem.writeUInt16LE(stop,sp-2)
    assert(this.labels[name])
    Object.assign(c,{pc:this.labels[name],sp:sp-2,h:hl>>8,l:hl&255,d:de>>8,e:de&255,b:bc>>8,c:bc&255})
    let cycles=0,low=c.sp
    while (c.pc!==stop) {
      cycles+=this.rt.step().cycles
      low=Math.min(low,c.sp)
      assert(cycles<500e6 && low>=s.BZSTACK,name)
    }
    assert.equal(c.sp,sp)
    if (!this.shared) assert.equal(this.mem[base-1],0xa5)
    if (!this.shared) assert.equal(this.mem[this.high],0xa5)
    const cost=this.costs[name]??={cycles:0,stack:0}
    cost.cycles=Math.max(cost.cycles,cycles)
    cost.stack=Math.max(cost.stack,sp-low)
    return {hl:c.h*256+c.l,bc:c.b*256+c.c,a:c.a,carry:c.flags.C,cycles}
  }

  splice(from,to,n,top,limit) {
    assert(from>=base && from<=to && to<=top && top<=this.high && limit<=this.high)
    assert(n>=0 && n<=65535)
    this.mem.writeUInt16LE(top,this.labels.TOP)
    this.mem.writeUInt16LE(limit,this.labels.LIMIT)
    const r=this.call('SPLICE',from,to,n)
    const now=this.mem.readUInt16LE(this.labels.TOP)
    assert.equal(now,r.carry?top:top+n-(to-from))
    if (r.carry) throw new RangeError('Document full')
    return now
  }
}
