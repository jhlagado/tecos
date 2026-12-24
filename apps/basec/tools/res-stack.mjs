// The CPU stack of a running program: nested DEF FN calls, brackets and
// signs to the longest row, each with the deepest work of an operand at
// the bottom. Either the value or OUT OF MEMORY, and never a byte below
// the reserve that nested keeps.
// node tools/res-stack.mjs TECOS [OUT.json|- [operands|integer|rows|calls]]
import assert from 'node:assert/strict'
import {readFileSync as read,writeFileSync} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const only=process.argv[4],part=n=>!only||only===n
assert(!only||['operands','integer','rows','calls'].includes(only))
const com='build/packed.com',map='build/packed.json'
const s=JSON.parse(read(map)),on=at(com,map)
const size=s.BZSTKTOP-s.BZSTACK,spare=48
const r=(a,n)=>a.repeat(n)
const wrap=(a,n,x,z=')')=>r(a,n)+x+r(z,n)
// Run LINES. Return the output and the most stack the run used.
function run(what,lines){
  const {m}=boot({'BASE.COM':read(com),'P.BAS':Buffer.from(lines.join('\r')+'\x1a')})
  const until=l=>m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return on(m,l)},2e9,what+' '+l)
  m.type('BASE P\r');until('EDKEY')
  m.enqueueInput('\x12','matrix');until('RUNSTART')
  for(let a=s.BZSTACK;a<s.BZSTKTOP-2;a++)m.write(a,0xA5)
  const from=m.output.length
  // Stop at once if the stack passes the room kept for the deepest work.
  m.runUntil(()=>{if(m.pending?.length)m.pumpInput();assert.equal(m.read(s.BZSTACK+spare-1),0xA5,what+' passes the stack');return on(m,'GOEDIT')},2e9,what+' GOEDIT')
  let low=s.BZSTACK
  while(m.read(low)===0xA5)low++
  const used=s.BZSTKTOP-low
  assert(used<=size-spare,what+' used '+used+' of '+size)
  until('EDKEY')
  const out=m.text(from).replace(/\x1b\[[0-9;]*[A-Za-z]|\[Edit\]/g,'')
  return {out:out.trim().split(/\s*\r\n\s*/),used}
}
const report={size,reserve:s.EXFLOOR-s.BZSTACK,cases:{}}
// Each expression in a row of its own, with its error trapped.
function trapped(what,list){
  const lines=['1 DIM A(5),B(5,5):S$="ABCDEFGH":DEF FNA(X)=X*2+1']
  list.forEach((e,i)=>{
    const n=10*i+10
    lines.push(n+' ON ERROR GOTO '+(n+2),(n+1)+' PRINT '+e+':GOTO '+(n+10),(n+2)+' PRINT "E";ERR:RESUME '+(n+10))
  })
  const got=run(what,[...lines,(10*list.length+10)+' END'])
  assert.equal(got.out.length,list.length,what+' '+got.out.join('|'))
  got.out.forEach((o,i)=>assert(o==='E 7'||!/^E|\?/.test(o),what+' '+i+' '+o))
  report.cases[what]={used:got.used,passed:got.out.filter(o=>!/^E/.test(o)).length,refused:got.out.filter(o=>o==='E 7').length}
  return got
}
// The deepest work after the last check: an operator of every priority in
// turn, a power, a number to text, joined strings with a collection, a
// call of a function, subscripts and a poll of the keyboard.
const operands={
  priorities:'1 XOR 1 OR 1 AND 1=1+7 MOD 5\\1*2^.5',
  power:'2.5^3.5',sine:'SIN(2)',text:'LEN(STR$(1/3)+S$+STR$(2/3)+LEFT$(S$,3))',
  collect:'FRE(S$+S$)',fn:'FNA(FNA(2))',subscripts:'B(A(1),A(2))',key:'LEN(INKEY$)',
  value:'VAL("1.25E3"+S$)',hex:'LEN(HEX$(255)+STRING$(20,65))',random:'RND(1)'
}
if(part('operands'))for(const [name,x] of Object.entries(operands)){
  // Bracket depths on both sides of the last one that fits.
  const edge=Math.floor((s.BZSTKTOP-s.EXFLOOR-20)/6)
  trapped(name,[...Array(12)].map((_,i)=>wrap('(',edge-7+i,x)))
  assert(report.cases[name].passed&&report.cases[name].refused,name+' does not cross the limit')
}
// Subscripts inside one another on the integer path, which every statement
// here enters. First balanced, on both sides of the limit, then as many
// open brackets as the statement has room for. An address of POKE goes the
// general way, so its value is the one tested. A balanced one gives its
// value, 0, or OUT OF MEMORY. F% is what makes WAIT end at once.
const integer={
  'LET scalar':x=>'A='+x,'LET subscript':x=>'A('+x+')=1','LET element':x=>'A(1)='+x,
  'LET operand':x=>'A=1+'+x,'LET product':x=>'A=2*'+x,'IF':x=>'IF '+x+'=0 THEN 50','IF right':x=>'IF 0='+x+' THEN 50',
  'POKE':x=>'POKE V,'+x,'OUT port':x=>'OUT '+x+',0','OUT value':x=>'OUT 0,'+x,'WAIT port':x=>'WAIT '+x+',255,F%',
  'WAIT mask':x=>'WAIT 0,255-'+x+',F%','WAIT flip':x=>'WAIT 0,255,F%+'+x,'CALL':x=>'CALL R,A='+x
}
if(part('integer')){
  const first=['1 DEFINT A:DIM M%(9):V=VARPTR(M%(0)):POKE V,201:DEF CALL R=V:V=V+4:F%=255-INP(0)']
  let passed=0,refused=0,most=0
  for(const [name,row] of Object.entries(integer)){
    const depth=x=>Math.min(83,Math.floor((250-3-row('').length)/3))
    for(const n of [40,60,66,70,74,78,depth()].filter(n=>n<=depth())){
      const {out,used}=run(name+' '+n,[...first,'2 ON ERROR GOTO 60','3 '+row(wrap('A(',n,'1')),'50 PRINT "OK":END','60 PRINT "E";ERR'])
      assert.match(out.join(),/^(OK|E 7)$/,name+' '+n);out[0]==='OK'?passed++:refused++
      most=Math.max(most,used)
    }
    const n=Math.min(125,Math.floor((250-3-row('').length)/2))
    const {out,used}=run(name+' open',[...first,'2 ON ERROR GOTO 60','3 '+row(r('A(',n)),'50 PRINT "OK":END','60 PRINT "E";ERR'])
    assert.equal(out.join(),'E 7',name+' open')
    most=Math.max(most,used)
  }
  assert(passed&&refused)
  report.cases['integer path']={used:most,passed,refused}
  const {out}=run('as found',['1 DEFINT A','2 A='+r('A(',125)])
  assert.match(out.join(),/OUT OF MEMORY ERROR IN 2/)
}
// Every value slot in use, below the limit of the stack.
if(part('rows')){
  const {out}=run('slots',['1 DIM A(5,5)','2 PRINT '+wrap('1+(',30,'1'),'3 PRINT '+wrap('A(1,',30,'1'),'4 PRINT '+wrap('ABS(',40,'7')])
  assert.deepEqual(out.slice(0,3),['31','0','7'])
}
// Rows as long as the editor takes.
if(part('rows'))trapped('longest rows',[r('-',230)+'1',r('+',230)+'1',r('NOT',70)+' 1',r('(',110)+'1'+r(')',110),wrap('A(',70,'1'),r('-',60)+'1'])
// A chain of calls. Eight calls deep was the most before the check.
const chain=(n,x)=>[...Array(n)].map((_,i)=>`${i+1} DEF FN${String.fromCharCode(65+i)}(X)=`+(i?`FN${String.fromCharCode(64+i)}(X)`:x))
if(part('calls'))for(const [name,x] of Object.entries({plain:'X+1',power:'2.5^X',brackets:wrap('(',40,'X'),open:r('(',200)})){
  const depths=[]
  for(const n of [8,9,20,26]){
    const {out,used}=run('calls '+name,[...chain(n,x),`90 PRINT FN${String.fromCharCode(64+n)}(1)`])
    const refused=/OUT OF MEMORY/.test(out.join())
    depths.push([n,refused?'refused':out[0],used])
    if(name==='plain'&&n<=20)assert.equal(out[0],'2',n+' calls')
    if(name==='power'&&n<=9)assert.equal(out[0],'2.5',n+' calls')
    if(name==='brackets'&&n<=9)assert.equal(out[0],'1',n+' calls')
    if(name==='open')assert(refused,'open brackets '+out)
  }
  report.cases['calls '+name]=depths
}
// The error unwinds the calls: a later call works and X is as it was.
if(part('calls')){
  const {out}=run('trap',[...chain(26,wrap('(',40,'X')+'+1'),'90 X=5:ON ERROR GOTO 92','91 PRINT FNZ(1)','92 PRINT ERR:RESUME 93','93 ON ERROR GOTO 0:PRINT FNC(7);X'])
  assert.deepEqual(out.slice(0,2),['7','8  5'])
}
console.log(JSON.stringify(report))
if(process.argv[3]&&process.argv[3]!=='-')writeFileSync(process.argv[3],JSON.stringify(report,null,1)+'\n')
