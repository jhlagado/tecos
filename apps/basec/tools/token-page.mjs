// Stage 3 checks. The independent ASCII oracle lives in this test only.
import assert from 'node:assert/strict'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { PassThrough } from 'node:stream'
import { Arena,base,ceiling,components } from './token-arena.mjs'
import { Editor } from './token-editor.mjs'
import { scanCosts } from './token-row.mjs'
import { readSource } from './token-audit.mjs'
import { unpack } from './token-pack.mjs'
import { terminal,save,read } from './token-terminal.mjs'

const report={components,base,ceiling,scanCosts,examples:{}}
const open=(e,text)=>e.open([Buffer.from(text)],'scratch')
const check=(e,text)=>{
  e.flush()
  const d=e.doc
  assert.equal(unpack(d.buffer,true).source,text)
  assert.equal(Buffer.concat([...d.save()]).toString(),text.replaceAll('\r','\r\n')+'\x1a')
  let at=d.first
  for(let i=0;i<d.count;i++){
    assert.equal(d.seek(i),at)
    at=d.arena.call('ADVANCE',at).hl
  }
  assert.equal(at,d.seek(d.count))
  assert(d.arena.call('SEEK',0,0,d.count+1).carry)
}
function state(e) {
  return [e.dirty,e.name,e.row,e.col,e.goal,e.anchor,e.pending,e.text,
    Buffer.from(e.doc.buffer),Buffer.from(e.doc.mem.subarray(e.doc.clip,e.doc.arena.high))]
}
function refuse(e,fn,why) {
  const before=state(e)
  assert.throws(fn,why)
  assert.deepEqual(state(e),before)
}
function moves() {
  const a=new Arena(),m=a.mem
  for(const n of [0,1,2,127,254,255,256,257,512])
    for(const cut of [0,1,127,255,256])
      for(const gap of [0,1,255,256]) {
        const from=base+3,end=from+cut+n,limit=from+gap+n
        for(let i=0;i<1024;i++) m[base+i]=i%251
        const before=Buffer.from(m.subarray(base,base+1024))
        assert.throws(()=>a.splice(from,from+cut,gap,end,limit-1),/full/)
        assert.deepEqual(m.subarray(base,base+1024),before)
        const top=a.splice(from,from+cut,gap,end,limit)
        assert.deepEqual(m.subarray(from+gap,top),before.subarray(3+cut,3+cut+n))
      }
  report.moves=a.costs
}
moves()
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) {
  const e=new Editor(), d=e.doc, source=readSource(name)
  open(e,source)
  check(e,source)
  const rows=source.split('\r')
  for(let i=0;i<rows.length;i++) {
    assert.equal(e.text,rows[i])
    e.travel(1)
  }
  const link=e.link()
  assert(!link.error)
  check(e,source)
  const stats=report.examples[name]={ascii:source.length,packed:d.used,rows:d.count,
    index:2*Math.ceil(d.count/16),workspace:d.clip-d.limit,free:d.limit-d.top,
    link:link.cycles,highWater:d.arena.costs}
  e.travel(9-e.row)
  e.edge(true)
  e.insert(' ')
  assert(!e.link().error)
  stats.edited=d.used
  e.backspace()
  check(e,source)
  const screen=[...e.screen(20,10)]
  assert.equal(screen.length,9)
  assert.equal(screen.filter(x=>x.x).length,1)
  assert(screen.every(x=>x.x<=20 && x.text.length<=20))
  if (name==='CAVERNS') {
    e.travel(18,true)
    refuse(e,()=>e.copy(),/full/)
    refuse(e,()=>open(e,source),/full/)
    check(e,source)
  }
}
{
  const e=new Editor(),d=e.doc
  for (const text of ['','\r','\r\r','10 END','10 END\r','\t\r\r','10 PRINT "']) {
    open(e,text)
    check(e,text)
    e.travel(100)
    e.edge(true)
    e.split()
    check(e,text+'\r')
    e.backspace()
    check(e,text)
  }
  open(e,'10 PRINT "')
  assert.deepEqual(e.link(),{error:'unfinished',row:0})
  e.edge(true)
  e.insert('"')
  assert(!e.link().error)
  open(e,'63999 GOTO 32768 :END\r32768 END')
  assert(!e.link().error)
  e.travel(1)
  e.split()
  assert(!e.link().error)
  e.remove()
  assert.deepEqual(e.link(),{error:'undefined',row:0})
  e.travel(1)
  for (const c of '32768 END') e.insert(c)
  assert(!e.link().error)
  e.travel(1)
  e.backspace()
  check(e,'63999 GOTO 32768 :END\r32768 END')
  e.travel(-1,true)
  e.copy()
  e.paste()
  assert.deepEqual(e.link(),{error:'duplicate',row:3})
  e.travel(-1,true)
  e.copy(true)
  check(e,'63999 GOTO 32768 :END\r32768 END\r')
  e.travel(-2)
  assert(e.find('GOTO','GOSUB'))
  assert(e.find('GOSUB'))
  check(e,'63999 GOSUB 32768 :END\r32768 END\r')
  open(e,'')
  e.paste()
  check(e,'63999 GOTO 32768 :END\r32768 END\r')
  open(e,'10 DEFINT A\r20 PRINT A')
  assert(e.find('DEFINT','DEFSTR'))
  check(e,'10 DEFSTR A\r20 PRINT A')
  assert(!e.link().error)
  open(e,'1REM'+'x'.repeat(250)+'\r2REM'+'y'.repeat(251))
  assert.equal(d.seek(1)-d.first,255)
  assert.equal(d.seek(2)-d.seek(1),258)
  e.travel(1)
  refuse(e,()=>e.insert('x'),/long/)
  refuse(e,()=>e.backspace(),/long/)
  e.travel(-1,true)
  refuse(e,()=>open(e,'x'.repeat(256)),/long/)
  e.copy(true)
  check(e,'')
  e.insert('x')
  e.copy(true)
  e.paste()
  check(e,'x\r')
}
{
  const e=new Editor(),d=e.doc
  d.change(0,0,Array(2049).fill(''),true)
  assert.equal(d.clip-d.limit,514)
  check(e,'\r'.repeat(2049))
  assert(!e.link().error)
  e.remove()
  assert.equal(d.clip-d.limit,512)
  check(e,'\r'.repeat(2048))
  open(e,'\r'.repeat(253)+'10  END\r20  END')
  e.split()
  check(e,'\r'.repeat(254)+'10  END\r20  END')
  e.backspace()
  check(e,'\r'.repeat(253)+'10  END\r20  END')
}
{
  const e=new Editor(new Arena(550))
  open(e,'1 END\r')
  e.copy()
  e.travel(1)
  for(const c of 'x'.repeat(32)) e.insert(c)
  refuse(e,()=>e.travel(-1),/full/)
  refuse(e,()=>e.split(),/full/)
  refuse(e,()=>e.paste(),/full/)
  refuse(e,()=>open(e,'y'.repeat(60)),/full/)
  refuse(e,()=>e.open((function*(){yield Buffer.from('2 END\r');throw Error('disk')})()),/disk/)
  e.save((name,stream)=>assert.equal(Buffer.concat([...stream]).toString(),
    '1 END\r\n'+'x'.repeat(32)+'\x1a'))
  e.remove()
  assert(e.dirty)
  check(e,'1 END\r')
}
{
  // A clipboard larger than the entire overlay overwrites the old
  // sparse index. Include spelling entries and an uncommitted last row.
  const e=new Editor()
  const block=Array.from({length:48},(_,i)=>i+'  Rem line '+i+'  \r').join('')
  open(e,block)
  e.travel(47,true)
  e.copy(true)
  check(e,'')
  for (const c of '80 END') e.insert(c)
  e.paste()
  check(e,block+'80 END')
  assert(!e.link().error)
  e.travel(47,true)
  e.copy()
  e.paste()
  check(e,block.split('47  Rem')[0]+block+'47  Rem line 47  \r80 END')
}
{
  const e=new Editor()
  open(e,'1 END\rX')
  e.copy()
  e.travel(1)
  e.edge(true)
  e.backspace()
  e.paste()
  check(e,'1 END\r1 END\r')
  assert.equal(e.doc.count,2)
  assert(e.doc.final)
  open(e,'5 PRINT A$\r10 DEFSTR A\r20 PRINT A')
  e.travel(1)
  e.copy(true)
  check(e,'5 PRINT A$\r20 PRINT A')
}
{
  // Cutting a default declaration can grow the name dictionary.
  const def='10 DEFSTR A-Z\r',body='20 PRINT '+[...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'].join(',')
  const source=def+body
  const trial=new Editor()
  open(trial,source)
  const before=trial.doc.used
  trial.copy(true)
  check(trial,body)
  const after=trial.doc.used
  assert(after>before)
  const exact=after+512+def.length
  report.cut={before,after,clipboard:def.length,exact}
  for(const capacity of [exact-1,exact]) {
    const e=new Editor(new Arena(capacity))
    for (const c of 'x'.repeat(19)) e.insert(c)
    e.copy()
    open(e,source)
    if (capacity<exact) {
      refuse(e,()=>e.copy(true),/full/)
      check(e,source)
    } else {
      e.copy(true)
      assert.equal(e.doc.limit,e.doc.top)
      check(e,body)
    }
  }
}
{
  const dir=mkdtempSync(tmpdir()+'/base-page-'), name=dir+'/A.BAS'
  try {
    writeFileSync(name,'10 END\r\n\x1aignored')
    const e=new Editor()
    e.open(read(name),name)
    e.edge(true)
    e.insert(' ')
    refuse(e,()=>e.save((file,chunks)=>save(file,(function*(){
      yield chunks.next().value
      throw Error('disk')
    })())),/disk/)
    assert.equal(readFileSync(name,'ascii'),'10 END\r\n\x1aignored')
    e.save(save)
    e.open(read(name),name)
    check(e,'10 END \r')
    const input=new PassThrough(),out=new PassThrough()
    input.setRawMode=flag=>{input.isRaw=flag}
    let screen=''
    out.on('data',b=>{screen+=b})
    terminal(e,input,out)
    input.write('\x14END\rSTOP\r\x1b[15~\x13\x11')
    assert.match(screen,/Linked/)
    assert.equal(input.isRaw,false)
    assert.equal(readFileSync(name,'ascii'),'10 STOP \r\n\x1a')
  } finally {rmSync(dir,{recursive:true})}
}
console.log(JSON.stringify(report,null,2))
