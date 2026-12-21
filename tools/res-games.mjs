import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {boot} from './res-boot.mjs'
const s=JSON.parse(readFileSync('build/packed.json'))
const base=readFileSync('build/packed.com')
const report={
  bytes:base.length,sha256:createHash('sha256').update(base).digest('hex'),
  resident:s.IMAGEEND-256,work:s.BZSTACK-s.WORK,stack:s.BZSTKTOP-s.BZSTACK,
  fileBuffers:s.PKLINE-s.FILEFCB,scratch:s.KEYBASE-s.PKLINE,keys:s.KEYEND-s.KEYBASE,
  textBase:s.TEXTBASE,workloads:{}
}
for(const name of ['TIMES','LIFE','BOUNCE','CAVERNS']){
  const {m,disk}=boot({'BASE.COM':base})
  const word=p=>m.read(p)+256*m.read(p+1)
  const src=Buffer.from(disk.read(name+'.BAS'))
  m.type('BASE '+name+'\r')
  const from=m.output.length
  m.runUntil(()=>m.pc===s.EDKEY,250e6,name+' open')
  const run=report.workloads[name]={ceiling:word(6),available:word(6)-s.TEXTBASE}
  if(name==='CAVERNS' && /Out of memory/i.test(m.text(from))){
    assert.equal(word(s.TEXTEND),s.TEXTBASE+3)
    run.open='Out of memory'
    continue
  }
  run.packed=word(s.TEXTEND)-s.TEXTBASE
  run.remaining=word(6)-word(s.TEXTEND)-2
  run.cells=m.read(s.NNUM)*4+m.read(s.NSTR)*3
  assert(word(s.TEXTEND)>s.TEXTBASE+3)
  m.type('\x13CHECK.BAS\r')
  m.runUntil(()=>m.pc===s.EDKEY,250e6,'save')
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
  m.type('\x12')
  const until=m.cycles+200e6
  while(m.pc!==s.EDPAUSE && m.pc!==s.EDKEY && m.cycles<until){
    if(m.pending?.length)m.pumpInput()
    if(m.pc===s.RUNSTMT){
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
  assert.equal(m.pc,s.EDPAUSE)
  if(name==='LIFE'||name==='BOUNCE'){
    run.interval=hits[2]-hits[0]
    assert(run.interval<=(name==='LIFE'?11370879:219856))
  }
  run.result=m.text(t).trim().split('\r\n').filter(Boolean).at(-2).replaceAll('\x1b[2J\x1b[H','')
  assert.match(m.text(t),{TIMES:/THEY ADD UP TO 546/,BOUNCE:/THANKS FOR PLAYING/,LIFE:/GENERATIONS/}[name])
}
console.log(JSON.stringify(report,null,2))
