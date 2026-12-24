// Run and the return, with both parts in memory and with a load of each: a
// missing, changed or unreadable BASE.COM, a retry, and what must outlive a
// run. After every failure the document saves byte for byte and the clipboard
// is whole. Nothing may write over the part that waits.
// node tools/res-switch.mjs TECOS [shape|grow|run|return|waiting|dma|room|again|save|ends|drive|card] [CASE]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at,cursorRow,watchIndex,watchKept} from './res-boot.mjs'
import {codec,padded} from './res-codec.mjs'
const com='build/packed.com',map='build/packed.json',only=process.argv[3],pick=process.argv[4]
const part=n=>!only||only===n
const s=JSON.parse(read(map)),on=at(com,map),base=read(com)
// Copies of BASE.COM with one byte of a part's stamp changed.
const spoil=address=>{const b=Buffer.from(base);b[address-256]^=255;return b}
const partAt={run:256+128*base[s.RUNPART-256+1],edit:256+128*base[s.EDITPART-256+1]}
const rows=['10 REM first','20 INPUT A','30 PRINT "SUM";A+1','40 PRINT 1/0','50 REM last']
const maths=['10 REM first','20 INPUT A','30 PRINT "ROOT";SQR(A)','40 PRINT 1/0','50 REM last']
// A run finds the clipboard, below the names, at one of these addresses.
// From KEEPTOP both parts stay in memory. Below it the card loads each part,
// and the editor comes back from a load that fails while there is room to
// copy it, from SAFE. In BARE there is none.
const SAFE=s.RUNIDLE+s.SWAPLEN,LOADED=s.KEEPTOP-1500,BARE=SAFE-600
assert(BARE>s.RUNFOOT+100&&SAFE<LOADED)
const e=await codec(process.argv[2],com,map)
const pad=(...a)=>padded(e,...a)
const note=/Cannot load BASE\.COM/,retry=/Key retries, Esc leaves\s+A removed card needs a reset\s+Esc or reset loses the program$/

function session(lines,start={}) {
  const doc=Buffer.from(lines.join('\r')+'\x1a')
  const {m,disk}=boot({'BASE.COM':base,'P.BAS':doc,...start.files,...start.build?{'BASEC.COM':read('dist/BASEC.COM'),'BASEC.RTL':read('dist/BASEC.RTL')}:{},...Object.fromEntries(Object.entries(partAt).map(([n,p])=>[n.toUpperCase()+'.BAD',spoil(p)]))},start.drive)
  if(start.drive)m.command(start.drive+':')
  watchIndex(m,s,on)
  const runs=watchKept(m,s,on),sdread=m.sym('SDREAD'),sdwrite=m.sym('SDWRITE')
  const word=p=>m.read(p)+256*m.read(p+1)
  // Card transfers fail from the COUNTth on, as they do with no card.
  let fault=null
  const step=m.step.bind(m)
  m.step=()=>{
    if(m.pc===sdread)t.reads++
    if(m.pc===sdwrite)t.writes++
    if(fault&&m.pc===m.sym(fault.entry)&&fault.count--<=0){
      fault.count=0;fault.hits++
      m.cpu.cpu.a=5;m.cpu.cpu.pc=m.sym('SDFAIL')
    }
    // Between a load that failed and the next one that works, nothing may
    // run in the memory that the parts share.
    if(t.failed)assert(m.pc<s.RUNORG||m.pc>=s.RUNFOOT,'runs in a part that is not whole')
    return step()
  }
  const t={m,disk,word,from:0,reads:0,writes:0,runs,
    both:()=>m.read(s.BASE+1)===s.KEEPTOP>>8,
    // The program, as it lies in memory, and what a run would find.
    program:()=>Buffer.from(Array.from({length:word(6)-word(s.MEMTOP)},(_,i)=>m.read(word(s.MEMTOP)+i))).toString('hex'),
    place:()=>word(s.MEMTOP)-word(s.CLIP)+word(s.BASE),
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
    // The first time at LABEL, with the last key perhaps still down.
    reach(label,what){m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return on(m,label)},400e6,what+' '+label)},
    key(k){t.from=m.output.length;m.enqueueInput(k,'matrix')},
    text:()=>m.text(t.from),
    // Wait for the editor to want a key, and for the program to.
    edit(what){t.until(()=>on(m,'EDKEY')&&m.cpu.cpu.sp>=s.EDSTKTOP-24&&m.cpu.cpu.sp<=s.EDSTKTOP&&m.read(s.EDITORG+5)===5,what);return t.text()},
    // A wait for a key after some text. The message of a failed load first
    // discards the keys that are waiting.
    says(what,want){t.until(()=>on(m,want===retry?'EDKEY':'RAWPOLL')&&want.test(t.text()),what);return t.text()},
    clip:()=>Buffer.from(Array.from({length:word(s.CLIP)-word(s.BASE)},(_,i)=>m.read(word(s.BASE)+i))).toString('latin1'),
    // Save under another name and compare the whole listing.
    same(what){
      const name='COPY'+(t.copies=(t.copies??0)+1)+'.BAS'
      t.key('\x13');t.edit(what+' save')
      t.key(name+'\r');t.edit(what+' saved')
      assert(disk.list().some(f=>f.name===name),what+' not saved '+JSON.stringify(t.text()))
      assert.equal(Buffer.from(disk.read(name)).toString('latin1').split('\x1a')[0].replace(/\r\n/g,'\r').replace(/\r$/,''),t.lines.join('\r'),what)
      assert.equal(t.clip(),t.held,what+' clipboard')
      assert.deepEqual(disk.verify(),[],what)
    }
  }
  m.type((start.with??'')+'BASE P\r');t.edit('open')
  // Copy the first row, or all of them, so that the clipboard is in use.
  const rows=start.rows??1
  for(let i=1;i<rows;i++)m.enqueueInput('\x1b[1;2B','matrix')
  t.edit('select')
  m.enqueueKey(38,1);t.edit('copy')
  t.lines=lines
  t.held=lines.slice(0,rows).join('\r')+'\r'
  assert.equal(t.clip(),t.held)
  return t
}
let checks=0
const done=()=>checks++
// Answer the program, and check what it prints before its error and the
// row the editor returns to. BOTH says whether the parts share the memory
// during the run.
function finish(t,what,want,both) {
  t.says(what+' question',/\? $/)
  if(both!==undefined)assert.equal(t.both(),both,what+' while running')
  t.key('9\r')
  const out=t.edit(what+' end')
  assert.match(out,want,what)
  assert.match(out,/DIVISION BY ZERO ERROR IN 40/,what)
  t.key(' ');t.edit(what+' page')
  assert.equal(cursorRow(t.m,s),'40 PRINT 1/0',what)
  t.same(what)
}

// The interpreter cannot be used. The editor is still there and says so.
if(part('run')&&!pick){
  const t=session(pad(rows,LOADED))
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
    assert.equal(t.m.read(s.RUNNING),0,what+' leaves a run going')
    t.same(what);done()
  }
  t.put('good')
  t.key('\x12');finish(t,'run mended',/SUM 10/);done()
}
// The row index lies above the clipboard. A refused Run writes there: the
// variables of a run when the clipboard ends where they start, and the
// clipboard when it is moved aside if it is over half the gap. Up must build
// the index again.
if(part('run'))for(const [what,size,width,want] of [['clip below the variables',s.RUNVARS-s.FOOT,12,LOADED],['clip over half the gap',12500,50]]){
  if(pick&&pick!==what)continue
  const lines=Array.from({length:Math.floor(size/width)},(_,i)=>(i+1+' REM ').padEnd(width-1,'x')),n=lines.length
  lines[0]=lines[0].padEnd(width-1+size%width,'x')
  const t=session(pad(lines,want,size),{rows:n})
  assert.equal(t.clip().length,size)
  assert(!t.both(),what)
  t.key('\x1b[A');t.edit(what+' up')
  assert.equal(t.m.read(s.PKINDEXV),255,what+' index')
  const at=t.word(s.CLIP),index=()=>Array.from({length:2*Math.ceil(t.lines.length/16)},(_,i)=>t.m.read(at+i)).join()
  const before=index()
  t.put(null);t.key('\x12')
  assert.match(t.edit(what),note,what)
  assert.notEqual(index(),before,what+' leaves the index alone')
  t.key(' ');t.edit(what+' page')
  t.key('\x1b[A');t.edit(what+' up again')
  assert.equal(cursorRow(t.m,s),lines[n-3],what)
  t.put('good');t.same(what);done()
}
// The card fails with part of the interpreter over the editor. The editor
// comes back whole if a copy of it had room, to the last byte. Without, the
// core asks, as often as it takes. The size is what a run finds, with the
// least that a copy needs and one byte less.
if(part('run'))for(const [what,lines,want,count,safe] of [
  ['copied, first sector',rows,LOADED,1,true],['copied, part way',rows,LOADED,8,true],['copied, last sector',rows,LOADED,-1,true],
  ['least copy',rows,SAFE,-1,true],['one short of a copy',rows,SAFE-1,8,false],['no copy',rows,BARE,-1,false]
]){
  if(pick&&pick!==what)continue
  const t=session(pad(lines,want)),before=t.program()
  assert.equal(t.place(),want,what)
  const loading=()=>t.reach('GOLOAD',what)
  let n=count
  t.key('\x12');loading()
  if(n<0){
    // Count the sectors of a good load, and fail the last one next time.
    const from=t.reads
    t.reach('RUNSTART',what);n=t.reads-from-1
    assert(n>8,what);finish(t,what+' whole',lines===maths?/ROOT 3/:/SUM 10/)
    t.key('\x12');loading()
  }
  t.fail(n)
  if(safe){
    assert.match(t.edit(what),note,what)
    assert.doesNotMatch(t.text(),/retries/,what)
    const file=base.subarray(partAt.edit-256,partAt.edit-256+s.SWAPLEN),own=[s.WANTCOL,s.WDCNT]
    file.forEach((b,i)=>assert(b===t.m.read(s.EDITORG+i)||own.includes(s.EDITORG+i),what+' editor at '+i))
    t.mend();t.key(' ');t.edit(what+' page')
    assert.equal(t.program(),before,what)
    t.same(what+' refused')
    t.key('\x12')
  }else{
    t.says(what,retry)
    assert.notEqual(t.m.read(s.EDITORG+5),5,'the editor is overwritten')
    t.failed=true
    t.key(' ');t.says(what+' again',retry)
    t.failed=false
    // An arrow is a key like any other, and none of it reaches the program.
    t.mend();t.m.enqueueKey(3)
  }
  finish(t,what,lines===maths?/ROOT 3/:/SUM 10/);done()
}
// The editor cannot be loaded after the run.
if(part('return'))for(const what of ['return missing','return changed','return unreadable','return part way']){
  const t=session(pad(rows,LOADED))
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
// An Esc that Tecos took before the message was whole does not answer it. Tecos
// looks at the matrix keyboard for each character of the message and keeps one
// key, so a key that is still down when the load fails is taken, and so is one
// that is tapped while the message prints. One that is let go during the load
// is never seen.
if(part('waiting'))for(const what of ['Esc still down after the load','Esc during the message','Esc let go during the load']){
  if(pick&&pick!==what)continue
  const t=session(pad(rows,LOADED)),esc=down=>t.m.tec1g.applyMatrixKey(1,4,down),kept=()=>t.m.read(t.m.sym('PENDING'))
  t.key('\x12');t.says(what+' question',/\? $/)
  t.fail(6);t.key('9\r')
  t.reach('GOCARD',what)
  // Return is up. Its release is not seen once Tecos keeps another key.
  assert(t.m.pending.every(k=>k.up),what);t.m.pending=[]
  assert.equal(kept(),0,what)
  if(!/during the message/.test(what))esc(true)
  t.reach('LDAGAIN',what)
  assert.equal(kept(),0,what+' in the load')
  if(/let go/.test(what))esc(false)
  if(/during the message/.test(what)){
    t.m.runUntil(()=>/Program kept/.test(t.text()),400e6,what)
    assert(!on(t.m,'RAWPOLL'));esc(true)
  }
  if(!/let go/.test(what)){t.m.runUntil(()=>kept(),400e6,what+' kept');esc(false)}
  t.says(what,retry)
  if(/let go/.test(what))assert.equal(kept(),0,what)
  t.failed=true
  const from=t.m.cycles
  t.m.runUntil(()=>{assert.notEqual(t.m.pc,0,what+' leaves for the shell');return t.m.cycles-from>4e6},8e6,what)
  t.failed=false
  t.mend();t.key(' ')
  assert.match(t.edit(what+' mended'),/DIVISION BY ZERO ERROR IN 40/,what)
  t.key(' ');t.edit(what+' page')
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
  for(const [end,lines,want,row] of ends)for(const size of [0,LOADED]){
    const t=session(pad(lines,size)),what=end+(size?', loaded':', kept')
    const reads=t.reads
    t.key('\x12')
    if(end==='Break'){t.m.runUntil(()=>{if(t.m.pending?.length)t.m.pumpInput();return /OK/.test(t.text())},400e6,what);for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,true)}
    // Ctrl and C stay down until the program sees them.
    if(end==='Break'){
      t.m.runUntil(()=>on(t.m,'BRSTOP'),400e6,what)
      for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,false)
    }
    const out=t.edit(what)
    assert.match(out,want,what)
    if(end==='link')assert.doesNotMatch(out,/OK/,what)
    t.key(' ');t.edit(what+' page')
    if(row)assert.equal(cursorRow(t.m,s),row,what)
    if(end!=='link')assert.equal(t.reads===reads,!size,what+' reads '+(t.reads-reads))
    t.same(what);done()
  }
}
// The card is pulled out. Put back, it is no use until a reset, so no key
// can load BASE.COM again. At Run the editor is whole and the program is
// there to see, and a save fails without losing it.
if(part('card')){
  const t=session(pad(rows,LOADED)),what='card out at Run',image=t.m.sdImage
  const before=t.program()
  t.m.swapCard(null)
  for(const card of [null,image]){
    if(card)t.m.swapCard(card)
    t.key('\x12');assert.match(t.edit(what),note,what)
    assert.doesNotMatch(t.text(),/retries/,what)
    t.key(' ');t.edit(what+' page')
    t.key('\x13');t.edit(what+' save')
    t.key('OUT.BAS\r');assert.match(t.edit(what+' saved'),/FILE I\/O/,what)
    t.key(' ');t.edit(what+' page')
    assert.equal(t.program(),before,what);assert.equal(t.clip(),t.held,what)
    assert.equal(cursorRow(t.m,s),rows[0],what)
  }
  done()
}
if(part('card')){
  const t=session(pad(rows,LOADED)),what='card out while running',image=t.m.sdImage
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
// An arrow or a function key asks the card again. Esc by itself gives up, and
// the shell answers with the attributes of the program gone.
if(part('card')){
  const t=session(pad([rows[0],'15 PRINT CHR$(27);"[7m"',...rows.slice(1)],BARE)),what='Esc at the message'
  t.key('\x12');t.says(what+' question',/\? $/)
  t.put(null)
  t.key('9\r');t.says(what,retry)
  t.failed=true
  assert.match(t.text(),/\x1b\[0m\s*Cannot load/,what+' attributes')
  for(const [key,code] of [['up',[3]],['left',[5]],['page down',[4,2]],['End',[6,2]],['F1',[20,2]]]){
    const mark=t.m.output.length
    t.m.enqueueKey(...code)
    t.until(()=>on(t.m,'EDKEY')&&retry.test(t.m.text(mark)),what+' '+key)
  }
  t.key('\x1b')
  t.m.runUntil(()=>{t.failed&&=t.m.pc!==0;if(t.m.pending?.length)t.m.pumpInput();return t.m.ready()},400e6,what)
  assert.match(t.m.command('CD A:BASIC'),/A:BASIC>$/,what)
  assert.deepEqual(t.disk.verify(),[],what);done()
}
// Machine code looks for a file before any file statement has run, and does
// not set the DMA address. Tecos must put the entry in the default record and
// not in the interpreter that the card has just loaded. A program that was
// opened after a large one loads once and then runs from memory.
if(part('dma'))for(const what of ['loaded','loaded, then kept']){
  if(pick&&pick!==what)continue
  const look=['10 DIM F%(18):DEF CALL BD=5','20 FOR I%=0 TO 5:READ F%(I%):NEXT:INPUT A','30 CALL BD,C=17,DE=F%():A%=129+32*REG("A")',
    '40 FOR J%=A% TO A%+6:PRINT CHR$(PEEK(J%));:NEXT','50 INPUT B:PRINT "ROOT";SQR(B)','60 DATA 16896,21313,8261,8224,17184,19791']
  const small=what!=='loaded',t=session(pad(small?rows:look,LOADED),{files:{'LOOK.BAS':Buffer.from(look.join('\r')+'\x1a')}})
  if(small){t.key('\x0f');t.edit(what);t.key('LOOK.BAS\r');t.edit(what+' open');t.lines=look}
  // The interpreter, but for what a run writes there before each use.
  const own=[[s.RSTTAB,15],[s.BYTENUM,2],[s.XCCELL,2],[s.MVBASE,32]]
  const whole=()=>{for(let a=s.RUNORG;a<s.RUNEND;a++)if(!own.some(([p,n])=>a>=p&&a<p+n))assert.equal(t.m.read(a),base[partAt.run-256+a-s.RUNORG],what+' interpreter at '+a.toString(16))}
  for(const turn of small?[1,2]:[1]){
    t.key('\x12');t.says(what+' question',/\? $/)
    whole()
    t.key('1\r');t.says(what+' entry',/1\s+BASE +\? $/)
    whole()
    t.key('9\r');assert.match(t.edit(what+' end'),/ROOT 3/,what)
    t.key(' ');t.edit(what+' page')
    assert.deepEqual([t.runs.loaded,t.runs.kept],[1,turn-1],what)
  }
  t.same(what);done()
}
// What the guide says of memory: the addresses of BASE in each shape, and how
// a program finds the free memory.
if(part('room')){
  const guide=read('docs/guide.md','utf8'),hex=n=>n.toString(16).toUpperCase().padStart(4,'0')+'h'
  const editor=[s.KEEPAT,s.KEEPAT+s.SWAPLEN-1]
  for(const want of ['0100h to '+hex(editor[0]-1),editor.map(hex).join(' to '),'variables start at '+hex(s.RUNFOOT),(s.KEEPTOP-0xb600)*-1])
    assert(guide.replace(/(\d),(\d)/g,'$1$2').includes(want),'the guide has '+want)
  const lines=guide.match(/10 DIM M%\(99\)\n[^`]*/)[0].trim().split('\n')
  for(const size of [0,LOADED]){
    const t=session(pad([...lines,'50 INPUT A'],size)),what=size?'room, loaded':'room, kept'
    t.key('\x12');t.says(what,/\? $/)
    const [at,free]=t.text().match(/(\d+)\s+(\d+)\s+\? $/).slice(1).map(Number)
    assert.equal(t.word(s.VARBASE),size?s.RUNFOOT:editor[1]+1,what)
    assert.equal(at,t.word(s.RT_CTX+10),what);assert.equal(free,t.word(s.RT_CTX+12)-at,what)
    t.key('1\r');t.edit(what+' end');t.key(' ');t.edit(what+' page');done()
  }
}
// The interpreter that waited in memory starts afresh. The first run leaves
// a trap set, a function half done, output on a file or a Break, and the
// second takes the other branch. SPOIL fills all that a run may change with
// rubbish before the second.
if(part('again')){
  const cases=[
    ['trap',['10 INPUT A:IF A=2 THEN 40','20 ON ERROR GOTO 60','30 END','40 PRINT 1/0','60 PRINT "TRAP"'],/^(?!.*ERROR).*/s,/DIVISION BY ZERO ERROR IN 40/],
    ['function',['10 INPUT A:IF A=2 THEN 40','20 DEF FNA(X)=1/X','30 PRINT FNA(0)','40 ON ERROR GOTO 60','50 PRINT 1/0','60 PRINT "TRAP";ERL'],/ZERO ERROR IN 30/,/TRAP 50/],
    ['break in a function',['10 INPUT A:IF A=2 THEN 60','20 DEF FNA(X)=FNB(X)+1','30 DEF FNB(X)=X+1','40 X=FNA(X):GOTO 40','60 ON ERROR GOTO 80','70 PRINT 1/0','80 PRINT "TRAP";ERL'],/Break in 40/,/TRAP 70/],
    ['file',['10 INPUT A:IF A=2 THEN 40','20 OPEN 1,"O.DAT","W"','30 PRINT#1,"X":GOTO 30','40 PRINT "SCREEN"'],/Break in 30/,/SCREEN/]
  ]
  for(const [name,lines,first,second] of cases)for(const [size,spoil] of [[0,false],[0,true],[LOADED,false]]){
    const what=name+(size?', loaded':', kept')+(spoil?', spoilt':'')
    if(pick&&pick!==what)continue
    const t=session(pad(lines,size))
    t.key('\x12');t.says(what+' question',/\? $/)
    t.key('1\r')
    if(/Break/.test(first)){
      // The program reads no key, so give it a second.
      const from=t.m.cycles
      t.m.runUntil(()=>{if(t.m.pending?.length)t.m.pumpInput();return t.m.cycles-from>4e6},8e6,what)
      for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,true)
      t.reach('BRSTOP',what)
      for(const [r,c] of [[0,1],[4,6]])t.m.tec1g.applyMatrixKey(r,c,false)
    }
    assert.match(t.edit(what),first,what)
    t.key(' ');t.edit(what+' page')
    if(spoil)for(let a=s.RUNWORK;a<s.RUNFOOT;a++)t.m.write(a,0xa5)
    t.key('\x12');t.says(what+' second question',/\? $/)
    t.key('2\r');assert.match(t.edit(what+' second'),second,what)
    t.key(' ');t.edit(what+' second page')
    assert.deepEqual([t.runs.kept,t.runs.loaded],size?[0,2]:[2,0],what)
    t.same(what);done()
  }
}
// A console of more rows than PkLens has room for is used as one of 24.
if(part('again')&&!pick){
  const t=session(Array.from({length:40},(_,i)=>i+1+' REM')),what='30 rows'
  const step=t.m.step
  t.m.step=()=>{if(on(t.m,'PSIZE'))t.m.cpu.cpu.h=30;return step()}
  t.key('\x13');t.edit(what);t.key('\r');t.edit(what)
  assert.equal(t.m.read(s.HEIGHT),24,what);done()
}
// A changed program is saved before a run that needs the card, and under its
// name. If it is not saved it does not run, and the editor is as it was. With
// both parts in memory nothing is saved, nor is a program without changes.
if(part('save')){
  const file=(t,name)=>t.disk.list().some(f=>f.name===name)?Buffer.from(t.disk.read(name)).toString('latin1').split('\x1a')[0].replace(/\r\n/g,'\r').replace(/\r$/,''):null
  // Change the first row, and leave it or stay in it.
  const change=(t,leave)=>{
    t.key('\x1b[F');t.edit('end');t.key('!'+(leave?'\x1b[B':''));t.edit('changed')
    t.lines=[t.lines[0]+'!',...t.lines.slice(1)]
    assert.equal(t.m.read(s.DIRTY),1)
  }
  const start=(size,what,changed=true,leave=false)=>{
    const t=session(pad(rows,size));t.old=t.lines.join('\r')
    if(changed)change(t,leave)
    t.written=t.writes
    return t
  }
  for(const [what,size,changed,leave] of [['changed',LOADED,true,true],['changed, still in the row',LOADED,true,false],['changed, no copy',BARE,true,true],
    ['unchanged',LOADED,false],['kept, changed',0,true,true],['kept, unchanged',0,false]]){
    if(pick&&pick!==what)continue
    const t=start(size,what,changed,leave),saves=changed&&!!size
    t.key('\x12');t.says(what+' question',/\? $/)
    if(saves)assert.match(t.text(),/Save: P\.BAS/,what);else assert.doesNotMatch(t.text(),/Save/,what)
    assert.equal(t.writes>t.written,saves,what+' writes')
    assert.equal(file(t,'P.BAS'),saves?t.lines.join('\r'):t.old,what)
    t.key('9\r');t.edit(what);t.key(' ');t.edit(what+' page')
    assert.equal(t.m.read(s.DIRTY),changed&&!size?1:0,what)
    t.same(what);done()
  }
  // Refused saves: the run does not start.
  const refused=(t,what)=>{
    assert.deepEqual([t.runs.kept,t.runs.loaded],[0,0],what)
    assert.equal(t.m.read(s.DIRTY),1,what)
    assert.equal(file(t,'P.BAS'),t.old,what)
    assert.equal(t.clip(),t.held,what)
  }
  for(const [what,ruin] of [['save fails',t=>t.fail(0,'SDWRITE')],['save fails part way',t=>t.fail(6,'SDWRITE')],['card out before Run',t=>t.m.swapCard(null)]]){
    if(pick&&pick!==what)continue
    const t=start(LOADED,what),before=()=>t.program()
    ruin(t);t.key('\x12')
    assert.match(t.edit(what),/FILE I\/O/,what)
    t.key(' ');t.edit(what+' page')
    refused(t,what)
    const whole=before()
    if(/out/.test(what)){t.key('\x12');assert.match(t.edit(what+' again'),/FILE I\/O/,what);t.key(' ');t.edit(what+' page');refused(t,what);assert.equal(before(),whole)}
    else{
      // The part of a file that a fault left is in the way of its name, as for
      // any save, so save under another.
      t.mend()
      if(/way/.test(what))t.same(what+' elsewhere')
      t.key('\x12');finish(t,what+' mended',/SUM 10/)
    }
    done()
  }
  // The name that a title has before the first save.
  if(!pick||pick==='untitled'){
    const what='untitled',t=start(LOADED,what)
    Buffer.from('Untitled$').forEach((b,i)=>t.m.write(s.DOCNAME+i,b))
    t.key('\x12');assert.match(t.edit(what),/Save: $/,what)
    t.key('\r');t.edit(what+' cancelled');refused(t,what)
    t.key('\x12');t.edit(what+' again');t.key('NEW.BAS\r')
    t.says(what+' question',/\? $/)
    assert.equal(file(t,'NEW.BAS'),t.lines.join('\r'),what)
    assert.equal(file(t,'P.BAS'),t.old,what)
    t.key('9\r');t.edit(what+' end');t.key(' ');t.edit(what+' page')
    assert.match(t.m.screen()[0],/^ ?NEW\.BAS/,what);t.same(what);done()
  }
  // The card goes during the run. The changes are on it.
  if(!pick||pick==='card out during the run'){
    const what='card out during the run',t=start(LOADED,what)
    t.key('\x12');t.says(what+' question',/\? $/)
    t.m.swapCard(null)
    t.key('9\r');t.says(what,retry)
    assert.equal(file(t,'P.BAS'),t.lines.join('\r'),what)
    assert.deepEqual(t.disk.verify(),[],what);done()
  }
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
  for(const size of [LOADED,0]){
  if(!size&&!/drive B|both/.test(what))continue
  const t=session(pad(['10 REM first','20 DEF CALL BD=5',call?call.map(c=>'CALL BD,'+c).join(':').replace(/^/,'30 '):'30 POKE 80,2','40 PRINT "SUM 1"','50 REM last'],size),{...start,build:true})
  t.key('\x12')
  t.until(()=>/Key retries/.test(t.text())||/\[Edit\]$/.test(t.text()),what)
  assert.doesNotMatch(t.text(),/retries/,what)
  t.edit(what);t.key(' ');t.edit(what+' page')
  t.same(what)
  t.key('\x12');assert.match(t.edit(what+' again'),/SUM 1/,what)
  t.key(' ');t.edit(what+' again page')
  t.key('\x02')
  assert.match(t.edit(what+' build'),/COM WRITTEN/,what)
  assert.deepEqual(t.disk.verify(),[],what);done()
  }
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
// Both parts are in memory, so with the card out the program runs again and
// again, however it ends, and its error leads to its row. With one byte less
// than KEEPTOP bounds, or after a load that leaves less, a run needs the card.
if(part('shape')){
  for(const [what,lines,want] of [['small, kept',rows,/SUM 10/],['small with maths, kept',maths,/ROOT 3/]]){
    const t=session(lines),before=t.program()
    assert(t.both(),what)
    const reads=t.reads
    t.m.swapCard(null)
    for(let i=0;i<3;i++){
      t.key('\x12');t.says(what+' question',/\? $/)
      t.key('9\r');const out=t.edit(what)
      assert.match(out,want,what);assert.match(out,/DIVISION BY ZERO ERROR IN 40/,what)
      t.key(' ');t.edit(what+' page')
      assert.equal(cursorRow(t.m,s),'40 PRINT 1/0',what)
      assert.equal(t.program(),before,what);assert.equal(t.clip(),t.held,what)
    }
    assert.equal(t.reads,reads,what);assert.deepEqual([t.runs.kept,t.runs.loaded],[3,0],what)
    done()
  }
  // The card goes while the program runs, and the program ends each way.
  for(const [what,lines] of [['kept, END',['10 REM first','20 INPUT A:END']],['kept, off the end',['10 REM first','20 INPUT A']],['kept, error',rows]]){
    const t=session(lines),before=t.program()
    t.key('\x12');t.says(what+' question',/\? $/)
    t.m.swapCard(null)
    t.key('9\r');t.edit(what)
    t.key(' ');t.edit(what+' page')
    assert.equal(t.program(),before,what);assert.equal(t.clip(),t.held,what);done()
  }
  // The largest program that runs with both, one byte more and one with 64
  // bytes to spare. Opening these gives the interpreter up, so the first run
  // reads the card. The largest leaves no room for the editor's row index,
  // so the editor gives the interpreter up again after each run.
  for(const lines of [rows,maths])for(const [gap,name,counts] of [[64,'room for both',[1,1]],[0,'just both',[0,2]],[-1,'one short of both',[0,2]]]){
    const what=(lines===maths?'maths, ':'')+name
    if(pick&&pick!==what)continue
    const t=session(pad(lines,s.KEEPTOP+gap)),want=lines===maths?/ROOT 3/:/SUM 10/
    assert.equal(t.place(),s.KEEPTOP+gap,what)
    t.key('\x12');finish(t,what,want,gap>=0)
    t.key('\x12');finish(t,what+' again',want,gap>=0)
    assert.equal(t.both(),gap===64,what)
    assert.deepEqual([t.runs.kept,t.runs.loaded],counts,what)
    done()
  }
}
// The ways a document grows past what leaves room for the interpreter. Each
// must give it up before it needs the memory, with the document, the names and
// the clipboard whole, and the watch sees any write that came too early. The
// next run loads it. What shrinks again keeps it from the next run on.
if(part('grow')){
  const count=n=>Array.from({length:n},(_,i)=>i)
  const long=i=>1+i+' REM '+'y'.repeat(200)
  // GAP bytes are free above the clipboard with both parts in memory.
  const near=(lines,gap)=>pad(lines,s.KEEPTOP+gap)
  // One run brings the interpreter in for a document that Open left without.
  const top='\x1b[1;5D\x1b[1;5D',down='\x1b[B'
  const bring=(t,what)=>{t.key('\x12');finish(t,what+' first',/SUM 10/);assert(t.both(),what);t.key(top);t.edit(what+' top')}
  // Rows of spaces run, and any number of them may be alike.
  const space=' '.repeat(100)
  const ways={
    typing(t){
      // New rows at the end of the first one.
      const more=count(8).map(i=>11+i+' REM '+'z'.repeat(90))
      t.key('\x1b[F');t.edit('end')
      for(const l of more){t.key('\r'+l);t.edit('typed')}
      t.key(down);t.edit('commit')
      t.lines.splice(1,0,...more)
    },
    names(t){
      // One row brings 40 names of four bytes each.
      const more='11 '+count(40).map(i=>String.fromCharCode(66+i/26,65+i%26)+'%=1').join(':')
      t.key('\x1b[F');t.edit('end')
      t.key('\r'+more);t.edit('typed')
      t.key(down);t.edit('commit')
      t.lines.splice(1,0,more)
    },
    paste(t){
      for(const _ of count(20)){t.key('\x16');t.edit('paste')}
      t.lines.unshift(...count(20).map(()=>t.lines[0]))
    },
    copy(t){
      // The clipboard takes rows until it has to go down.
      for(const _ of count(5))t.m.enqueueInput('\x1b[1;2B','matrix')
      t.edit('select')
      t.m.enqueueKey(38,1);t.edit('copy')
      t.held=t.lines.slice(0,6).join('\r')+'\r'
    },
    open(t){
      // The old document stays until the new one is whole, so both must fit.
      // When they do not, the old one is there again.
      t.key('\x0fBIG.BAS\r');assert.match(t.edit('too large'),/Out of memory/)
      t.key(' ');t.edit('page');assert(!t.both())
      t.same('open too large')
      t.key('\x12');finish(t,'open, run between',/SUM 10/,true)
      t.key('\x0fMORE.BAS\r');t.edit('open')
      t.lines=more
    },
    replace(t){
      // Each replaces the next one found, 20 bytes longer.
      for(const _ of count(5)){t.key('\x14');t.edit('find');t.key('first\r');t.edit('with');t.key('W'.repeat(25)+'\r');t.edit('replaced')}
      let left=5
      t.lines=t.lines.map(l=>/first/.test(l)&&left-->0?l.replace('first','W'.repeat(25)):l)
    },
    rebind(t){
      // Every A and B becomes a string by its own letter.
      t.key('\x1b[F');t.edit('end')
      t.key('\r11 DEFINT A-Z');t.edit('typed')
      t.key(down);t.edit('commit')
      t.lines.splice(1,0,'11 DEFINT A-Z')
    }
  }
  const more=pad(rows,s.KEEPTOP+8000),big=pad(rows,LOADED-1000)
  for(const [what,gap,lines] of [['typing',600,rows],['names',300,rows],['paste',300,[space,...rows]],
    ['copy',700,[...count(6).map(long),...rows]],['open',600,rows],['replace',60,[...rows,...count(8).map(i=>60+i+' REM first')]],
    ['rebind',200,[...rows,...count(30).map(i=>100+i+' A=A+1:B=A')]]]){
    if(pick&&pick!==what)continue
    const t=session(near(lines,gap),{files:{'MORE.BAS':Buffer.from(more.join('\r')+'\x1a'),'BIG.BAS':Buffer.from(big.join('\r')+'\x1a')}})
    bring(t,what)
    ways[what](t)
    const loaded=t.runs.loaded
    // A new type changes the other rows only at the next run.
    if(what!=='rebind'){assert(!t.both(),what+' keeps the interpreter');t.same(what)}
    t.key('\x12');finish(t,what,/SUM 10/)
    assert.equal(t.runs.loaded,loaded+1,what)
    done()
  }
  // Paste across the boundary and cut the rows again. The first run after
  // that loads the interpreter and the next has it.
  if(!pick||pick==='shrinks back'){
    const what='shrinks back',t=session(near([space,...rows],700)),n=20
    bring(t,what)
    const size=t.lines.length
    ways.paste(t)
    assert(!t.both(),what)
    assert(t.place()<s.KEEPTOP,what)
    t.key('\x12');finish(t,what+' large',/SUM 10/)
    assert(!t.both(),what)
    t.key(top);t.edit(what+' top')
    // Backspace on a selection removes it and leaves the clipboard.
    for(let i=1;i<n;i++)t.m.enqueueInput('\x1b[1;2B','matrix')
    t.edit(what+' select')
    t.key('\x08');t.edit(what+' cut')
    t.lines.splice(0,n);assert.equal(t.lines.length,size)
    const loaded=t.runs.loaded,kept=t.runs.kept
    t.key('\x12');finish(t,what,/SUM 10/)
    assert(t.both(),what)
    t.key('\x12');finish(t,what+' again',/SUM 10/)
    assert.deepEqual([t.runs.loaded-loaded,t.runs.kept-kept],[1,1],what);done()
  }
}
console.log('Runs and returns passed',checks)
