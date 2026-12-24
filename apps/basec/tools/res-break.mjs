// Ctrl-C in build/packed.com, or in programs compiled by build/BASEC.COM. Both
// must stop in the same places and say the same.
// node tools/res-break.mjs TECOS [SHARE/SHARES] [compiled]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const [share,shares]=(process.argv[3]??'0/1').split('/').map(Number),compiled=process.argv[4]==='compiled'
const s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
const files=compiled?{'BASEC.COM':read('build/BASEC.COM'),'BASEC.RTL':read('build/BASEC.RTL')}:{'BASE.COM':read('build/packed.com')}
const cases=[
  // name, rows, the lines it may stop in, options
  ['A loop by GOTO',['X=X+1','GOTO 10'],[10,20]],
  ['One line',['GOTO 10'],[10]],
  ['A loop by IF',['PRINT "GO"','X=X+1:IF X>0 THEN 20'],[20]],
  ['A loop by ON',['X=1','ON X GOTO 10'],[10,20]],
  ['FOR on one line',['FOR I=1 TO 1E9:NEXT','PRINT "END"'],[10]],
  ['Integer FOR on one line',['FOR J=1 TO 1E9:FOR I%=1 TO 30000:NEXT:NEXT'],[10]],
  ['FOR that counts down',['FOR J=1 TO 1E9:FOR I%=30000 TO 1 STEP -1:NEXT:NEXT'],[10]],
  ['FOR with a fraction',['FOR I=1 TO 1E9 STEP .5','NEXT'],[10,20]],
  ['Subroutines',['GOSUB 30','GOTO 10','RETURN'],[10,20,30]],
  ['A subroutine that never returns fills no memory first',['FOR I=1 TO 100:GOSUB 20:NEXT','GOTO 20'],[20]],
  ['WAIT',['PRINT "GO"','WAIT 254,0','PRINT "END"'],[20]],
  ['A routine that never settles',['ON CHANGE X GOSUB 40','YIELD','END','X=X+1:RETURN'],[20,40]],
  ['ON ERROR does not trap it',['ON ERROR GOTO 40','X=X+1','GOTO 20','PRINT "TRAPPED"'],[20,30]],
  ['A loop of errors',['ON ERROR GOTO 30','PRINT 1/0','RESUME 10'],[10,20,30],{text:/^Break in/}],
  ['GET',['GET A$:IF A$="" THEN 10','GOTO 10'],[10,20]],
  ['GET alone',['GET A$:PRINT "GOT";ASC(A$+" ")','FOR I=1 TO 3000:NEXT:GOTO 10'],[10,20],{text:/Break in/}],
  ['INKEY$',['A$=INKEY$:GOTO 10'],[10]],
  ['After text on the line',['PRINT "ABC";','GOTO 20'],[20],{text:/^ABC Break in 20$/}],
  ['After a file is started',['OPEN 1,"SCORE.DAT","W":PRINT#1,"NEW"','GOTO 20'],[20],{after:disk=>assert.equal(Buffer.from(disk.read('SCORE.DAT')).toString('latin1').slice(0,3),'OLD')}],
  ['INPUT while a file is written',['OPEN 1,"SCORE.DAT","W":PRINT#1,"NEW"','INPUT A$:PRINT "NO"'],[20],{text:/Break in 20$/,after:disk=>assert.equal(Buffer.from(disk.read('SCORE.DAT')).toString('latin1').slice(0,3),'OLD')}],
  ['A string of work',['A$=A$+"X":IF LEN(A$)>200 THEN A$=""','GOTO 10'],[10,20]],
  ['A serial console',['X=X+1:GOTO 10'],[10],{serial:'\x03'}],
  ['A serial console with FOR',['FOR I=1 TO 1E9:NEXT'],[10],{serial:'\x03'}],
  ['A serial console after keys',['X=X+1:GOTO 10'],[10],{serial:'abcdefghijk\x03'}],
  ['Serial keys kept for GET',['FOR I=1 TO 400:NEXT','GET A$:IF A$="" THEN 20','PRINT A$;:GOTO 20'],[20,30],{serial:'xyz\x03',text:/^XYZ Break in/i}],
  ['Serial keys kept for INKEY$',['FOR I=1 TO 400:NEXT','A$=INKEY$:IF A$="" THEN 20','PRINT A$;:GOTO 20'],[20,30],{serial:'xyz\x03',text:/^XYZ Break in/i}],
  // Neither key alone stops it.
  ['Ctrl alone, then C alone',['FOR I=1 TO 2000:NEXT:PRINT "END"'],[],{keys:[[0,1],[4,6]]}],
].filter((_,i)=>i%shares===share)
function run(rows,{serial,keys}={}){
  const source=Buffer.from(rows.map((r,i)=>(10*i+10)+' '+r).join('\r\n')+'\r\n\x1a')
  const {m,disk}=boot({...files,'TEST.BAS':source,'SCORE.DAT':Buffer.from('OLD\r\n\x1a')})
  if(compiled)assert.match(m.command('BASEC TEST',{maxCycles:3000e6}),/COM written/)
  if(serial)m.command('CON TTY')
  const via=serial?'serial':'matrix',pump=()=>{if(m.pending?.length)m.pumpInput()}
  const until=(name,budget=400e6)=>m.runUntil(()=>{pump();return on(m,name)},budget,name)
  let from
  if(compiled){
    m.enqueueInput('TEST\r',via)
    m.runUntil(()=>{pump();return m.pc===0x103&&m.read(0x103)===0x21},400e6,'the program')
    from=m.output.length
  }else{
    m.enqueueInput('BASE TEST\r',via);until('EDKEY')
    from=m.output.length
    m.enqueueInput('\x12',via);until('RUNLINE')
  }
  const done=()=>compiled?m.ready():on(m,'GOEDIT'),wait=n=>{const end=m.cycles+n;m.runUntil(()=>{pump();return done()||m.cycles>end},n+1e6,'work')}
  wait(8e6)
  if(!keys)assert(!done(),'it ended by itself: '+m.text(from))
  const start=m.cycles
  if(serial){
    // A byte arrives while the program looks, as nothing holds it.
    for(const c of serial){m.enqueueInput(c,'serial');m.runUntil(()=>{pump();return done()||!m.pending?.length},300e6,'the key');wait(1e6)}
  }else for(const held of keys??[[[0,1],[4,6]]]){
    const on=Array.isArray(held[0])?held:[held]
    for(const k of on)m.tec1g.applyMatrixKey(...k,true)
    if(keys){wait(3e6);for(const k of on)m.tec1g.applyMatrixKey(...k,false)}
  }
  let end
  m.runUntil(()=>{pump();if(done()){end=m.cycles;return true}return false},400e6,'the end')
  if(!serial&&!keys){m.tec1g.applyMatrixKey(0,1,false);m.tec1g.applyMatrixKey(4,6,false)}
  if(!compiled)until('EDKEY')
  const text=m.text(from).replace(/\x1b\[[\d;]*[A-Za-z]/g,'').split(/\s+\d*[A-P](?::\S*)?>|\[Edit\]/)[0].trim().replace(/\s+/g,' ')
  return {text,ms:Math.round((end-start)/4e3),disk,m}
}
const failed=[]
for(const [name,rows,lines,o={}] of cases)try{
  const r=run(rows,o),got=r.text.match(/Break in (\d+)$/)
  if(lines.length)assert(got&&lines.includes(Number(got[1])),'it says '+JSON.stringify(r.text.slice(-200)))
  else assert.equal(r.text,'END')
  if(o.text)assert.match(r.text,o.text)
  o.after?.(r.disk)
  console.log(name+': '+r.text.slice(-40)+', '+r.ms+' ms')
}catch(x){failed.push(name);console.log('FAIL '+name+': '+x.message.slice(0,400))}
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
console.log('Share '+share+' of '+shares+' passed')
