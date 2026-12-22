// Compare the two resident COMs on fresh copies of the same revision 51 card.
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {createHash} from 'node:crypto'
import {benchmarks} from '../test/statements.mjs'
import {boot} from './res-boot.mjs'

const hash=b=>createHash('sha256').update(b).digest('hex')
const symbols=name=>JSON.parse(read('build/'+name+'.json'))
const versions=[
  {s:symbols('symbols'),base:read('build/BASE.COM')},
  {s:symbols('packed'),base:read('build/packed.com')}
]
assert.deepEqual(versions[0].base,read('test/baseline/BASE.COM'))
const report={images:versions.map(({s,base})=>({sha256:hash(base),bytes:base.length,text:s.TEXTBASE})),examples:{},loops:[]}

function session({s,base},source,name='TEST'){
  const files={'BASE.COM':base}
  if(source!==undefined)files[name+'.BAS']=Buffer.from(source.replaceAll('\r','\r\n')+'\x1a')
  const {m,disk}=boot(files)
  const word=p=>m.read(p)+256*m.read(p+1)
  const stats={}
  let stack=0,peak=0,reserved=0
  function step(){
    if(m.pending?.length)m.pumpInput()
    const pc=m.pc
    if(pc>=256&&pc<s.IMAGEEND)stack=Math.max(stack,s.BZSTKTOP-m.cpu.cpu.sp)
    if(pc===s.PKBOUND)reserved=Math.max(reserved,m.cpu.cpu.h*256+m.cpu.cpu.l-word(s.NEWTAIL))
    if(pc===s.PKSIZE)peak=Math.max(peak,m.cpu.cpu.d*256+m.cpu.cpu.e-word(s.NEWTAIL))
    m.step()
  }
  function until(pc,budget=300e6){
    const start=m.cycles
    while(m.pc!==pc){
      if(m.cycles-start>budget)throw Error(name+' '+pc+' '+m.text().slice(-120))
      step()
    }
    return m.cycles-start
  }
  const begin=m.output.length
  m.type('BASE '+name+'\r')
  until(s.EDLOAD)
  stack=0
  stats.open=until(s.EDKEY)
  stats.editorStack=stack
  if(s.PKSIZE)Object.assign(stats,{stagedRow:peak,reserved})
  if(/Out of memory|FILE I\/O/i.test(m.text(begin)))return {stats,failed:true}
  function key(k){
    const start=m.cycles
    m.type(k)
    if(m.pc!==s.EDKEY)until(s.EDKEY)
    return m.cycles-start
  }
  function run(timing=false){
    const out={},hits=[]
    m.enqueueInput('\x12','matrix')
    until(s.PRUN??s.EDRUN)
    out.prepare=until(s.EDREADY)
    until(s.RUNPROG)
    const start=m.cycles,from=m.output.length
    stack=0
    until(s.RUNLINE)
    const heap=()=>word(s.RT_CTX+12)-word(s.RT_CTX+10)
    out.heap=heap()
    out.frames=word(s.RT_CTX+20)-word(s.VAREND)
    out.sampledLow=out.heap
    let ints=0
    while(m.pc!==s.EDDONE){
      if(m.pc===s.EDFAULT||m.cycles-start>250e6)throw Error(name+' '+m.text(from).slice(-100))
      if(m.pc===s.IOPBYTE)ints++
      if(m.pc===s.RUNSTMT){
        out.sampledLow=Math.min(out.sampledLow,heap())
        const no=word(s.RT_CTX)
        if(timing&&no===20)out.begin??=m.cycles
        if(timing&&no===50)out.ticks??=m.cycles-out.begin
        if(name==='TIMES'&&no===50)m.enqueueInput('SAM\r','matrix')
        if(name==='TIMES'&&no===70)m.enqueueInput('7\r','matrix')
        if((name==='LIFE'&&no===360)||(name==='BOUNCE'&&no===640)){
          assert(m.read(m.sym('VCLAIM'))&16)
          hits.push(m.cycles)
          if(hits.length===3)m.enqueueInput('q','matrix')
        }
      }
      step()
    }
    out.execute=m.cycles-start
    out.stack=stack
    if(s.IOPBYTE)out.integerBytes=ints
    if(name==='LIFE'||name==='BOUNCE'){
      assert(hits.length>=3)
      out.interval=hits[2]-hits[0]
    }
    const text=m.text(from).trim()
    const cells=Buffer.from(Array.from({length:m.read(s.NNUM)*4},(_,i)=>m.read(word(s.VARBASE)+i)))
    out.finish=until(s.EDPAUSE)
    m.type(' ')
    out.redraw=until(s.EDKEY)
    return {out,text,cells}
  }
  return {stats,run,key,disk}
}

for(const name of ['TIMES','LIFE','BOUNCE','CAVERNS']){
  report.examples[name]=versions.map(v=>{
    const {stats,run,failed}=session(v,undefined,name)
    if(name==='CAVERNS'){assert(failed);return {...stats,rejected:true}}
    const {out,text}=run()
    assert.match(text,{TIMES:/THEY ADD UP TO 546/,BOUNCE:/THANKS FOR PLAYING/,LIFE:/GENERATIONS/}[name])
    return {...stats,...out}
  })
  const [a,b]=report.examples[name]
  if(a.interval){console.error(name,a.interval,b.interval);assert(b.interval<=(name==='LIFE'?11370879:219856))}
  console.error(name,a.heap,b.heap)
}
const loops=['I%=I%+1','I%=I%+256','X=X+1.25','A%(1)=A%(1)+1',
  'X=X+Y','IF I%<5 THEN I%=I%+1','A$="HELLO"','X=1','K%=1']
for(const body of loops){
  const text='10 FOR N%=1 TO 90\r20 '+body+'\r30 NEXT\r40 PRINT I%,K%,X'
  const check=body.startsWith('A%')?',A%(1)':body.startsWith('A$')?',A$':''
  const [a,b]=versions.map(v=>session(v,text+check).run())
  if(check)assert(a.text.endsWith(check===',A$'?'HELLO':'90'))
  assert.equal(a.text,b.text)
  console.error(body,a.out.execute,b.out.execute)
  report.loops.push({body,released:a.out.execute,native:b.out.execute,integerBytes:b.out.integerBytes})
}
assert.equal(report.loops[0].integerBytes,90)
const floats='10 FOR I%=1 TO 2\r20 A=1.23456789:B=9.87654321E-7:C=SQR(A):D=A^2:E=SIN(B):F=1.0/3\r30 NEXT'
const [a,b]=versions.map(v=>session(v,floats))
const expected=a.run().cells
assert.equal(expected.length,28)
for(let i=0;i<2;i++)assert.deepEqual(b.run().cells,expected)
report.cells=expected.toString('hex')
// Cross the byte boundary with both word and floating left operands.
const mixed='10 I%=255:J%=I%+1:K%=J%-255\r20 X=1.5:Y=X+255:Z=X+256\r30 PRINT I%;J%;K%;Y;Z'
const [first,second]=versions.map(v=>session(v,mixed).run())
assert.equal(first.text.replace(/\s+/g,' '),'255 256 1 256.5 257.5')
assert.equal(second.text,first.text)
assert.deepEqual(second.cells,first.cells)
report.mixed=second.cells.toString('hex')
report.edit=versions.map(v=>{
  const e=session(v,'10 PRINT 1\r20 END')
  e.key('\x1b[F')
  const insert=e.key(' ')
  const commit=e.key('\x1b[B')
  e.key('\x13SAVE.BAS\r')
  assert.equal(Buffer.from(e.disk.read('SAVE.BAS')).toString().split('\x1a')[0],'10 PRINT 1 \r\n20 END')
  assert.equal(e.run().text,'1')
  return {insert,commit}
})
function time(v,statement,expected){
  const source='10 A$="":B$="X":T%=0:DIM X(10):X=0:K%=0\r20 FOR I%=1 TO 100\r30 '+statement+'\r40 NEXT\r50 PRINT T%;X;K%:END'
  const {out,text}=session(v,source).run(true)
  assert.equal(text.replace(/\s+/g,' '),expected)
  return out.ticks
}
const empty=time(versions[1],'REM','0 0 0')
const control=versions.map(v=>time(v,':','0 0 0'))
report.control={empty,control}
report.statements=benchmarks.map(([statement,expected,limit])=>{
  const ticks=versions.map(v=>time(v,statement,expected))
  const cycles=(ticks[1]-empty)/100
  const paired=ticks.map((t,i)=>(t-control[i])/100)
  console.error(statement,cycles,limit)
  return {statement,cycles,limit,paired,ticks}
})
console.log(JSON.stringify(report,null,2))
for(const [name,[released,native]] of Object.entries(report.examples)){
  if(native.rejected)continue
  assert(native.prepare<released.prepare,name+' preparation')
  assert(native.execute<=released.execute,name+' execution')
  if(released.interval)assert(native.interval<=released.interval,name+' graphics')
}
for(const row of report.loops)assert(row.native<=row.released,row.body)
for(const row of report.statements){
  assert(row.cycles<=row.limit,row.statement+' historical')
  assert(row.paired[1]<=row.paired[0],row.statement+' paired')
  assert(row.ticks[1]<=row.ticks[0],row.statement+' elapsed')
}
