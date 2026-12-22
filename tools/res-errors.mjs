// Every run-time error, reported and trapped, against the baseline
// editor: the same text, ERR and ERL.
// node tools/res-errors.mjs TECOS texts|full
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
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
const word=(m,p)=>m.read(p)+256*m.read(p+1)
function session(com,map) {
  const s=JSON.parse(read(map)),on=at(com,map),{m}=boot({'BASE.COM':read(com),...files})
  m.type('BASE\r')
  m.runUntil(()=>on(m,'EDKEY'),250e6,'start')
  return i=>{
    const mark=m.output.length
    m.type('\x0fE'+i+'.BAS\r')
    m.runUntil(()=>!on(m,'EDKEY'),5e6,i+' open key')
    m.runUntil(()=>on(m,'EDKEY')&&!m.pending?.length&&/E\d+\.BAS.*E\d+\.BAS/s.test(m.text(mark)),250e6,i+' open')
    const from=m.output.length
    m.type('\x12')
    m.expect(/\[Edit\]$/,{from,maxCycles:200e6})
    const out=m.text(from).split('\x1b[2J\x1b[H').at(-1).replace(/\s*\[Edit\]$/,'')
    m.runUntil(()=>on(m,'EDKEY'),50e6,i+' pause')
    m.type(' ')
    m.runUntil(()=>!on(m,'EDKEY'),5e6,i+' key')
    m.runUntil(()=>on(m,'EDKEY'),50e6,i+' edit')
    const row=word(m,s.CURSOR)-(s.TEXTBASE??word(m,s.WIN))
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
  // Run needs no room beyond the program's own. The fullest document that
  // loads runs, comes back and saves.
  const s=JSON.parse(read('build/packed.json')),room=0xb600-s.FOOT,on=at('build/packed.com','build/packed.json')
  const long=Array.from({length:Math.floor((room-400)/240)},(_,i)=>i+2+' REM '+'x'.repeat(234))
  function fill(fewer) {
    // Short rows last, as each row needs room to be scanned.
    const rows=['1 PRINT "HI"',...long]
    for(let n=900;n<900+Math.floor((room-15-240*long.length)/26)-fewer;n++)rows.push(n+' REM '+'y'.repeat(20))
    const {m,disk}=boot({'BASE.COM':read('build/packed.com'),'FILL.BAS':Buffer.from(rows.join('\r')+'\x1a')})
    const word=p=>m.read(p)+256*m.read(p+1)
    m.type('BASE FILL\r')
    m.runUntil(()=>on(m,'EDKEY'),250e6,'fill open')
    return {m,disk,word,rows,spare:word(s.MEMTOP)-word(s.CLIP)}
  }
  {
    let fewer=0,doc
    while((doc=fill(fewer)).spare>room-20)assert(++fewer<4,'nothing opens')
    const {m,disk,word,rows,spare}=doc
    assert(spare<57,'room left: '+spare)
    const from=m.output.length
    m.type('\x12')
    m.expect(/HI/,{from,maxCycles:200e6})
    m.runUntil(()=>on(m,'EDKEY'),50e6,'fill pause')
    m.type(' ')
    m.runUntil(()=>!on(m,'EDKEY'),5e6,'fill key')
    m.runUntil(()=>on(m,'EDKEY'),50e6,'fill edit')
    assert.equal(word(s.CLIP),s.FOOT)
    m.type('\x13COPY.BAS\r')
    m.runUntil(()=>!on(m,'EDKEY'),5e6,'fill save')
    m.runUntil(()=>disk.list().some(f=>f.name==='COPY.BAS')&&on(m,'EDKEY'),250e6,'fill saved')
    assert.equal(Buffer.from(disk.read('COPY.BAS')).toString().split('\x1a')[0],rows.join('\r\n'))
  }
  console.log('Run with little room passed')
}
