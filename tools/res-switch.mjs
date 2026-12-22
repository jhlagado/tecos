// The loads at Run and at the return: a missing, changed or unreadable
// BASE.COM, a retry, and what must outlive a run. After every failure the
// document saves byte for byte and the clipboard is whole.
// node tools/res-switch.mjs TECOS [run|return|ends|drive|card] [CASE]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at,cursorRow,watchIndex} from './res-boot.mjs'
const com='build/packed.com',map='build/packed.json',only=process.argv[3],pick=process.argv[4]
const part=n=>!only||only===n
const s=JSON.parse(read(map)),on=at(com,map),base=read(com)
// Copies of BASE.COM with one byte of a part's stamp changed.
const spoil=address=>{const b=Buffer.from(base);b[address-256]^=255;return b}
const partAt={run:256+128*base[s.RUNPART-256+1],maths:256+128*base[s.MATHPART-256+1],edit:256+16384}
const rows=['10 REM first','20 INPUT A','30 PRINT "SUM";A+1','40 PRINT 1/0','50 REM last']
const maths=['10 REM first','20 INPUT A','30 PRINT "ROOT";SQR(A)','40 PRINT 1/0','50 REM last']
const note=/Cannot load BASE\.COM/,retry=/Key to retry\s+A removed card needs a reset,\s+which loses the program$/

function session(lines,start={}) {
  const doc=Buffer.from(lines.join('\r')+'\x1a')
  const {m,disk}=boot({'BASE.COM':base,'P.BAS':doc,...start.build?{'BASEC.COM':read('dist/BASEC.COM'),'BASEC.RTL':read('dist/BASEC.RTL')}:{},...Object.fromEntries(Object.entries(partAt).map(([n,p])=>[n.toUpperCase()+'.BAD',spoil(p)]))},start.drive)
  if(start.drive)m.command(start.drive+':')
  watchIndex(m,s,on)
  const word=p=>m.read(p)+256*m.read(p+1)
  // Card transfers fail from the COUNTth on, as they do with no card.
  let fault=null
  const step=m.step.bind(m)
  m.step=()=>{
    if(fault&&m.pc===m.sym(fault.entry)&&fault.count--<=0){
      fault.count=0;fault.hits++
      m.cpu.cpu.a=5;m.cpu.cpu.pc=m.sym('SDFAIL')
    }
    // Between a load that failed and the next one that works, nothing may
    // run in the memory that the parts share.
    if(t.failed)assert(m.pc<s.RUNORG||m.pc>=s.RUNFOOT,'runs in a part that is not whole')
    return step()
  }
  const t={m,disk,word,from:0,
    fail(count,entry='SDREAD'){fault={entry,count,hits:0}},
    mend(){const n=fault.hits;fault=null;assert(n>0,'no transfer failed')},
    // Take BASE.COM away, or put a file in its place, through Tecos, which
    // keeps the directory in memory. The registers come back as they were.
    rename(from,to){
      const name=n=>{const [a,b='']=n.split('.');return [0,...Buffer.from(a.padEnd(8)+b.padEnd(3))]}
      const cpu=m.cpu.cpu,ret=cpu.pc,sp=cpu.sp
      const keep=Object.entries(cpu).filter(([k,v])=>typeof v!=='object'||/^flags/.test(k)).map(([k,v])=>[k,typeof v==='object'?{...v}:v])
      ;[...name(from),0,0,0,0,...name(to),0,0,0,0].forEach((b,i)=>m.write(128+i,b))
      cpu.sp=sp-2;m.write(sp-2,ret&255);m.write(sp-1,ret>>8)
      Object.assign(cpu,{pc:5,b:0,c:23,d:0,e:128})
      m.runUntil(()=>m.pc===ret&&cpu.sp===sp,50e6,'rename')
      assert.equal(cpu.a,0,'rename '+from)
      for(const [k,v] of keep)if(typeof v==='object')Object.assign(cpu[k],v);else cpu[k]=v
    },
    put(part){
      if(t.away)t.away===true?0:t.rename('BASE.COM',t.away)
      else t.rename('BASE.COM','GOOD.COM')
      t.away=part==='good'?false:part?part.toUpperCase()+'.BAD':true
      if(t.away!==true)t.rename(t.away||'GOOD.COM','BASE.COM')
    },
    until(stop,what){m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length&&stop()},400e6,what)},
    key(k){t.from=m.output.length;m.enqueueInput(k,'matrix')},
    text:()=>m.text(t.from),
    // Wait for the editor to want a key, and for the program to.
    edit(what){t.until(()=>on(m,'EDKEY')&&m.cpu.cpu.sp>=s.EDSTKTOP-24&&m.cpu.cpu.sp<=s.EDSTKTOP&&m.read(s.EDITORG+5)===(s.EDFILE&255),what);return t.text()},
    // A wait for a key after some text.
    says(what,want){t.until(()=>on(m,'RAWPOLL')&&want.test(t.text()),what);return t.text()},
    clip:()=>Buffer.from(Array.from({length:word(s.CLIP)-s.FOOT},(_,i)=>m.read(s.FOOT+i))).toString('latin1'),
    // Save under another name and compare the whole listing.
    same(what){
      const name='COPY'+(t.copies=(t.copies??0)+1)+'.BAS'
      t.key('\x13');t.edit(what+' save')
      t.key(name+'\r');t.edit(what+' saved')
      assert.equal(Buffer.from(disk.read(name)).toString('latin1').split('\x1a')[0].replace(/\r\n/g,'\r').replace(/\r$/,''),lines.join('\r'),what)
      assert.equal(t.clip(),t.held,what+' clipboard')
      assert.deepEqual(disk.verify(),[],what)
    }
  }
  m.type((start.with??'')+'BASE P\r');t.edit('open')
  // Copy the first row, or all of them, so that the clipboard is in use.
  const rows=start.all?lines.length:1
  for(let i=1;i<rows;i++)m.enqueueInput('\x1b[1;2B','matrix')
  t.edit('select')
  m.enqueueKey(38,1);t.edit('copy')
  t.held=lines.slice(0,rows).join('\r')+'\r'
  assert.equal(t.clip(),t.held)
  return t
}
let checks=0
const done=()=>checks++
// Answer the program, and check what it prints before its error and the
// row the editor returns to.
function finish(t,what,want) {
  t.says(what+' question',/\? $/)
  t.key('9\r')
  const out=t.edit(what+' end')
  assert.match(out,want,what)
  assert.match(out,/DIVISION BY ZERO ERROR IN 40/,what)
  t.key(' ');t.edit(what+' page')
  assert.equal(cursorRow(t.m,s),'40 PRINT 1/0',what)
  t.same(what)
}

// The interpreter cannot be used. The editor is still there and says so.
if(part('run')){
  const t=session(rows)
  const refused={
    'run missing':()=>t.put(null),
    'run changed':()=>t.put('run'),
    'run unreadable':()=>{t.put('good');t.fail(0)}
  }
  for(const [what,spoilt] of Object.entries(refused)){
    spoilt()
    t.key('\x12')
    assert.match(t.edit(what),note,what)
    if(what==='run unreadable')t.mend()
    t.key(' ');t.edit(what+' page')
    assert.equal(t.word(s.FAULTNO),0)
    t.same(what);done()
  }
  t.put('good')
  t.key('\x12');finish(t,'run mended',/SUM 10/);done()
}
// The row index lies above the clipboard. A refused Run writes there: its
// stack when the clipboard ends just below RUNFOOT, and the clipboard when
// it is moved aside if it is over half the gap. Up must build the index
// again.
if(part('run'))for(const [what,size,width] of [['clip below the stack',s.RUNFOOT-s.FOOT-24,12],['clip over half the gap',12500,50]]){
  if(pick&&pick!==what)continue
  const lines=Array.from({length:Math.floor(size/width)},(_,i)=>(i+1+' REM ').padEnd(width-1,'x'))
  lines[0]=lines[0].padEnd(width-1+size%width,'x')
  const t=session(lines,{all:true})
  assert.equal(t.clip().length,size)
  t.key('\x1b[A');t.edit(what+' up')
  assert.equal(t.m.read(s.PKINDEXV),255,what+' index')
  const at=t.word(s.CLIP),index=()=>Array.from({length:2*Math.ceil(lines.length/16)},(_,i)=>t.m.read(at+i)).join()
  const before=index()
  t.put(null);t.key('\x12')
  assert.match(t.edit(what),note,what)
  assert.notEqual(index(),before,what+' leaves the index alone')
  t.key(' ');t.edit(what+' page')
  t.key('\x1b[A');t.edit(what+' up again')
  assert.equal(cursorRow(t.m,s),lines.at(-3),what)
  t.put('good');t.same(what);done()
}
// The card fails with part of the interpreter over the editor. The core
// asks, as often as it takes.
if(part('run')){
  const t=session(rows),what='run part way'
  t.fail(8)
  t.key('\x12');t.says(what,retry)
  assert.notEqual(t.m.read(s.EDITORG+5),s.EDFILE&255,'the editor is overwritten')
  t.failed=true
  t.key(' ');t.says(what+' again',retry)
  t.failed=false
  t.mend()
  t.key(' ');finish(t,what,/SUM 10/);done()
}
// The maths part is missing, changed or unreadable.
if(part('run'))for(const what of ['maths missing','maths changed','maths unreadable']){
  const t=session(maths)
  if(what==='maths changed')t.put('maths')
  t.key('\x12')
  // The interpreter is loaded and the maths part is next.
  t.m.runUntil(()=>{if(t.m.pending?.length)t.m.pumpInput();return on(t.m,'LDMATHS')},400e6,what)
  if(what==='maths missing')t.put(null)
  if(what==='maths unreadable')t.fail(3)
  t.says(what,retry)
  if(what==='maths unreadable')t.mend();else t.put('good')
  t.key(' ');finish(t,what,/ROOT 3/);done()
}
// The editor cannot be loaded after the run.
if(part('return'))for(const what of ['return missing','return changed','return unreadable','return part way']){
  const t=session(rows)
  t.key('\x12');t.says(what+' question',/\? $/)
  if(what==='return missing')t.put(null)
  else if(what==='return changed')t.put('edit')
  else t.fail(what==='return part way'?6:0)
  t.key('9\r');t.says(what,retry)
  assert.match(t.text(),/SUM 10/,what)
  t.failed=true
  t.key(' ');t.says(what+' again',retry)
  t.failed=false
  if(/missing|changed/.test(what))t.put('good');else t.mend()
  t.key(' ')
  assert.match(t.edit(what+' mended'),/DIVISION BY ZERO ERROR IN 40/,what)
  t.key(' ');t.edit(what+' page')
  assert.equal(cursorRow(t.m,s),'40 PRINT 1/0',what)
  t.same(what);done()
}
// Each way a run ends, and the row the page comes back to.
if(part('ends')){
  const ends=[
    ['END',['10 REM first','20 PRINT "OK":END','30 REM last'],/OK\s*\[Edit\]$/,'10 REM first'],
    ['off the end',['10 REM first','20 PRINT "OK"'],/OK\s*\[Edit\]$/,'10 REM first'],
    ['STOP',['10 REM first','20 PRINT "OK"','30 STOP'],/OK/,null],
    ['Break',['10 REM first','20 PRINT "OK"','30 GOTO 30'],/Break in 30/,'30 GOTO 30'],
    ['link',['10 REM first','20 PRINT "OK"','30 GOTO 99'],/Missing label/,'30 GOTO 99']
  ]
  for(const [what,lines,want,row] of ends){
    const t=session(lines)
    t.key('\x12')
    if(what==='Break'){t.m.runUntil(()=>{if(t.m.pending?.length)t.m.pumpInput();return /OK/.test(t.text())},400e6,what);for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,true)}
    // Ctrl and C stay down until the program sees them.
    if(what==='Break'){
      t.m.runUntil(()=>on(t.m,'BRSTOP'),400e6,what)
      for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,false)
    }
    const out=t.edit(what)
    assert.match(out,want,what)
    if(what==='link')assert.doesNotMatch(out,/OK/,what)
    t.key(' ');t.edit(what+' page')
    if(row)assert.equal(cursorRow(t.m,s),row,what)
    t.same(what);done()
  }
}
// The card is pulled out. Put back, it is no use until a reset, so no key
// can load BASE.COM again. At Run the editor is whole and the program is
// there to see, and a save fails without losing it.
if(part('card')){
  const t=session(rows),what='card out at Run',image=t.m.sdImage
  const memory=()=>Buffer.from(Array.from({length:t.word(6)-t.word(s.MEMTOP)},(_,i)=>t.m.read(t.word(s.MEMTOP)+i))).toString('hex')
  const before=memory()
  t.m.swapCard(null)
  for(const card of [null,image]){
    if(card)t.m.swapCard(card)
    t.key('\x12');assert.match(t.edit(what),note,what)
    assert.doesNotMatch(t.text(),/retry/,what)
    t.key(' ');t.edit(what+' page')
    t.key('\x13');t.edit(what+' save')
    t.key('OUT.BAS\r');assert.match(t.edit(what+' saved'),/FILE I\/O/,what)
    t.key(' ');t.edit(what+' page')
    assert.equal(memory(),before,what);assert.equal(t.clip(),t.held,what)
    assert.equal(cursorRow(t.m,s),rows[0],what)
  }
  done()
}
if(part('card')){
  const t=session(rows),what='card out while running',image=t.m.sdImage
  t.key('\x12');t.says(what+' question',/\? $/)
  t.m.swapCard(null)
  t.key('9\r');t.says(what,retry)
  t.failed=true
  t.key(' ');t.says(what+' again',retry)
  t.m.swapCard(image)
  t.key(' ');t.says(what+' and back',retry)
  t.failed=false
  t.m.reset()
  t.m.runUntil(()=>t.m.ready(),200e6,'reset')
  assert.deepEqual(t.disk.verify(),[],what);done()
}
// A program leaves another drive or user area selected. The editor loads,
// saves where it did before and finds the compiler.
if(part('drive'))for(const [what,call,start] of [
  ['drive B',['C=14,E=1'],{}],
  ['drive A, from B',['C=13'],{drive:'B'}],
  ['drive A, named B',['C=14,E=0'],{drive:'B',with:'B:'}],
  ['no such drive',['C=14,E=15'],{}],
  ['user 3',['C=32,E=3'],{}],
  ['both',['C=32,E=31','C=14,E=1'],{}],
  ['page zero',null,{}]
]){
  if(pick&&pick!==what)continue
  const t=session(['10 REM first','20 DEF CALL BD=5',call?call.map(c=>'CALL BD,'+c).join(':').replace(/^/,'30 '):'30 POKE 80,2','40 PRINT "SUM 1"','50 REM last'],{...start,build:true})
  t.key('\x12')
  t.until(()=>/to retry/i.test(t.text())||/\[Edit\]$/.test(t.text()),what)
  assert.doesNotMatch(t.text(),/retry/i,what)
  t.edit(what);t.key(' ');t.edit(what+' page')
  t.same(what)
  t.key('\x12');assert.match(t.edit(what+' again'),/SUM 1/,what)
  t.key(' ');t.edit(what+' again page')
  t.key('\x02')
  assert.match(t.edit(what+' build'),/COM WRITTEN/,what)
  assert.deepEqual(t.disk.verify(),[],what);done()
}
// RND goes on from one run to the next, as in one run.
if(part('ends')){
  const draw=(lines,runs)=>{
    const t=session(lines);let all=''
    for(let i=0;i<runs;i++){
      t.key('\x12');all+=t.edit('RND').replace(/\x1b\[2J\x1b\[H|\[Edit\]/g,' ')
      t.key(' ');t.edit('RND page')
    }
    return all.trim().split(/\s+/)
  }
  const once=draw(['10 REM first','20 PRINT RND(1)','30 PRINT RND(1)'],1)
  const twice=draw(['10 REM first','20 PRINT RND(1)'],2)
  assert.equal(once.length,2)
  assert.notEqual(once[0],once[1])
  assert.deepEqual(twice,once,'RND after a run');done()
}
// The card fails as END closes a file. The editor says so.
if(part('ends')){
  const lines=['10 REM first','20 OPEN 1,"OUT.DAT","W"','30 PRINT#1,"X"','40 INPUT A'],what='close'
  const t=session(lines)
  t.key('\x12');t.says(what+' question',/\? $/)
  t.fail(0,'SDWRITE')
  t.key('1\r')
  assert.match(t.edit(what),/FILE I\/O/,what)
  t.mend()
  t.key(' ');t.edit(what+' page')
  t.same(what);done()
}
// The card fails while the editor saves. The document stays.
if(part('ends')){
  const t=session(rows),what='save'
  t.fail(0,'SDWRITE')
  t.key('\x13');t.edit(what+' prompt')
  t.key('LOST.BAS\r')
  assert.match(t.edit(what),/FILE I\/O/,what)
  t.mend()
  t.key(' ');t.edit(what+' page')
  t.same(what);done()
}
console.log('Loads and returns passed',checks)
