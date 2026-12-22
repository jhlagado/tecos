import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {boot,at} from './res-boot.mjs'
import {resolve} from 'node:path'
const {createZ80Runtime}=await import(resolve(process.argv[2],'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const s=JSON.parse(readFileSync('build/packed.json')),on=at('build/packed.com','build/packed.json')
const base=readFileSync('build/packed.com')
const report={
  bytes:base.length,sha256:createHash('sha256').update(base).digest('hex'),
  resident:s.IMAGEEND-256,work:s.BZSTACK-s.WORK,stack:s.BZSTKTOP-s.BZSTACK,
  fileBuffers:s.FILEFCB<256?0:s.TEXTBASE-s.FILEFCB,scratch:0,
  textBase:s.TEXTBASE,workloads:{}
}
// Measure every row independently in the same native scanner.
// Keep the dictionary and type declarations between rows. This
// gives a storage floor even when the listing cannot be opened.
function footprint(src,ceiling){
  const z=createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
  const mem=Buffer.from(z.hardware.memory.buffer)
  const word=p=>mem.readUInt16LE(p)
  function call(pc){
    const sp=s.BZSTKTOP-2
    mem.writeUInt16LE(0xf000,sp)
    Object.assign(z.cpu,{pc,sp})
    let cycles=0
    while(z.cpu.pc!==0xf000){
      cycles+=z.step().cycles
      if(cycles>5e6)throw Error('scanner timeout')
    }
    assert.equal(z.cpu.sp,sp+2)
  }
  mem.set(base,256)
  mem.writeUInt16LE(ceiling,s.CLIP)
  mem.writeUInt16LE(s.TEXTBASE,s.TEXTEND)
  call(s.PKINIT)
  let packed=0
  for(const line of src.toString('latin1').split('\x1a')[0].split(/\r\n|\r|\n/)){
    assert(line.length<=255)
    mem.write(line+'\r',s.PKLINE,'latin1')
    mem.writeUInt16LE(0,s.PKSTART)
    call(s.PKSCAN)
    assert(word(s.PKSTART)>s.TEXTBASE)
    packed+=word(s.PKTAIL)-word(s.PKSTART)
  }
  return {packed,keys:ceiling-word(s.MEMTOP)}
}
for(const name of ['TIMES','LIFE','BOUNCE','CAVERNS']){
  const {m,disk}=boot({'BASE.COM':base})
  const word=p=>m.read(p)+256*m.read(p+1)
  const src=Buffer.from(disk.read(name+'.BAS'))
  m.type('BASE '+name+'\r')
  const from=m.output.length
  m.runUntil(()=>on(m,'EDKEY'),250e6,name+' open')
  const run=report.workloads[name]={ceiling:word(6),available:word(6)-s.TEXTBASE}
  const measured=footprint(src,run.ceiling)
  if(name==='CAVERNS' && /Out of memory/i.test(m.text(from))){
    assert.equal(word(s.TEXTEND),s.TEXTBASE+3)
    run.open='Out of memory'
    run.individualRows=measured
    run.shortfall=measured.packed+measured.keys+2-run.available
    continue
  }
  run.packed=word(s.TEXTEND)-s.TEXTBASE
  run.keys=word(6)-word(s.MEMTOP)
  assert.deepEqual(measured,{packed:run.packed,keys:run.keys})
  run.remaining=word(s.MEMTOP)-word(s.TEXTEND)-2
  run.cells=m.read(s.NNUM)*4+m.read(s.NSTR)*3
  assert(word(s.TEXTEND)>s.TEXTBASE+3)
  m.type('\x13CHECK.BAS\r')
  m.runUntil(()=>on(m,'EDKEY'),250e6,'save')
  const ascii=f=>f.subarray(0,f.indexOf(26)<0?f.length:f.indexOf(26)).toString().replaceAll('\r\n','\r')
  const saved=ascii(Buffer.from(disk.read('CHECK.BAS')))
  if(saved!==ascii(src)){
    let i=0
    while(saved[i]===ascii(src)[i])i++
    throw Error('difference '+i+' '+JSON.stringify([saved.slice(i-10,i+32),ascii(src).slice(i-10,i+32)]))
  }
  run.saved=true
  const hits=[]
  const t=m.output.length
  // Queue Ctrl-R rather than wait for its release: editor output no
  // longer polls the keyboard, so the program can reach line 50
  // before anything notices the release.
  m.enqueueInput('\x12','matrix')
  const until=m.cycles+200e6
  while(!m.read(s.RUNNING)&&m.cycles<until){m.pumpInput();m.step()}
  while(!on(m,'EDPAUSE') && !on(m,'EDKEY') && m.cycles<until){
    if(m.pending?.length)m.pumpInput()
    if(on(m,'RUNSTMT')){
      const no=word(s.RT_CTX)
      if(name==='TIMES'&&no===50)m.enqueueInput('SAM\r','matrix')
      if(name==='TIMES'&&no===70)m.enqueueInput('7\r','matrix')
      if(no===(name==='LIFE'?360:640)){
        assert(m.read(m.sym('VCLAIM'))&16)
        hits.push(m.cycles)
        if(hits.length===3)m.enqueueInput('q','matrix')
      }
    }
    m.step()
  }
  assert(on(m,'EDPAUSE'))
  if(name==='LIFE'||name==='BOUNCE'){
    run.interval=hits[2]-hits[0]
    assert(run.interval<=(name==='LIFE'?11370879:219856))
  }
  run.result=m.text(t).trim().split('\r\n').filter(Boolean).at(-2).replaceAll('\x1b[2J\x1b[H','')
  assert.match(m.text(t),{TIMES:/THEY ADD UP TO 546/,BOUNCE:/THANKS FOR PLAYING/,LIFE:/GENERATIONS/}[name])
}
console.log(JSON.stringify(report,null,2))
