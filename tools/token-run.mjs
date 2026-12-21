// Emulated execution gates. Full snapshots below are test oracles only.
import {PassThrough} from 'node:stream'
import {setImmediate as tick} from 'node:timers/promises'
import {terminal} from './token-terminal.mjs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {readFileSync} from 'node:fs'
import {Session,image,boot} from './token-execute.mjs'
import {readSource} from './token-audit.mjs'
import {unpack} from './token-pack.mjs'

const {s,bytes}=image
const sha=b=>createHash('sha256').update(b).digest('hex')
const report={image:sha(bytes),used:s.USEDEND-256,padding:s.IMAGEEND-s.USEDEND,
  stack:s.BZSTKTOP-s.BZSTACK,base:s.TEXTBASE,cases:[],examples:{}}
const open=(e,text)=>e.open([Buffer.from(text)],'TEST.BAS')
const source=e=>unpack(e.doc.buffer,true).source
function run(e,opts) {
  const d=e.doc
  e.flush()
  const before=Buffer.from(d.buffer)
  const parsed=unpack(before,true)
  const clip=Buffer.from(d.mem.subarray(d.clip,d.arena.high))
  const r=e.run(opts)
  assert.equal(source(e),parsed.source)
  assert.deepEqual(d.mem.subarray(d.clip,d.arena.high),clip)
  const expected=before
  for(const p of parsed.caches) d.buffer.copy(expected,p,p,p+2)
  for(const [tag,p] of parsed.decimals) {
    assert([12,14].includes(d.buffer[tag]))
    expected[tag]=d.buffer[tag]
    d.buffer.copy(expected,p,p,p+4)
  }
  for(const p of parsed.stubs) d.buffer.copy(expected,p,p,p+18)
  assert.deepEqual(d.buffer,expected)
  return r
}
const output=r=>r.out.split('\x1b[H').at(-1).split('[Edit]')[0].trim().replace(/\s+/g,' ')
const e=new Session()
function test(name,text,want,row,opts) {
  open(e,text)
  const r=run(e,opts)
  if (output(r)!==want) console.error(name,e.doc.buffer.toString('hex').slice(0,180))
  assert.equal(output(r),want,name)
  assert.equal(r.row,row,name)
  if(row!==undefined) assert.equal(e.row,row)
  report.cases.push({name,...r,out:output(r)})
  return r
}
test('order','100 PRINT "A";:GOTO 32768 :END\r\r0 PRINT "C":END\r32768 PRINT "B";:GOTO 0','ABC')
test('integer branch','10 I%=1:IF I%=1 GOTO 32768\r20 PRINT "BAD":END\r32768 PRINT "YES"','YES')
test('else','10 IF 0 THEN 0 ELSE 63999\r0 PRINT "BAD":END\r63999 PRINT "YES"','YES')
test('on goto','10 ON 0 GOTO 30,40:ON 2 GOTO 30,40\r30 PRINT "BAD":END\r40 PRINT "YES"','YES')
test('disarm','1 ON ERROR GOTO 10:ON ERROR GOTO 0\r2 PRINT 1/0\r10 PRINT "BAD"','?DIVISION BY ZERO ERROR IN 2',1)
test('moved function','90 DEF FNA(X)=X+1.2500\r10 PRINT FNA(2)','3.25')
e.split()
assert.equal(output(run(e)),'3.25')
assert.equal(source(e),'\r90 DEF FNA(X)=X+1.2500\r10 PRINT FNA(2)')
test('go','20 GO TO 0\r0 PRINT "ZERO"','ZERO')
test('on','10 FOR I%=1 TO 3:ON I% GOSUB 63999,0:PRINT ".";:NEXT:END\r63999 PRINT "A";:RETURN\r0 PRINT "B";:RETURN','A.B..')
test('trap','50 ON ERROR GOTO 63999\r30 PRINT 1/0\r60 ON ERROR GOTO 0:PRINT "OK":END\r63999 PRINT ERR,ERL:RESUME 60','11 30 OK')
test('skip','5 IF 0 THEN DATA "x:y":PRINT 1.25 ELSE PRINT "Y"\r10 IF 0 THEN REM ELSE : DATA 3\r20 PRINT "Z"','Y Z')
test('types','10 DEFINT A-C\r20 A=255:B=256:C=A+B:PRINT C','511')
test('function','10 DEF FNA(X)=SQR(X^2+9)\r20 DEF FNB(Y)=FNA(Y)+1\r30 X=7:Y=8:PRINT FNB(4),X,Y','6 7 8')
test('decimals','10 FOR I%=1 TO 2:PRINT 1.25000+2.75:NEXT','4 4')
assert.equal(output(run(e)),'4 4')
test('data','7 REM DATA 999\r\r8 DATA "A:B",123\r9 READ A$,K%:RESTORE:READ B$:PRINT A$;B$;K%','A:BA:B 123')
test('bad data','100 READ A\r\r0 DATA BAD','?SYNTAX ERROR IN 0',2)
test('no data','100 REM 1\r63999 READ A', '?OUT OF DATA ERROR IN 63999',1)
const gc=test('collection','10 DIM A$(2):A$(2)="permanent":DATA "another":READ D$\r20 FOR I%=1 TO 160:T$=STRING$(200,65):NEXT\r30 PRINT A$(2);D$;LEN(T$)','permanentanother 200')
assert(gc.gc)
for (const n of [0,220]) {
  const pad=n?':A=1.1'.repeat(24):''
  test('return '+n,'\r63999 GOSUB 0:PRINT 1/0'+pad+'\r0 RETURN','?DIVISION BY ZERO ERROR IN 63999',1)
  assert.equal(e.doc.mem[e.doc.seek(1)]===0,!!n)
  test('next '+n,'\r63999 FOR I%=1 TO 2:IF I%=2 THEN PRINT 1/0'+pad+'\r0 NEXT','?DIVISION BY ZERO ERROR IN 63999',1)
  assert.equal(e.doc.mem[e.doc.seek(1)]===0,!!n)
}
test('break','0 REM LOOP\r90 GOTO 90','Break in 90',1,{interrupt:true})
e.find('GOTO 90','PRINT "OK"')
assert.equal(output(run(e)),'OK')
test('fault','100 GOTO 5\r\r5 PRINT 1/0','?DIVISION BY ZERO ERROR IN 5',2)
e.find('1/0','1/2')
e.travel(-2)
e.split()
assert.equal(output(run(e)),'.5')
let saved
e.save((name,chunks)=>{saved=Buffer.concat([...chunks])})
e.open([saved],'TEST.BAS')
assert.equal(output(run(e)),'.5')
for (const name of ['TIMES','BOUNCE','LIFE','CAVERNS']) {
  const session=new Session(), d=session.doc
  open(session,readSource(name))
  const hits=[]
  const r=run(session,{observe(m,s,no){
    if(name==='TIMES' && no===50) m.enqueueInput('SAM\r','matrix')
    if(name==='TIMES' && no===70) m.enqueueInput('7\r','matrix')
    if(no===(name==='BOUNCE'?640:360) && ['BOUNCE','LIFE'].includes(name)) {
      hits.push(m.cycles)
      assert(m.read(m.sym('VCLAIM'))&16)
      if(hits.length===3) m.enqueueInput('q','matrix')
    }
  }})
  assert.equal(source(session),readSource(name))
  if(name==='CAVERNS') {
    assert.equal(r.row,10)
    assert.match(session.text,/^110 DIM/)
    assert.match(r.out,/OUT OF MEMORY/)
  } else {
    assert(!r.error)
    assert.match(r.out,{TIMES:/THEY ADD UP TO 546/,BOUNCE:/THANKS FOR PLAYING/,LIFE:/GENERATIONS/}[name])
  }
  const twoFrames=hits[2]-hits[0]
  if (['BOUNCE','LIFE'].includes(name)) assert(twoFrames<=(name==='LIFE'?11370879:219856))
  const cells=d.env.names[0].length*4+d.env.names[1].length*3
  report.examples[name]={packed:d.used,cells,afterCells:d.clip-d.top-cells,
    ...r,out:output(r).slice(-75),twoFrames:hits.length?twoFrames:undefined}
}
test('next outside','10 NEXT','?NEXT WITHOUT FOR ERROR IN 10',0)
test('next across sub','10 FOR I%=1 TO 2:GOSUB 20:END\r20 NEXT','?NEXT WITHOUT FOR ERROR IN 20',1)
open(e,'10 GOTO 10')
e.copy()
assert.throws(()=>e.run({limit:0}),/Execution limit/)
assert.equal(e.text,'10 GOTO 10')
const cancel=e.execute()
assert(!cancel.next().done)
cancel.return()
assert.throws(()=>e.run({observe(){throw new Error('probe')}}),/probe/)
assert.equal(Buffer.concat([...e.doc.save()]).toString(),'10 GOTO 10\x1a')
assert.equal(e.text,'10 GOTO 10')
const loop=e.execute()
assert(!loop.next().done)
e.key('x')
assert(!loop.next().done)
e.key('\x03')
let step
do {step=loop.next()} while(!step.done)
assert.equal(step.value.error,'break')
assert.equal(e.m.pending.length,0)
e.find('GOTO 10','INPUT A$:PRINT "Answer ";A$')
for(let i=0;i<2;i++){
  const r=run(e,{observe(m,s,line){
    if(m.pc===s.RUNSTMT && !m.pending?.length && m.read(m.cpu.cpu.h*256+m.cpu.cpu.l)===0x85)
      e.key('OK\r')
  }})
  assert.match(r.out,/Answer OK/)
}
report.recovery='timeout, queued key, Break, edit, two INPUT runs'
// Compare the same complete loops from runProg through edDone.
const prior=JSON.parse(readFileSync('build/symbols.json'))
report.loops=[]
for(const body of ['I%=I%+1','I%=I%+256','X=X+1.25','A%(1)=A%(1)+1',
  'X=X+Y','IF I%<5 THEN I%=I%+1','A$="HELLO"','X=1','K%=1']) {
  const text='10 FOR N%=1 TO 90\r20 '+body+'\r30 NEXT\r40 PRINT I%,K%,X'
  const {m}=boot({'PROBE.BAS':Buffer.from(text.replaceAll('\r','\r\n')+'\x1a')})
  m.type('BASE PROBE\r')
  m.runUntil(()=>m.pc===prior.EDKEY,50e6)
  m.type('\x12')
  m.runUntil(()=>m.pc===prior.RUNPROG,50e6)
  const start=m.cycles,from=m.output.length
  m.runUntil(()=>m.pc===prior.EDDONE,80e6)
  const old=m.cycles-start
  open(e,text)
  const r=run(e)
  assert(!r.error)
  assert.equal(output(r),m.text(from).trim().replace(/\s+/g,' '))
  assert(r.cycles<=old,body)
  report.loops.push({body,released:old,packed:r.cycles,integerBytes:r.ints})
}
// Compare stored binary values, including the second (cached) pass.
const floats='10 FOR I%=1 TO 2\r20 A=1.23456789:B=9.87654321E-7:C=SQR(A):D=A^2:E=SIN(B):F=1.0/3\r30 NEXT'
{
  const {m}=boot({'FLOAT.BAS':Buffer.from(floats.replaceAll('\r','\r\n')+'\x1a')})
  m.type('BASE FLOAT\r')
  m.runUntil(()=>m.pc===prior.EDKEY,50e6)
  m.type('\x12')
  m.runUntil(()=>m.pc===prior.EDDONE,80e6)
  const at=m.read(prior.VARBASE)+256*m.read(prior.VARBASE+1)
  const values=Buffer.from(Array.from({length:28},(_,i)=>m.read(at+i)))
  assert.equal(m.read(prior.NNUM),7)
  open(e,floats)
  for(let pass=0;pass<2;pass++){
    const r=run(e)
    assert(!r.error,r.out)
    const p=e.doc.mem.readUInt16LE(s.VARBASE)
    assert.deepEqual(e.doc.mem.subarray(p,p+28),values)
  }
  report.numericCells=values.toString('hex')
}
const build=new Session()
open(build,'90 GOTO 32768 :END\r\r32768 A=\r5 PRINT A')
const error=build.build()
assert.deepEqual(error,{code:1,message:'?SYNTAX ERROR IN 32768',row:2})
assert.equal(build.text,'32768 A=')
build.edge(true)
build.insert('7')
assert.equal(output(run(build)),'7')
const compiled=build.build()
assert.equal(compiled.code,0)
const standalone=boot({'PACK.COM':compiled.program}).m.command('PACK')
assert.match(standalone,/\r\n 7 \r\n/)
report.build={error,bytes:compiled.program.length,sha256:sha(compiled.program),standalone}
const terminalSession=new Session()
open(terminalSession,'10 GOTO 10')
const input=new PassThrough(),out=new PassThrough()
input.setRawMode=flag=>{input.isRaw=flag}
let screen=''
out.on('data',b=>{screen+=b})
terminal(terminalSession,input,out)
input.write('\x1b[15~')
assert.match(screen,/Linked/)
assert(!screen.includes('[Edit]'))
input.write('\x12')
input.write('x')
await tick()
input.write('\x03')
for(let i=0;i<150 && !screen.includes('[Edit]');i++) await tick()
assert.match(screen,/Break in 10/)
input.write(' ')
input.write('\x14GOTO 10\rPRINT "BACK"\r')
input.write('\x12')
for(let i=0;i<150 && screen.split('[Edit]').length<3;i++) await tick()
assert.match(screen,/BACK\r\n/)
input.write(' \x11YES\r')
assert.equal(input.isRaw,false)
report.terminal='F5 link, Ctrl-R, queued x, Ctrl-C, replace, rerun, exit'
console.log(JSON.stringify(report,null,2))
