// ON CHANGE, YIELD and KEY on the emulated machine, in build/packed.com or
// compiled by build/BASEC.COM. Both must give the same results.
// node tools/res-watch.mjs TECOS [SHARE/SHARES] [compiled]
// The cases do not depend on each other. 0/3, 1/3 and 2/3 can run at once.
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at,watchKept} from './res-boot.mjs'
const base=read('build/packed.com'),s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')

const compiled=process.argv[4]==='compiled'
const compiler=compiled&&{'BASEC.COM':read('build/BASEC.COM'),'BASEC.RTL':read('build/BASEC.RTL')}
// Compile and run SOURCE. DRIVE sees the machine at the start of each line.
// CODE is that of the interpreter for the same error, from its text. FOREVER
// is the cycles to run a program that does not end.
const texts={13:/TYPE MISMATCH ERROR IN (\d+)/,2:/SYNTAX ERROR IN (\d+)/,5:/ILLEGAL QUANTITY ERROR IN (\d+)/,9:/BAD SUBSCRIPT ERROR IN (\d+)/}
function native(source,{drive,serial,limit=400e6,forever}={}){
  const {m,disk}=boot({...compiler,'TEST.BAS':Buffer.from(source.trim().replaceAll('\n','\r\n')+'\x1a')})
  const word=p=>m.read(p)+256*m.read(p+1),seen={low:65535,cycles:0}
  const result=text=>{
    const code=Object.keys(texts).find(k=>texts[k].test(text))
    return {text:code?'':text,seen,code:Number(code??0),line:code?Number(text.match(texts[code])[1]):0,disk,m}
  }
  const said=m.command('BASEC TEST',{maxCycles:3000e6})
  if(!/COM written/.test(said))return result(said)
  seen.size=disk.read('TEST.COM').length
  if(serial)m.command('CON TTY')
  m.enqueueInput('TEST\r',serial?'serial':'matrix')
  const pump=()=>{if(m.pending?.length)m.pumpInput()}
  m.runUntil(()=>{pump();return m.pc===0x103&&m.read(0x103)===0x21},limit,'the program')
  // Each line starts with LD HL,line and LD (context),HL.
  assert.equal(m.read(0x106),0x22)
  const context=word(0x107),from=m.output.length,start=m.cycles
  const line=()=>{
    if(m.read(m.pc)!==0x22||word(m.pc+1)!==context)return false
    seen.low=Math.min(seen.low,word(context+6)||65535)
    seen.high=Math.max(seen.high??0,word(context+6))
    drive?.(m,m.cpu.cpu.h*256+m.cpu.cpu.l,word)
    return true
  }
  m.runUntil(()=>{pump();line();return forever?m.cycles-start>forever:m.ready()},limit,'run')
  seen.cycles=m.cycles-start
  seen.frames=seen.high?seen.high+7-seen.low:0
  return result(m.text(from).replace(/\x1b\[[\d;]*[A-Za-z]/g,'').replace(/\s+\d*[A-P](:\S*)?>$/,'').trim().replace(/\s+/g,' '))
}
// Run the rows of SOURCE and return what they print. DRIVE sees the machine
// at each statement, with the number of its line.
export const run=compiled?native:interpret
function interpret(source,{drive,serial,limit=400e6}={}){
  const {m,disk}=boot({'BASE.COM':base,'TEST.BAS':Buffer.from(source.trim().replaceAll('\n','\r\n')+'\x1a')})
  if(serial)m.command('CON TTY')
  watchKept(m,s,on)
  const via=serial?'serial':'matrix',word=p=>m.read(p)+256*m.read(p+1)
  const until=(name,budget=limit)=>m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return on(m,name)},budget,name)
  if(serial){m.enqueueInput('BASE TEST\r',via);until('EDKEY')}else{m.type('BASE TEST\r');until('EDKEY')}
  const from=m.output.length,seen={low:65535,cycles:0}
  m.enqueueInput('\x12',via)
  until('RUNLINE')
  const start=m.cycles
  m.runUntil(()=>{
    if(m.pending?.length)m.pumpInput()
    if(on(m,'RUNSTMT')){
      seen.low=Math.min(seen.low,word(s.RT_CTX+6))
      drive?.(m,word(s.RT_CTX),word)
    }
    return on(m,'GOEDIT')
  },limit,'run')
  seen.cycles=m.cycles-start
  seen.frames=word(s.RT_CTX+20)-seen.low
  const text=m.text(from).split('\x1b[H').at(-1).replace(/\x1b\[[\d;]*[A-Za-z]/g,'').trim().replace(/\s+/g,' ')
  return {text,seen,code:m.read(s.ERRCODE),line:word(s.FAULTNO),disk,m}
}
const [share,shares]=(process.argv[3]??'0/1').split('/').map(Number),failed=[]
let count=0
const same=(name,source,want,options)=>{
  if(count++%shares!==share)return
  const from=Date.now()
  try{
    const r=run(source,options)
    want instanceof RegExp?assert.match(r.text,want,name):assert.equal(r.text,want,name)
    options?.after?.(r)
    console.log(name+' passed '+(Date.now()-from)+' ms')
  }catch(x){failed.push(name);console.log('FAIL '+name+': '+x.message)}
}
if(process.argv[1].endsWith('res-watch.mjs')){
same('First call and every kind of number',`
10 X=1:I%=5:ON CHANGE X,I% GOSUB 100
20 YIELD:PRINT "A":YIELD:PRINT "B"
30 X=2:YIELD:I%=-300:YIELD:X=1E10:YIELD
40 X=X:I%=I%:YIELD:PRINT "C":END
100 PRINT X;I%:RETURN`,'1 5 A B 2 5 2 -300 1E+10 -300 C')
same('One call for a list, with every kind of item',`
10 DIM P(12),Q%(3),R$(3):ON CHANGE X,A$,P(3),Q%(1),R$(2) GOSUB 100
20 YIELD:X=1:A$="A":P(3)=3:Q%(1)=4:R$(2)="R":YIELD
30 P(4)=9:R$(1)="N":YIELD:P(3)=4:YIELD:R$(2)="S":YIELD:END
100 N=N+1:PRINT N;X;A$;P(3);Q%(1);R$(2):RETURN`,'1 0 0 0 2 1 A 3 4 R 3 1 A 4 4 R 4 1 A 4 4 S')
same('Lists in order, and one value in two lists',`
10 ON CHANGE Y GOSUB 100:ON CHANGE X,Y GOSUB 200
20 YIELD:PRINT "-";:X=1:Y=1:YIELD:PRINT "-";:X=2:YIELD:END
100 PRINT "Y";:RETURN
200 PRINT "XY";:RETURN`,'YXY-YXY-XY')
same('A routine that changes another value, and its own until it settles',`
10 ON CHANGE X GOSUB 100:ON CHANGE Y GOSUB 200
20 X=5:YIELD:PRINT "DONE";X;Y:END
100 PRINT "X";X:IF X>2 THEN X=X-1
110 Y=X:RETURN
200 PRINT "Y";Y:RETURN`,'X 5 X 4 X 3 X 2 Y 2 DONE 2 2')
same('Writes by every statement',`
10 ON CHANGE X GOSUB 100:ON CHANGE A$ GOSUB 200:YIELD
20 READ X,A$:YIELD:DATA 7,DATA
30 FOR X=1 TO 2:YIELD:NEXT:YIELD
40 POKE VARPTR(A$),2:YIELD:END
100 PRINT "X";X;:RETURN
200 PRINT "A";A$;:RETURN`,'X 0 AX 7 ADATAX 1 X 2 X 3 ADA')
same('Text, not descriptors',`
10 A$="ABC":ON CHANGE A$ GOSUB 100:YIELD
20 A$="AB"+"C":YIELD:A$=LEFT$("ABCD",3):YIELD:PRINT "SAME"
30 A$="ABD":YIELD:A$="":YIELD:A$="":YIELD:A$="Z":YIELD:END
100 PRINT "(";A$;")":RETURN`,'(ABC) SAME (ABD) () (Z)')
same('Text across collections',`
10 DIM B$(20):A$="KEEP"+STR$(1):ON CHANGE A$ GOSUB 100:YIELD
20 FOR I=1 TO 900:B$(I AND 15)=STRING$(200,"X")+STR$(I):YIELD:NEXT
30 PRINT N:A$="KEEP"+STR$(1):YIELD:PRINT N:A$="KEEP"+STR$(2)
40 FOR I=1 TO 300:B$(I AND 15)=STRING$(200,"Y")+STR$(I):NEXT:YIELD:PRINT N:END
100 N=N+1:PRINT A$:RETURN`,'KEEP 1 1 1 KEEP 2 2')
// Room for part of a record: too little, then enough, at every size.
for(let spare=0;spare<28;spare+=2)same('A string list with '+spare+' bytes short of an array',`
10 ON ERROR GOTO 100:A$="HELLO":DIM Z%(1):B$=STRING$(200,"X")
20 F=FRE(0):N=INT((F-4-${spare})/2)-1:DIM B%(N)
30 ON CHANGE A$ GOSUB 90
40 B$="":DIM Q%(1,3):Q%(1,0)=11:Q%(1,3)=22:YIELD:YIELD
50 A$="BYE":YIELD:PRINT Q%(1,0);Q%(1,3);C:END
90 C=C+1:RETURN
100 B$="":RESUME 30`,'11 22 2')
same('A list in a loop and a statement run again',`
10 DIM P(9)
20 T=T+1:FOR I=0 TO 3:ON CHANGE P(I) GOSUB 100:NEXT:YIELD:IF T<3 THEN 20
30 I=9:P(9)=1:YIELD:P(0)=1:P(2)=1:YIELD:PRINT "END":END
100 PRINT "P";:RETURN`,'PPEND')
// A compiled loop has no test of Ctrl-C, whatever is in it. Its frames must
// stay as they are for as long as it runs.
if(compiled)same('A routine that never settles',`
10 ON CHANGE X GOSUB 100
20 YIELD:PRINT "NEVER":END
100 X=X+1:RETURN`,'',{forever:40e6,after:r=>assert.equal(r.seen.frames,7)})
else same('A routine that never settles, stopped by Ctrl-C',`
10 ON CHANGE X GOSUB 100
20 YIELD:PRINT "NEVER":END
100 X=X+1:RETURN`,'',{drive:(()=>{let n=0;return m=>{if(++n===3000){m.tec1g.applyMatrixKey(0,1,true);m.tec1g.applyMatrixKey(4,6,true)}}})(),after:r=>{
  assert.equal(r.code,s.BROKEN)
  assert(r.seen.frames<=5,'the frames grew to '+r.seen.frames)
}})
same('Leaving a routine by GOTO',`
10 ON CHANGE X GOSUB 100
20 YIELD:PRINT "A";
30 X=X+1:IF X<4 THEN YIELD
40 PRINT "E";X:END
100 IF X=0 THEN RETURN
110 GOTO 30`,'AE 4')
same('YIELD inside a routine',`
10 ON CHANGE X GOSUB 100:ON CHANGE Y GOSUB 200:YIELD:X=1:YIELD:PRINT "E":END
100 PRINT "(X";:Y=Y+1:YIELD:PRINT ")";:RETURN
200 PRINT "Y";:RETURN`,'(XY)(XY)E')
same('IF, ELSE and a colon after YIELD',`
10 ON CHANGE X GOSUB 100
20 IF X=0 THEN YIELD ELSE PRINT "NO"
30 IF X=1 THEN PRINT "NO" ELSE X=1:YIELD:PRINT "Z"
40 FOR I=1 TO 2:X=I*2:YIELD:NEXT:PRINT "E":END
100 PRINT "C";X;:RETURN`,'C 0 C 1 Z C 2 C 4 E')
same('The line after a call, and errors in a routine',`
10 ON ERROR GOTO 200:ON CHANGE X GOSUB 100
20 YIELD:PRINT 1/0
30 ON ERROR GOTO 200:X=5:YIELD:PRINT "E":END
100 IF X=5 THEN X=6:Z=1/0
110 RETURN
200 PRINT ERR;ERL;:IF ERL=20 THEN RESUME 30
210 RESUME 110`,'11 20 11 100 E')
same('Routines that never return fill the memory',`
10 ON ERROR GOTO 200:DIM B%(FRE(0)/2-200):ON CHANGE X GOSUB 100
20 YIELD
100 X=X+1:YIELD
200 PRINT ERR;ERL;X>10:END`,'7 100 -1')
same('Subscripts of an item are worked out once',`
10 DIM P(9),Q%(3,3),R$(4):I=1:C$="AB"
20 ON CHANGE P(I*2+1),Q%(I,LEN(C$)),R$(ASC(C$)-62) GOSUB 100:YIELD
30 I=3:P(3)=1:YIELD:Q%(1,2)=1:YIELD:R$(3)="X"+C$:YIELD:P(7)=1:Q%(3,2)=1:YIELD:PRINT "E":END
100 PRINT P(3);Q%(1,2);R$(3);",";:RETURN`,'0 0 , 1 0 , 1 1 , 1 1 XAB,E')
same('No list at all','10 YIELD:YIELD:PRINT 1','1')
for(const [row,want] of [
  ['ON CHANGE X GOTO 10',2],['ON CHANGE GOSUB 10',2],['ON CHANGE 3 GOSUB 10',2],
  ['ON CHANGE X',2],['CHANGE X',2],['YIELD 5',2],['X=1 YIELD',2],['IF 1 THEN X=1 YIELD',2],['YIELD YIELD',2],['GOSUB 10 YIELD',2],['ON 1 GOSUB 10 YIELD',2],['FOR I=1 TO 2 YIELD:NEXT',2],['PRINT KEY("@")',5],['PRINT KEY("*")',5],
  ['PRINT KEY("")',5],['PRINT KEY(64)',5],['PRINT KEY(-1)',5],
  ['ON CHANGE P(11) GOSUB 10',9]
])same(row,'10 '+row,'',{after:r=>assert.deepEqual([r.code,r.line],[want,10])})

// Keys. Each is held while line 20 runs, then let go.
const names=[...'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 '].map(c=>[c,c===' '?13:/\d/.test(c)?19+Number(c):36+c.charCodeAt(0)-65])
const {getMatrixCombosForAscii}=await import(process.argv[2]+'/node_modules/@jhlagado/debug80-runtime/dist/platforms/tec1g/matrix-keymap.js')
for(const [c,k] of names)assert(getMatrixCombosForAscii(c.toLowerCase().charCodeAt(0)).some(o=>o.row*8+o.col===k&&o.modifier===undefined),'the matrix place of '+c)
const press=(m,k,down)=>m.tec1g.applyMatrixKey(k>>3,k&7,down)
{
  // The character and the number agree for the key held, and no other is down.
  const rows=names.map(([c],i)=>`${100+i} K=${i}:B=0:FOR J=1 TO ${names.length}:B=B-KEY(MID$(N$,J,1)):NEXT:PRINT KEY("${c.toLowerCase()}")*B;`)
  let held
  same('KEY of every letter, digit and space',`10 N$="${names.map(n=>n[0]).join('')}"\n${rows.join('\n')}\n900 PRINT "E"`,
    names.map(()=>'-1').join(' ')+' E',{limit:2000e6,drive:(m,no)=>{
      const k=names[no-100]?.[1]
      if(k===held)return
      if(held!==undefined)press(m,held,false)
      if(k!==undefined)press(m,k,true)
      held=k
    }})
}
{
  let held
  const codes=[0,1,2,3,4,5,6,7,8,9,63]
  let turn=0
  same('KEY by number',`
10 N=0
20 FOR I=0 TO 63:IF KEY(I) THEN PRINT I;
30 NEXT:T=T+1:IF T<${codes.length} THEN 10`,codes.join(' '),{limit:2000e6,drive:(m,no)=>{
    if(no!==10)return
    if(held!==undefined)press(m,held,false)
    press(m,held=codes[turn++],true)
  }})
}
{
  // Fn-A pressed twice, each time for several passes, and A alone once.
  let n=0
  same('A chord acts once a press',`
10 ON CHANGE F GOSUB 100
20 F=KEY(2) AND KEY("A"):YIELD:P=P+1:IF P<60 THEN 20
30 PRINT "E";N:END
100 IF F THEN N=N+1:PRINT "FN-A";
110 RETURN`,'FN-AFN-AE 2',{drive:(m,no)=>{
    if(no!==20)return
    const t=n;n+=compiled?4:1
    if(t===20){press(m,2,true);press(m,36,true)}
    if(t===60){press(m,36,false);press(m,2,false)}
    if(t===88)press(m,36,true)
    if(t===120)press(m,36,false)
    if(t===152){press(m,36,true);press(m,2,true)}
    if(t===192){press(m,2,false);press(m,36,false)}
  }})
}
same('Two ordinary keys together','10 PRINT KEY("A");KEY("D");KEY(0)','-1 -1 0',{drive:m=>{press(m,36,true);press(m,39,true)}})
{
  // ? and > are the keys of / and . whatever Shift does.
  const pairs=[['/','?'],['.','>']],row=c=>getMatrixCombosForAscii(c.charCodeAt(0)).find(o=>o.modifier===undefined)
  for(const [plain,shifted] of pairs)for(const shift of [false,true]){
    const o=row(plain),up=pairs.flat().map(c=>(c===plain||c===shifted)?'-1':'0').join(' ')
    same('KEY of '+shifted+(shift?' with':' without')+' Shift','10 PRINT KEY("/");KEY("?");KEY(".");KEY(">");KEY(0)',up+(shift?' -1':' 0'),
      {drive:m=>{press(m,o.row*8+o.col,true);press(m,0,shift)}})
  }
}
same('YIELD after a colon, THEN and ELSE',`
10 ON CHANGE X GOSUB 100
20 X=1:YIELD:PRINT "A";
30 IF X=1 THEN X=2:YIELD ELSE PRINT "NO"
40 IF X=1 THEN PRINT "NO" ELSE YIELD
50 X=3
60 YIELD
70 IF X=3 THEN YIELD
80 GOSUB 200:YIELD:PRINT "E":END
100 PRINT "C";X;:RETURN
200 X=4:RETURN`,'C 1 AC 2 C 3 C 4 E')
same('KEY in expressions','10 K=5:K=K+1.5+KEY(9):PRINT K;NOT KEY(1);KEY(K+.5)+2','6.5 -1 2')
same('KEY of every kind of argument',`
10 DEF FNK(X)=KEY(X+1)+KEY(X):DIM B$(2),P%(2):A$="D":B$(1)="xd":P%(2)=39:X=39.7
20 PRINT KEY(A$);KEY(B$(1));KEY(MID$(B$(1),2));KEY(CHR$(68)+"A");KEY(P%(2));KEY(X);FNK(38);CHR$(66+KEY(A$));
30 IF KEY("A") OR NOT KEY(A$) THEN PRINT "NO" ELSE PRINT KEY(39)*2`,'-1 0 -1 -1 -1 -1 -1 A-2',{drive:m=>press(m,39,true)})
same('The names KEY, KEY$ and KEYS','10 KEY=2:KEY$="K":KEYS=3:PRINT KEY;KEY$','3 K')
{
  // CATCH: D held moves the ship in steps to its limit, one call for both
  // coordinates, and Q ends the game.
  const at=[];let pass=0
  same('CATCH',read('examples/CATCH.BAS','latin1').replaceAll('\r',''),/^.*THANKS FOR PLAYING\. SCORE \d+$/,{limit:1500e6,drive:(m,no)=>{
    if(no===755)at.push(pass)
    if(no!==560||!compiled&&m.read(m.cpu.cpu.h*256+m.cpu.cpu.l)!==0x81)return
    if(++pass===5)press(m,39,true)
    if(pass===40)press(m,39,false)
    if(pass===45)press(m,52,true)
  },after:()=>assert.deepEqual([compiled?at.length:at.length/2,at[0]],[19,0],'calls at '+at)})
}
same('KEY on a serial console','10 PRINT KEY("A")','0',{serial:true,drive:m=>press(m,36,true)})
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
console.log('Share '+share+' of '+shares+' passed')
}
