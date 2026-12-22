// Every run-time error, reported and trapped, against the baseline
// editor: the same text, ERR and ERL.
// node tools/res-errors.mjs TECOS texts|full
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot} from './res-boot.mjs'
const part=process.argv[3]
assert(['texts','full'].includes(part),'texts or full')
const cases={
  1:'NEXT',2:'A=)',3:'RETURN',4:'READ A',5:'A=SQR(-1)',6:'A=1E38*1E9',7:'DIM A(9000)',
  9:'DIM A(3):A(4)=1',10:'DIM A(3):DIM A(3)',11:'A=1/0',13:'A$=1',
  15:'A$=STRING$(200,"A"):A$=A$+A$',18:'A=FNA(1)',52:'PRINT#3,1',
  data:'READ A',subs:'GOSUB 100',swap:'SWAP A,B',call:'CALL ZZ',type:'A=ASC("")',
  within:'DEF FNB(X)=X/0:A=FNB(2)',overflow:'A%=40000',power:'A=(-2)^0.5',chr:'A$=CHR$(256)'
}
const sources=[]
for(const [name,body] of Object.entries(cases)) {
  const tail={subs:'\r100 NEXT',data:'\r100 DATA X'}[name]??''
  sources.push([name,'10 PRINT "GO"\r20 '+body+'\r30 END'+tail])
  sources.push([name+' trapped','10 ON ERROR GOTO 40\r20 '+body+'\r30 PRINT "MISSED":END\r40 PRINT ERR;ERL:END'+tail])
}
// A trap inside a loop and a function, resumed by line.
sources.push(['resume','10 ON ERROR GOTO 60\r20 DEF FNA(X)=1/X\r30 FOR I%=2 TO 0 STEP -1:PRINT FNA(I%);:NEXT\r40 PRINT "MISSED"\r50 PRINT I%;X;:NEXT\r60 PRINT ERR;ERL:ON ERROR GOTO 0:RESUME 50'])
const files=Object.fromEntries(sources.map(([,text],i)=>['E'+i+'.BAS',Buffer.from(text+'\x1a')]))
function session(com,map) {
  const s=JSON.parse(read(map)),{m}=boot({'BASE.COM':read(com),...files})
  m.type('BASE\r')
  m.runUntil(()=>m.pc===s.EDKEY,250e6,'start')
  return i=>{
    const mark=m.output.length
    m.type('\x0fE'+i+'.BAS\r')
    m.runUntil(()=>m.pc!==s.EDKEY,5e6,i+' open key')
    m.runUntil(()=>m.pc===s.EDKEY&&!m.pending?.length&&/E\d+\.BAS.*E\d+\.BAS/s.test(m.text(mark)),250e6,i+' open')
    const from=m.output.length
    m.type('\x12')
    m.expect(/\[Edit\]$/,{from,maxCycles:200e6})
    const out=m.text(from).split('\x1b[2J\x1b[H').at(-1).replace(/\s*\[Edit\]$/,'')
    m.runUntil(()=>m.pc===s.EDKEY,50e6,i+' pause')
    m.type(' ')
    m.runUntil(()=>m.pc!==s.EDKEY,5e6,i+' key')
    m.runUntil(()=>m.pc===s.EDKEY,50e6,i+' edit')
    const row=m.read(s.CURSOR)+256*m.read(s.CURSOR+1)-s.TEXTBASE
    return {out,first:row===0}
  }
}
if(part==='texts') {
  const old=session('build/BASE.COM','build/symbols.json'),now=session('build/packed.com','build/packed.json')
  const seen=new Set()
  sources.forEach(([name],i)=>{
    const a=old(i),b=now(i)
    assert.deepEqual(b,a,name)
    if(process.env.SHOW)console.log(name,JSON.stringify(a.out))
    if(!name.includes(' '))seen.add(a.out)
  })
  console.log('Errors passed',sources.length,'with',seen.size,'texts')
} else {
  // Run parks 57 bytes below the names. A document with room for them
  // runs, and one byte less reports in the editor and changes nothing.
  const s=JSON.parse(read('build/packed.json')),room=0xb600-s.TEXTBASE
  const long=Array.from({length:Math.floor((room-400)/240)},(_,i)=>i+2+' REM '+'x'.repeat(234))
  function fill(trim) {
    // Short rows last, as each row needs room to be scanned.
    const rows=['1 PRINT "HI"',long[0].slice(0,long[0].length-trim),...long.slice(1)]
    for(let n=900;n<900+(room-15-240*long.length-26)/26;n++)rows.push(n+' REM '+'y'.repeat(20))
    const {m,disk}=boot({'BASE.COM':read('build/packed.com'),'FILL.BAS':Buffer.from(rows.join('\r')+'\x1a')})
    const word=p=>m.read(p)+256*m.read(p+1)
    m.type('BASE FILL\r')
    m.runUntil(()=>m.pc===s.EDKEY,250e6,'fill open')
    return {m,disk,word,rows,spare:word(s.MEMTOP)-word(s.TEXTEND)-2}
  }
  const base=fill(30).spare-30
  for(const [spare,want] of [[57,/HI/],[56,/Out of memory/]]) {
    const {m,disk,word,rows,spare:left}=fill(spare-base)
    assert.equal(left,spare)
    const from=m.output.length
    m.type('\x12')
    m.expect(want,{from,maxCycles:200e6})
    m.runUntil(()=>m.pc===s.EDKEY,50e6,'fill pause')
    m.type(' ')
    m.runUntil(()=>m.pc!==s.EDKEY,5e6,'fill key')
    m.runUntil(()=>m.pc===s.EDKEY,50e6,'fill edit')
    assert.equal(word(s.MEMTOP),word(s.CLIP))
    m.type('\x13COPY.BAS\r')
    m.runUntil(()=>m.pc!==s.EDKEY,5e6,'fill save')
    m.runUntil(()=>disk.list().some(f=>f.name==='COPY.BAS')&&m.pc===s.EDKEY,250e6,'fill saved')
    assert.equal(Buffer.from(disk.read('COPY.BAS')).toString().split('\x1a')[0],rows.join('\r\n'))
  }
  console.log('Run with little room passed')
}
