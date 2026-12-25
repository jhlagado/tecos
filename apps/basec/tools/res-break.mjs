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
  ['Serial keys kept for GET',['FOR I=1 TO 20000:NEXT','GET A$:IF A$="" THEN 20','PRINT A$;:GOTO 20'],[20,30],{serial:'xyz',seen:'xyz',late:'\x03',text:/^XYZ Break in/i}],
  ['Serial keys kept for INKEY$',['FOR I=1 TO 20000:NEXT','A$=INKEY$:IF A$="" THEN 20','PRINT A$;:GOTO 20'],[20,30],{serial:'xyz',seen:'xyz',late:'\x03',text:/^XYZ Break in/i}],
  ['INPUT',['INPUT A$:PRINT "NO"'],[10],{text:/^\? Break in 10$/}],
  ['INPUT with a prompt and part of a line',['X=1','INPUT "NAME";A$:PRINT "NO"'],[20],{typed:'AB1',text:/^NAME\? AB1 Break in 20$/}],
  ['INPUT of a number',['INPUT A:PRINT "NO"'],[10],{typed:'12',text:/^\? 12 Break in 10$/}],
  ['INPUT asking for more',['INPUT A,B:PRINT "NO"'],[10],{typed:'12\r',text:/^\? 12 \?\? Break in 10$/}],
  ['INPUT past the end of a line',['INPUT A$:PRINT "NO"'],[10],{typed:'X'.repeat(82),text:/^\? X{80} Break in 10$/}],
  ['INPUT under ON ERROR',['ON ERROR GOTO 30','INPUT A$','PRINT "TRAPPED"'],[20]],
  ['INPUT in a subroutine and a loop',['FOR I=1 TO 3:GOSUB 20:NEXT','INPUT A$:RETURN'],[20],{typed:'A\rB\r',text:/^\? A \? B \? Break in 20$/}],
  ['INPUT on a serial console',['INPUT A$:PRINT "NO"'],[10],{serial:'AB\x03',text:/^\? AB Break in 10$/}],
  // Lines that are typed to the end, and what the program then prints.
  ['A line for INPUT',['INPUT A$:PRINT "<";A$;">";LEN(A$)'],[],{typed:'HI THERE\r',end:'? HI THERE <HI THERE> 8'}],
  ['An empty line',['A$="OLD":INPUT A$:PRINT "<";A$;">"'],[],{typed:'\r',end:'? <OLD>'}],
  ['A quoted item, a number and one too many',['INPUT A$,B:PRINT A$;B'],[],{typed:'"A,B",4,5\r',end:'? "A,B",4,5 ?EXTRA IGNORED A,B 4'}],
  ['A bad number',['INPUT A:PRINT A'],[],{typed:'X\r7\r',end:'? X ?REDO FROM START ? 7 7'}],
  ['A full line',['INPUT A$:PRINT LEN(A$)'],[],{typed:'Y'.repeat(80)+'\r',end:/^\? Y{80} 80$/}],
  ['A line too long',['INPUT "Q";A$:PRINT A$'],[],{typed:'Y'.repeat(85)+'\rOK\r',end:/^Q\? Y{80} ?\?REDO FROM START Q\? OK OK$/}],
  ['A second line too long',['INPUT A,A$:PRINT A;A$'],[],{typed:'1\r'+'Y'.repeat(81)+'\r2,B\r',end:/^\? 1 \?\? Y{80} ?\?REDO FROM START \? 2,B 2 B$/}],
  ['Backspace, before the line and in it',['INPUT A$:PRINT "<";A$;">";LEN(A$)'],[],{typed:'\bAX\b\bBC\r',end:/<BC> 2$/}],
  ['Control keys and a cursor key do nothing',['INPUT A$:PRINT "<";A$;">";LEN(A$);POS(0)'],[],{serial:'A\t\n\x15\x18\x7f\x1b[DB\x1bOCC\r',end:'? ABC <ABC> 3 8'}],
  ['POS after INPUT',['INPUT A$:PRINT POS(0)'],[],{typed:'ABC\r',end:'? ABC 0'}],
  ['Serial keys past the eighth are dropped',['FOR I=1 TO 20000:NEXT','INPUT A$:PRINT "<";A$;">"'],[],{serial:'abcdefghij',seen:'? abcdefgh',late:'Z\r',end:'? abcdefghZ <abcdefghZ>'}],
  ['Lines too long in a row keep no stack',['INPUT A$:PRINT A$'],[],{typed:('Y'.repeat(81)+'\r').repeat(4)+'OK\r',level:true,end:/OK OK$/}],
  ['A line too long, with files',['OPEN 1,"SCORE.DAT","R"','INPUT A$:INPUT#1,B$:INPUT C$:PRINT A$;B$;C$'],[],{typed:'Y'.repeat(81)+'\rA\rC\r',end:/\? A \? C AOLDC$/}],
  ['The bytes of an INPUT',['INPUT "N";A$,B:PRINT B'],[],{typed:'A\tB\bC\r5\r',end:/5$/,raw:'N? AB\b \bC\r\n?? 5\r\n 5 \r\n'}],
  ['Serial keys kept for INPUT',['FOR I=1 TO 20000:NEXT','INPUT A$:PRINT "<";A$;">"'],[],{serial:'xyz\r',end:'? xyz <xyz>'}],
  // Neither key alone stops it.
  ['Ctrl alone, then C alone',['FOR I=1 TO 2000:NEXT:PRINT "END"'],[],{keys:[[0,1],[4,6]]}],
].filter((_,i)=>i%shares===share)
function run(rows,{serial,keys,typed,late,seen,level,end:whole}={}){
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
  const levels=[]
  if(typed)for(const c of typed){m.enqueueInput(c,'matrix');m.runUntil(()=>{pump();return done()||!m.pending?.length},300e6,'a key');wait(1e6)
    // The deepest the stack goes while it waits for the next line.
    if(level&&c==='\r'&&!done()){let low=65535;const till=m.cycles+1e5;m.runUntil(()=>{if(!done())low=Math.min(low,m.cpu.cpu.sp);return m.cycles>till},2e6,'the stack');levels.push(low)}}
  if(!keys&&!(whole&&typed))assert(!done(),'it ended by itself: '+m.text(from))
  const start=m.cycles
  if(serial){
    // A byte arrives while the program looks, as nothing holds it.
    for(const c of serial){m.enqueueInput(c,'serial');m.runUntil(()=>{pump();return done()||!m.pending?.length},300e6,'the key');wait(1e6)}
    // These come once the program has shown the ones kept.
    if(late){m.runUntil(()=>{pump();return m.text(from).includes(seen)},400e6,'the kept keys');for(const c of late){m.enqueueInput(c,'serial');wait(3e6)}}
  }else if(!whole)for(const held of keys??[[[0,1],[4,6]]]){
    const on=Array.isArray(held[0])?held:[held]
    for(const k of on)m.tec1g.applyMatrixKey(...k,true)
    if(keys){wait(3e6);for(const k of on)m.tec1g.applyMatrixKey(...k,false)}
  }
  let end
  m.runUntil(()=>{pump();if(done()){end=m.cycles;return true}return false},400e6,'the end')
  if(!serial&&!keys&&!whole){m.tec1g.applyMatrixKey(0,1,false);m.tec1g.applyMatrixKey(4,6,false)}
  if(!compiled)until('EDKEY')
  const text=m.text(from).replace(/\x1b\[[\d;]*[A-Za-z]/g,'').split(/\s+\d*[A-P](?::\S*)?>|\[Edit\]/)[0].trim().replace(/\s+/g,' ')
  return {raw:m.output.slice(from),levels,text,ms:Math.round((end-start)/4e3),disk,m}
}
const failed=[]
for(const [name,rows,lines,o={}] of cases)try{
  const r=run(rows,o),got=r.text.match(/Break in (\d+)$/)
  if(lines.length)assert(got&&lines.includes(Number(got[1])),'it says '+JSON.stringify(r.text.slice(-200)))
  else if(o.end instanceof RegExp)assert.match(r.text,o.end)
  else assert.equal(r.text,o.end??'END')
  if(o.raw)assert(Buffer.from(r.raw).toString('latin1').includes(o.raw),'it sends '+JSON.stringify(Buffer.from(r.raw).toString('latin1').slice(-200)))
  if(o.level)assert(r.levels.length===4&&new Set(r.levels).size===1,'the stack at each line: '+r.levels)
  if(o.text)assert.match(r.text,o.text)
  o.after?.(r.disk)
  console.log(name+': '+r.text.slice(-40)+', '+r.ms+' ms')
}catch(x){failed.push(name);console.log('FAIL '+name+': '+x.message.slice(0,400))}
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
console.log('Share '+share+' of '+shares+' passed')
