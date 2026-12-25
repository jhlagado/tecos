// Text left over after a statement and statements that cannot start as they
// are written, in build/packed.com or compiled by build/BASEC.COM. Both must
// report the same error. The compiler finds it before anything runs, so what
// the interpreter has printed by then is not compared.
// node tools/res-leftover.mjs TECOS [SHARE/SHARES] [compiled]
import assert from 'node:assert/strict'
import {run} from './res-watch.mjs'
const [share,shares]=(process.argv[3]??'0/1').split('/').map(Number),failed=[]
const cases=[
  // All of one row's statements give SYNTAX in it.
  ...['GOSUB 100 X','GOSUB 100X','GOSUB 100 PRINT 1','GOSUB 100"A:B"','GOSUB 100 REM','GOSUB 100,200','GOSUB 100 END','GOSUB 100 YIELD',
    'IF 1 THEN GOSUB 100 X ELSE PRINT 3','ON 1 GOSUB 100 X','FNA=1','FNA(1)=1','A','A+1','A=1 2 B','A=1 B=2','A=1)','A%=1 X','A$="X" "Y"',
    'A$(1)="A" 2','LET A','X:Y','DIM A','DIM A(1),B','DIM A(1) X','FOR I=1 TO 2 X','FOR I$=1 TO 2','CLS X','CLOSE 1 X','POKE 1,2,3',
    'SWAP A,B,C','PRINT 1 GOTO 100','PRINT 1 PRINT 2','PRINT 5 THEN','PRINT 1 #','PRINT [1]','A=PRINT','TAB(5)','"X"','@','(A)=1','TO 5',
    'THEN','USR(1)','ERROR 5','LINE','IF 1 THEN A','NEXT I$','FOR I=1 TO 2:NEXT I$','DEF FNA(X)=X+1 JUNK:PRINT FNA(1)','DEF FNA(X)=X):A=FNA(1)','DEF FNA(X)=1 PRINT:A=FNA(1)'].map(t=>[t,2]),
  ['DEF FNA(X)="A" J:PRINT FNA(1)',13],
  // Commands and a function that BASIC has and Tecos has no use for.
  ...['RUN','LOAD','SAVE','LIST','NEW','CONT','A=USR(1)','PRINT USR(0)','PRINT 1 USR(1)','PRINT "A"USR(1)'].map(t=>[t,0]),
  // These are whole.
  ['GOSUB 100:PRINT 2','S 2'],['GOSUB 100 : PRINT 2','S 2'],['IF 1 THEN GOSUB 100 ELSE PRINT 3','S'],['IF 0 THEN GOSUB 100 ELSE PRINT 3','3'],
  [':::PRINT 4','4'],['PRINT 1::PRINT 2:','1 2'],['ON 1 GOSUB 100,100:PRINT 2','S 2'],['DIM A(2),B$(1):A(2)=5:PRINT A(2)','5'],['PRINT 1 NOT 1;"A"NOT 0','1 -2 A-1'],['IF 1 THEN DEF FNA(X)=X+1 ELSE PRINT 9','' ],['DEF FNA(X)=X+1:PRINT FNA(1)','2'],['PRINT 1 2;"A""B"','12 AB'],
].filter((_,i)=>i%shares===share)
for(const [text,want] of cases)try{
  const r=run('10 '+text+'\n50 END\n100 PRINT "S";:RETURN\n200 RETURN',{limit:100e6})
  if(want===2||want===13)assert.deepEqual([r.code,r.line],[want,10])
  // The interpreter's code for it is 0, and 253 for a run that ends.
  else if(want===0&&process.argv[4]!=='compiled')assert.deepEqual([r.code,r.line],[0,10])
  else if(want===0)assert.match(r.text,/\?NOT IMPLEMENTED ERROR IN 10/)
  else{
    // The interpreter's text ends before its error, so ask for the code too.
    if(process.argv[4]!=='compiled')assert.equal(r.code,253)
    assert.equal(r.text,want)
  }
  console.log(text+' passed')
}catch(x){failed.push(text);console.log('FAIL '+text+': '+x.message.slice(0,300))}
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
if(share===0&&process.argv[4]==='compiled')for(const row of ['PRINT 1','64000 PRINT 1'])assert.match(run(row+'\n').text,/Bad line number/)
console.log('Share '+share+' of '+shares+' passed')
