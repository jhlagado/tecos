// The published dist/BASE.COM on the real card: open, edit, save, reopen
// after a cold boot, Run with both parts in memory and with a load of each,
// an error that leads to its row, Ctrl-B with BASEC.COM and BASEC.RTL, a
// compile error that leads to its row, and the compiled program in the shell.
// All keys come from the matrix keyboard.
// node tools/res-card.mjs TECOS
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {starter} from '../test/starter.mjs'
import {at,cursorRow,watchKept} from './res-boot.mjs'
import {codec,padded} from './res-codec.mjs'
const com='dist/BASE.COM',map='build/packed.json',base=read(com)
assert.deepEqual(base,read('build/packed.com'),'dist/BASE.COM is not the build')
const s=JSON.parse(read(map)),on=at(com,map),e=await codec(process.argv[2],com,map)
const {root,read:from,rom,volume,card}=await starter(process.argv[2],base)
const {Machine,symbolsFromD8}=await import(root+'/host/machine.mjs')
const symbols=symbolsFromD8(JSON.parse(from('tecos.d8.json')))
const work=image=>volume(image,'WORK')
const text=(image,name)=>Buffer.from(work(image).read(name)).toString('latin1').split('\x1a')[0]
// Boot IMAGE cold, to the shell in the BASIC volume.
function start(image){
  const m=new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'shell')
  assert.match(m.command('CD A:BASIC'),/A:BASIC>$/)
  const runs=watchKept(m,s,on),sdread=m.sym('SDREAD'),step=m.step.bind(m)
  const t={m,runs,reads:0}
  m.step=()=>{if(m.pc===sdread)t.reads++;return step()}
  const until=(stop,what,limit=1500e6)=>{
    const mark=m.output.length
    try{m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length&&stop()},limit,what)}
    catch(x){throw Error(what+': '+m.text(mark).slice(-400),{cause:x})}
  }
  const waits=()=>on(m,'EDKEY')&&m.cpu.cpu.sp>=s.EDSTKTOP-24&&m.cpu.cpu.sp<=s.EDSTKTOP
  // Type KEYS and return what is printed until the editor waits.
  t.edit=(keys,what=JSON.stringify(keys))=>{const mark=m.output.length;m.enqueueInput(keys,'matrix');until(waits,what);return m.text(mark)}
  // The same until the program or the shell prints WANT.
  t.says=(keys,want)=>{const mark=m.output.length;m.enqueueInput(keys,'matrix');until(()=>want.test(m.text(mark)),String(want));return m.text(mark)}
  t.shell=keys=>{const mark=m.output.length;m.enqueueInput(keys,'matrix');until(()=>m.ready(),keys);return m.text(mark)}
  t.row=()=>cursorRow(m,s)
  return t
}
const pass=what=>console.log(what+' passed')

// A new program, its error, the correction and a save, on the work volume.
let image=card.slice(),t=start(image)
t.shell('')
t.edit('BASE\r')
t.edit('10 A=6:PRINT "ANSWER";A*7\r20 PRINT 1/0\r30 REM last')
let reads=t.reads
assert.match(t.edit('\x12'),/ANSWER 42\s+\?DIVISION BY ZERO ERROR IN 20/)
t.edit(' ');assert.equal(t.row(),'20 PRINT 1/0')
assert.equal(t.reads,reads,'a small program reads the card')
t.edit('\x1b[F\x082');assert.equal(t.row(),'20 PRINT 1/2')
assert.match(t.edit('\x12'),/ANSWER 42\s+\.5/);t.edit(' ')
assert.deepEqual([t.runs.kept,t.runs.loaded],[2,0])
t.edit('\x13B:ANSWER.BAS\r')
assert.equal(text(image,'ANSWER.BAS'),'10 A=6:PRINT "ANSWER";A*7\r\n20 PRINT 1/2\r\n30 REM last')
// Open another and come back to it.
t.edit('\x0fTIMES.BAS\r');assert.match(t.m.screen()[0],/TIMES\.BAS/)
t.edit('\x0fB:ANSWER.BAS\r');assert.match(t.m.screen()[0],/B:ANSWER\.BAS/)
assert.equal(t.row(),'10 A=6:PRINT "ANSWER";A*7')
t.shell('\x11')
pass('Edit, run, error row, save and reopen')

// A program too large for both parts, put on the card and booted cold.
const large=padded(e,['10 REM first','20 INPUT A','30 PRINT "SUM";A+1','40 PRINT 1/0','50 REM last'],s.KEEPTOP-3000,0)
work(image).write('LARGE.BAS',Buffer.from(large.join('\r\n')+'\x1a'))
image=image.slice();t=start(image)
t.edit('BASE B:ANSWER.BAS\r')
assert.match(t.edit('\x12'),/ANSWER 42\s+\.5/);t.edit(' ')
t.edit('\x0fB:LARGE.BAS\r')
for(const turn of [1,2]){
  reads=t.reads
  t.says('\x12',/\? $/)
  assert(t.reads>reads,'a large program does not read the card')
  assert.match(t.edit('4\r'),/SUM 5\s+\?DIVISION BY ZERO ERROR IN 40/)
  t.edit(' ');assert.equal(t.row(),'40 PRINT 1/0')
  assert.deepEqual([t.runs.kept,t.runs.loaded],[1,turn])
}
t.edit('\x1b[F\x085');t.edit('\x13B:LARGE2.BAS\r')
assert.equal(text(image,'LARGE2.BAS'),large.join('\r\n').replace('1/0','1/5'))
t.shell('\x11')
pass('Cold boot, both shapes of a run, error row and save')

// CAVERNS from the card, to its first question. Break brings its row.
t.edit('BASE CAVERNS\r')
assert.match(t.says('\x12',/\? $/),/darkened room/)
t.m.enqueueKey(38,1)
assert.match(t.edit(''),/Break in \d+/)
t.edit(' ');t.shell('\x11')
pass('CAVERNS')

// Ctrl-B from a small program and from the large one: an error leads to its
// row, the correction compiles, and the program runs from the shell.
for(const [name,rows,bad,good,result] of [
  ['SMALL',['10 A=6:PRINT "ANSWER";A*7','20 PRINT "HALF";1/2'],'15 A=','7',/ANSWER 42[\s\S]*HALF \.5/],
  ['BIG',padded(e,['10 A=6:PRINT "ANSWER";A*7','20 PRINT "HALF";1/2','30 END'],s.KEEPTOP-3000,0),'15 A=','7',/ANSWER 42[\s\S]*HALF \.5/]
]){
  work(image).write(name+'.BAS',Buffer.from([rows[0],bad,...rows.slice(1)].join('\r\n')+'\x1a'))
  image=image.slice();t=start(image)
  t.edit('BASE B:'+name+'.BAS\r')
  assert.match(t.edit('\x02',name+' error'),/SYNTAX ERROR IN 15/)
  t.edit(' ');assert.equal(t.row(),bad)
  t.edit('\x1b[F'+good);assert.equal(t.row(),bad+good)
  assert.match(t.edit('\x02',name+' build'),/COM WRITTEN/i)
  t.edit(' ');assert.equal(t.row(),bad+good)
  assert.match(t.edit('\x12',name+' run'),/ANSWER 42[\s\S]*HALF \.5/);t.edit(' ')
  t.shell('\x11')
  assert.match(t.shell('B:'+name+'\r'),result)
}
pass('Compile error row, compile and the compiled program')
for(const label of ['WORK','BASIC'])assert.deepEqual(volume(image,label).verify(),[],label)
