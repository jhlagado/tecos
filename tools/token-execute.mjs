// A private Tecos machine for the packed editor. No card is written
// back. The host controller and the native interpreter share its RAM.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {compiler} from './token-compiler.mjs'
import {native} from './token-native.mjs'
import {Arena,install,base,ceiling} from './token-arena.mjs'
import {Editor} from './token-editor.mjs'

const root=resolve(process.argv[2])
const {Machine,symbolsFromD8}=await import(root+'/host/machine.mjs')
const {parseContainer,findVolume,volumePayload}=await import(root+'/tools/lib/container.mjs')
const {CpmVolume}=await import(root+'/tools/lib/cpmfs.mjs')
const read=n=>readFileSync(root+'/dist/'+n)
const rom=read('tecos.rom'),symbols=symbolsFromD8(JSON.parse(read('tecos.d8.json')))
export const image=native()
const {s,bytes}=image, labels=await install(image)
assert.equal(s.TEXTBASE,base)

export function boot(replacements={}) {
  const sdImage=Uint8Array.from(read('starter.img'))
  const volume=findVolume(parseContainer(sdImage),'BASIC')
  const disk=new CpmVolume(volumePayload(sdImage,volume),volume.g)
  for(const [name,file] of Object.entries(replacements)) {
    if(disk.list().some(f=>f.name===name)) disk.erase(name)
    disk.write(name,file)
  }
  const m=new Machine({rom,symbols,sdImage,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD A:BASIC')
  return {m,disk}
}

const released=JSON.parse(readFileSync('build/symbols.json'))

export class Session extends Editor {
  constructor() {
    const {m}=boot({'BASE.COM':bytes})
    m.type('BASE\r')
    m.runUntil(()=>m.pc===s.EDKEY,80e6,'editor')
    assert(m.classicBankIn)
    const arena=new Arena(ceiling-base,m,labels)
    assert.equal(arena.mem.readUInt16LE(6),ceiling)
    super(arena)
    this.m=m
  }

  // The compiler replaces BASE in the TPA. Exercise the actual CCP
  // handoff on a disposable card, then bring back the physical row.
  build() {
    this.flush()
    const file=Buffer.concat([...this.doc.save()])
    const {m,disk}=boot({'BASEC.COM':compiler(),'PACK.BAS':file})
    const p=released, word=a=>m.read(a)+256*m.read(a+1)
    const wait=()=>m.pc===p.EDKEY && m.cpu.cpu.sp<=p.BZSTKTOP && m.cpu.cpu.sp>=p.BZSTACK
    m.type('BASE PACK\r')
    m.runUntil(wait,150e6,'open saved listing')
    const endings=this.doc.count-Number(!this.doc.final && !!this.doc.count)
    if(word(p.TEXTEND)-p.TEXTBASE!==file.length-1-endings)
      throw new Error('Compiler launcher could not open the listing')
    const from=m.output.length
    m.type('\x02')
    let physical=0
    m.runUntil(()=>{
      if(m.pc===p.BCROW && m.cpu.cpu.sp>=p.BZSTACK && m.cpu.cpu.sp<=p.BZSTKTOP)
        physical=m.cpu.cpu.d*256+m.cpu.cpu.e
      return wait() || m.ready()
    },500e6,'compiler handoff')
    const message=m.text(from).split('\r\n').at(-1).trim()
    assert(wait(),message)
    const code=m.read(p.BUILDERR)
    assert.deepEqual(Buffer.from(disk.read('PACK.BAS')).subarray(0,file.length),file)
    if(code) {
      if(physical && code<5) {
        const row=physical-1
        assert(row<this.doc.count)
        this.arrive(row,0)
        return {code,message,row}
      }
      return {code,message}
    }
    assert.match(message,/COM WRITTEN/)
    return {code,message,program:Buffer.from(disk.read('PACK.COM'))}
  }

  run(options) {
    const steps=this.execute(options)
    let r
    do {r=steps.next()} while(!r.done)
    return r.value
  }

  releaseKeys() {
    const m=this.m,head=m.pending?.[0]
    if (head?.down && head.combo) {
      m.tec1g.applyMatrixKey(head.combo.row,head.combo.col,false)
      if(head.mod!==undefined) m.tec1g.applyMatrixKey(0,head.mod,false)
    }
    m.pending=[]
    for(const row of [0,4]) m.tec1g.applyMatrixKey(row,row?6:1,false)
  }

  key(ch) {
    if(ch!=='\x03') return this.m.enqueueInput(ch,'matrix')
    this.releaseKeys()
    for(const row of [0,4]) this.m.tec1g.applyMatrixKey(row,row?6:1,true)
  }

  *execute(options={}) {
    const link=this.link()
    if (link.error) return link
    let done=false
    try {
      const result=yield* this.interpret(link,options)
      this.releaseKeys()
      done=true
      return result
    } finally {
      // A cancelled host probe may have stopped inside BDOS. Start
      // with clean firmware and vectors, keeping only durable regions.
      if (!done) {
        const fresh=new Session(),d=this.doc,mem=fresh.doc.mem
        mem.set(d.buffer,d.lo)
        mem.set(d.mem.subarray(d.clip,d.arena.high),d.clip)
        d.mem=mem
        d.arena=fresh.doc.arena
        this.m=fresh.m
        d.reindex()
        this.arrive(this.row,this.col)
      }
    }
  }

  *interpret(link,{observe,interrupt=false,limit=220e6}) {
    const d=this.doc,m=this.m,mem=d.mem
    const word=p=>mem.readUInt16LE(p)
    const before=m.output.length
    mem.writeUInt16LE(d.first,s.DOCFIRST)
    mem.writeUInt16LE(d.top-2,s.PKEND)
    mem.writeUInt16LE(d.clip,s.CLIP)
    mem[s.DOCNAMES]=d.env.names[0].length
    mem[s.DOCNAMES+1]=d.env.names[1].length
    mem.fill(0xa5,d.top,d.clip)
    const vectors=Buffer.from(mem.subarray(8,43))
    Object.assign(m.cpu.cpu,{sp:s.BZSTKTOP,pc:s.EDWAIT})
    m.type('\x12')
    let fault=false,brk=false,start,low=s.BZSTKTOP,gc=0,ints=0,finish
    const deadline=m.cycles+limit
    let next=m.cycles+100000
    while(m.pc!==s.EDPAUSE) {
      if(m.cycles>=deadline) throw new Error('Execution limit')
      if(m.cycles>=next) {
        yield
        next=m.cycles+100000
      }
      const pc=m.pc
      if (m.pending?.length) m.pumpInput()
      if (pc===s.RUNSTMT) observe?.(m,s,word(s.RT_CTX))
      if(pc===s.RUNPROG) start=m.cycles
      if(pc===s.EDFAULT) fault=true
      if(pc===s.BRSTOP) {
        brk=true
        for(const row of [0,4]) m.tec1g.applyMatrixKey(row,row?6:1,false)
      }
      if(pc===s.ST_GC) gc++
      if(pc===s.IOPBYTE) ints++
      if(pc===s.EDDONE) finish=m.cycles
      if(pc>=256 && pc<s.USEDEND) {
        const sp=m.cpu.cpu.sp
        assert(sp>=s.BZSTACK && sp<=s.BZSTKTOP)
        low=Math.min(low,sp)
      }
      if(pc===s.RUNLINE && interrupt) {
        this.key('\x03')
        interrupt=false
      }
      m.step()
    }
    assert.equal(m.cpu.cpu.sp,s.BZSTKTOP)
    assert.deepEqual(mem.subarray(8,43),vectors)
    assert(m.classicBankIn)
    assert(Number.isFinite(finish-start))
    const result={out:m.text(before),cycles:finish-start,link:link.cycles,stack:s.BZSTKTOP-low,gc,ints}
    d.reindex()
    if(fault) {
      result.error=brk?'break':'runtime'
      result.label=word(s.FAULTNO)
      for(let i=0;i<d.count;i++) {
        const p=d.seek(i)
        if(word(p+(mem[p]?1:3))===result.label) {result.row=i;break}
      }
    }
    this.arrive(result.row??this.row,fault?0:this.col)
    return result
  }
}
