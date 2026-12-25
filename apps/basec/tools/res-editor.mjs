import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {boot,cursorRow,at,watchIndex,watchKept} from './res-boot.mjs'

import {compiler,library} from './token-compiler.mjs'
const s=JSON.parse(readFileSync('build/packed.json')),on=at('build/packed.com','build/packed.json')
const base=readFileSync('build/packed.com')
const remaining=0xb600-s.FOOT-2-12
const bigRows=n=>Array.from({length:n},(_,i)=>'x'.repeat(199)+String.fromCharCode(65+i))
const rows=[]
let free=remaining
while(free>245){
  rows.push('x'.repeat(200))
  free-=203
}
rows.push('x'.repeat(free-3))
const near=rows.join('\r')
// Over half the memory, so that copying COPIED of its rows runs out of
// room. HALF of that many can be copied, but not staged above another copy.
const fullCount=Math.floor(remaining*.56/236),copied=Math.floor(fullCount*.86),half=Math.floor(fullCount/2)
// Rows that fit three times over but not four.
const thrice=Math.floor(remaining/3.5/203)
const fullRows=Array.from({length:fullCount},(_,i)=>i+10+' REM '+String.fromCharCode(65+i%26).repeat(230))
const {m,disk}=boot({'BASE.COM':base,
  'FULL.BAS':Buffer.from(fullRows.join('\r')+'\x1a'),
  'CLOSE.BAS':Buffer.from('10 AB=7:OPEN 1,"TRY.DAT","W":PRINT#1,AB\x1a'),
  'LOOP.BAS':Buffer.from('10 GOTO 10\x1a'),
  'NEAR.BAS':Buffer.from(near+'\x1a'),
  'BIG5.BAS':Buffer.from(bigRows(5).join('\r')+'\x1a'),
  ['BIG'+thrice+'.BAS']:Buffer.from(bigRows(thrice).join('\r')+'\x1a'),
  'JOIN.BAS':Buffer.from('10 AB1234="\r"\x1a'),
  'MANY.BAS':Buffer.from(Array.from({length:60},(_,i)=>(i+1)+' PRINT '+i).join('\r')+'\x1a'),
  'FAIL.BAS':Buffer.from('5 DEFINT A-C\r10 AB=78\r20 Y=2\r'+ 'x'.repeat(256)+'\x1a'),
  'BASEC.COM':compiler(),'BASEC.RTL':library,'BAD.BAS':Buffer.from('90 REM TEST\r\r20 LIST\x1a'),
  'TYPES.BAS':Buffer.from('10 DEFINT A-C\r20 A=1.5:PRINT A\x1a'),
  'LABEL.BAS':Buffer.from('100 PRINT "A";:GOTO 32768 :END\r0 PRINT "C":END\r32768 PRINT "B";:GOTO 0\x1a'),
  'NAMES.BAS':Buffer.from('10 AB=7:XY=99\r20 DEF FNAB1(XY1)=XY1+AB\r30 PRINT FNAB2(3);XY;AB\x1a'),
  'T.BAS':Buffer.from('10 PRINT "HI"\r\n20 END\x1a')})
const index=watchIndex(m,s,on)
watchKept(m,s,on)
const word=p=>m.read(p)+256*m.read(p+1)
const name=pc=>Object.entries(s).find(([,v])=>v===pc)?.[0]
// The pause at EDPAUSE or the message at EDERROR has discarded waiting
// keys and reads the one to dismiss it.
function paused(at='EDPAUSE'){
  const sp=m.cpu.cpu.sp
  return on(m,'EDKEY')&&word(sp)>s.PDISMISS&&word(sp)<=s.PDRAIN&&word(sp+2)===s[at]+(at==='EDPAUSE'?3:12)
}
function keys(text,stop='EDKEY'){
  const start=m.output.length
  m.type(text)
  try{
    if(on(m,'EDKEY')) m.runUntil(()=>!on(m,'EDKEY'),1e5,'leave')
    // Output through function 6 polls no keys, so the pause can
    // already be waiting in edKey when the typed key is released.
    // The pause reads its key through pDismiss, once it has discarded
    // the keys already waiting.
    m.runUntil(()=>stop!=='EDKEY'?paused(stop):on(m,stop)&&m.cpu.cpu.sp>=s.EDSTKTOP-12,100e6,'keys '+text)
  }catch(e){console.error(m.pc,name(m.pc),m.text(start).slice(-400));throw e}
  const out=m.text(start)
  if(process.env.TRACE)console.log(JSON.stringify([text,word(s.CURSOR),word(s.TEXTEND),m.read(s.LEN),out.slice(-120)]))
  return out
}
keys('BASE T\r')
keys('\x12','EDPAUSE')
keys(' ')
const esc='\x1b[',home=esc+'H',end=esc+'F',down=esc+'B',up=esc+'A'
// The cursor row. Arriving on a row leaves the draft unloaded.
const draft=()=>cursorRow(m,s)
// Deliver a key and run to a label without waiting for the key's release.
// Editor output no longer polls the keyboard, so a program can reach
// it before anything notices the release.
function press(ch,label,budget,what){
  m.enqueueInput(ch,'matrix')
  for(const end=m.cycles+budget;!on(m,label);m.step()){
    if(m.cycles>end)throw Error('no '+what)
    m.pumpInput()
  }
}
function save(want){
  const exists=disk.list().some(entry=>entry.name==='OUT.BAS')
  keys('\x0bOUT.BAS\r')
  if(exists)keys('Y')
  const file=Buffer.from(disk.read('OUT.BAS'))
  assert.equal(file.subarray(0,file.indexOf(26)).toString(),want.replaceAll('\r','\r\n'))
}
keys(end+'\r15 PRINT 3')
assert.equal(draft(),'15 PRINT 3')
assert.match(keys('\x12','EDPAUSE'),/HI\r\n 3 /)
keys(' ')
save('10 PRINT "HI"\r15 PRINT 3\r20 END')
keys(home+'\x08')
assert.equal(draft(),'10 PRINT "HI"15 PRINT 3')
keys('\r')
keys('\x14HI\rHello\r')
assert.equal(draft(),'10 PRINT "Hello"')
keys(down+'\x18')
assert.equal(draft(),'20 END')
keys('\x16')
assert.equal(draft(),'15 PRINT 3')
save('10 PRINT "Hello"\r15 PRINT 3\r20 END')
keys('\x0fOUT.BAS\r')
assert.equal(draft(),'10 PRINT "Hello"')
keys(esc+'1;2B'+'\x18')
assert.equal(draft(),'20 END')
keys('\x16')
assert.equal(draft(),'10 PRINT "Hello"')
save('10 PRINT "Hello"\r15 PRINT 3\r20 END')
m.enqueueKey(41,1)
while(m.pending.length){m.pumpInput();m.step()}
keys('3\r')
assert.equal(draft(),'15 PRINT 3')
keys(end+'\x081/0')
assert.match(keys('\x12','EDPAUSE'),/DIVISION BY ZERO ERROR IN 15/)
keys(' ')
assert.equal(draft(),'15 PRINT 1/0')
keys(end+'\x082')
assert.match(keys('\x12','EDPAUSE'),/0?\.5 /)
keys(' ')
save('10 PRINT "Hello"\r15 PRINT 1/2\r20 END')
keys('\x0fMIS.BAS\r','EDERROR')
keys(' ')
assert.equal(draft(),'15 PRINT 1/2')
keys('\x0fTYPES.BAS\r')
keys(end+' ')
assert.match(keys('\x12','EDPAUSE'),/ 1 /)
keys(' ')
keys(home+'\x14INT\rSNG\r')
assert.match(keys('\x12','EDPAUSE'),/ 1.5 /)
keys(' ')
keys('\x13')
keys('\x0fLABEL.BAS\r')
assert.equal(m.read(s.PKTYPES),0)
assert.match(keys('\x12','EDPAUSE'),/ABC/)
keys(' ')
keys(down+home+'\r')
assert.equal(m.read(s.PKTYPES),0)
assert.match(keys('\x12','EDPAUSE'),/ABC/)
keys(' ')
keys('\x13')
keys('\x0fNAMES.BAS\r')
assert.match(keys('\x12','EDPAUSE'),/10\s+99\s+7/)
keys(' ')
function build(){
  const at=m.output.length
  m.type('\x02')
  m.runUntil(()=>on(m,'EDKEY') && m.cpu.cpu.sp>=s.EDSTKTOP-32,600e6,'compiler return')
  const reply=m.text(at)
  if(process.env.TRACE)console.log('build',reply.slice(-160))
  return reply
}
assert.match(build(),/COM WRITTEN/)
keys(' ')
keys('\x0fBAD.BAS\r')
assert.match(build(),/NOT IMPLEMENTED/)
keys(' ')
assert.equal(draft(),'20 LIST')
keys('\x0fJOIN.BAS\r')
keys(down+home+'\x08')
assert.equal(draft(),'10 AB=""')
assert.equal(m.read(s.POS),draft().length)
keys(':END')
assert.equal(draft(),'10 AB="":END')
keys('\x13')
keys('\x0fMANY.BAS\r')
keys(esc+'1;5C'+esc+'1;5C')
assert.equal(draft(),'60 PRINT 59')
keys(up.repeat(18))
assert.equal(draft(),'42 PRINT 41')
keys(esc+'1;5D'+esc+'1;5D')
assert.equal(draft(),'1 PRINT 0')
keys(end+esc+'C')
assert.equal(draft(),'2 PRINT 1')
keys(esc+'D')
assert.equal(draft(),'1 PRINT 0')
keys(esc+'1;2B'+'X'+'\x08')
assert.equal(draft(),'')
assert.equal(word(s.ANCHOR),0)
keys('10 PRINT "unfinished')
assert.match(keys('\x12','EDERROR'),/Unfinished line/)
keys(' ')
assert.equal(draft(),'10 PRINT "unfinished')
keys('\x0bDRAFT.BAS\r')
keys('\x0fDRAFT.BAS\r')
assert.equal(draft(),'10 PRINT "unfinished')
keys('\x0fNAMES.BAS\r')
keys('\x0fFAIL.BAS\r','EDERROR')
keys(' ')
assert.equal(m.read(s.PKTYPES),0)
assert.equal(draft(),'10 AB=7:XY=99')
assert.match(keys('\x12','EDPAUSE'),/10\s+99\s+7/)
keys(' ')
// Inject a failed BDOS rename during implicit close at END.
keys('\x0fCLOSE.BAS\r')
const before=[draft(),word(s.CLIP),word(s.MEMTOP),m.read(s.NSLOTS)]
press('\x12','IORENAME',30e6,'implicit close')
m.runUntil(()=>m.read(m.pc)===0xcd&&m.cpu.cpu.c===23,20000,'rename call')
assert.equal(word(m.pc+1),s.IOFILE)
m.cpu.cpu.a=255
m.cpu.cpu.pc+=3
m.runUntil(()=>on(m,'EDERROR'),30e6,'rename error')
// A key pressed before the message shows is discarded. The next one
// dismisses it.
const unseen=keys(' ')
assert.match(unseen,/FILE I\/O/)
assert.doesNotMatch(unseen,/CLOSE\.BAS/)
assert.match(keys(' '),/CLOSE\.BAS/)
assert.deepEqual([draft(),word(s.CLIP),word(s.MEMTOP),m.read(s.NSLOTS)],before)
assert.match(keys('\x12','EDPAUSE'),/Edit/)
keys(' ')
keys('\x0fLOOP.BAS\r')
press('\x12','RUNLINE',30e6,'loop')
for(const row of [0,4])m.tec1g.applyMatrixKey(row,row?6:1,true)
m.runUntil(()=>on(m,'BRSTOP'),5e6,'break')
for(const row of [0,4])m.tec1g.applyMatrixKey(row,row?6:1,false)
m.runUntil(paused,5e6,'back')
keys(' ')
assert.equal(draft(),'10 GOTO 10')
m.type('\x11')
m.runUntil(()=>m.ready(),60e6,'quit')
keys('BASE NEAR\r')
assert.equal(word(s.MEMTOP)-word(s.CLIP),12)
keys('10 Q=5:REM ')
assert.equal(draft(),'10 Q=5:REM '+rows[0])
assert.match(keys(down,'EDERROR'),/Out of memory/)
keys(' ')
assert.equal(draft(),'10 Q=5:REM '+rows[0])
assert.equal(m.read(s.NSLOTS),0)
save('10 Q=5:REM '+near)
// Copy every row and paste the copy before the last row. Five rows
// fit. THRICE fit staged but not the growth, which must report Out of
// memory with the document, keys, clipboard and BDOS entry intact.
// Open needs free space for the new file, so each starts afresh.
function copy(){
  const start=m.output.length
  m.enqueueKey(38,1)
  let left=false
  for(const end=m.cycles+600e6;!left||m.pending.length||!on(m,'EDKEY')||m.cpu.cpu.sp<s.EDSTKTOP-12;m.step()){
    if(m.cycles>end)throw Error('no copy')
    m.pumpInput()
    if(on(m,'PCOPYALL'))left=true
  }
  return m.text(start)
}
const bytes=(a,b)=>Buffer.from(Array.from({length:b-a},(_,i)=>m.read(a+i)))
for(const n of [5,thrice]){
  const big=bigRows(n)
  m.type('\x11')
  m.runUntil(()=>m.ready(),60e6,'quit')
  keys('BASE BIG'+n+'\r')
  keys((esc+'1;2B').repeat(n-1))
  copy()
  keys(down)
  assert.equal(word(s.ANCHOR),0)
  const clip=word(s.CLIP)
  assert.equal(bytes(word(s.BASE),clip).toString(),big.join('\r')+'\r')
  // The clipboard starts lower once the interpreter has gone from memory.
  const state=()=>[word(6),word(s.MEMTOP),word(s.WIN),m.read(s.NSLOTS),
    bytes(word(s.BASE),word(s.CLIP)).toString('hex'),bytes(word(s.MEMTOP),word(6)).toString('hex')]
  const before=state()
  const out=keys('\x16')
  if(n===thrice){
    assert.match(out,/Out of memory/)
    keys(' ')
    assert.deepEqual(state(),before)
    save(big.join('\r'))
  }else{
    assert.doesNotMatch(out,/Out of memory/)
    save([...big.slice(0,-1),...big,big.at(-1)].join('\r'))
  }
}
// A copy or cut that runs out of room has used the memory of the row
// index, so Up must build it again.
for(const [name,key] of [['copy',()=>m.enqueueKey(38,1)],['cut',()=>m.enqueueInput('\x18','matrix')]]){
  m.type('\x11')
  m.runUntil(()=>m.ready(),60e6,'quit')
  keys('BASE FULL\r')
  keys(down+up)
  assert.notEqual(m.read(s.PKINDEXV),0)
  keys((esc+'1;2B').repeat(copied-1))
  const start=m.output.length
  key()
  for(const end=m.cycles+600e6;m.pending.length||!paused('EDERROR');m.step()){
    if(m.cycles>end)throw Error('no failed '+name)
    m.pumpInput()
  }
  assert.match(m.text(start),/Out of memory/)
  keys(' ')
  assert.equal(draft(),fullRows[copied-1],name)
  keys(up)
  assert.equal(draft(),fullRows[copied-2],name+' then Up')
  save(fullRows.join('\r'))
}
// A second copy too large to stage above the first is expanded straight
// to the foot of the gap. A run then uses the memory between, and the
// clipboard must come back whole, for a paste.
{
  m.type('\x11')
  m.runUntil(()=>m.ready(),60e6,'quit')
  keys('BASE FULL\r')
  const clip=()=>bytes(word(s.BASE),word(s.CLIP)).toString()
  keys((esc+'1;2B').repeat(half-1))
  copy()
  assert.equal(clip(),fullRows.slice(0,half).join('\r')+'\r')
  keys(down)
  keys((esc+'1;2B').repeat(half-1))
  assert(word(s.MEMTOP)-word(s.CLIP)<half*236,'room to stage the second copy')
  copy()
  const second=fullRows.slice(half,2*half)
  assert.equal(clip(),second.join('\r')+'\r')
  keys(down)
  keys(home+'\r'+up+'5 A$="x":B$=A$+"y":PRINT B$')
  keys(down)
  const free=word(s.MEMTOP)-word(s.CLIP)
  assert.match(keys('\x12','EDPAUSE'),/xy/)
  keys(' ')
  assert.equal(word(s.MEMTOP)-word(s.CLIP),free,'free room after a run')
  assert.equal(clip(),second.join('\r')+'\r','clipboard after a run')
}
console.log('Native editor, error recovery, Run, compiler return and draft rescue passed')

// A separate shell compile is possible even when the listing cannot
// enter the resident editor. Compare the native compiler's output.
const caverns=boot({'BASEC.COM':compiler(),'BASEC.RTL':library})
assert.match(caverns.m.command('BASEC CAVERNS',{maxCycles:800e6}),/COM written/i)
const game=Buffer.from(caverns.disk.read('CAVERNS.COM'))
const fixture=JSON.parse(readFileSync(process.argv[2]+'/test/caverns-basic.json'))
assert.equal(createHash('sha256').update(game).digest('hex'),fixture.comSha256)
caverns.m.type('CAVERNS\r')
caverns.m.expect(/Take the compass!/, {maxCycles:100e6})
assert(index.count>0,'no use of a valid row index')
console.log('CAVERNS shell compile and compiled opening passed',game.length)
