// Every run-time error, reported and trapped, against the baseline
// editor: the same text, ERR and ERL.
// node tools/res-errors.mjs TECOS texts|full
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
import {codec} from './res-codec.mjs'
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
  // A document may be too large to run. Run says so and changes nothing.
  // The fullest one that runs comes back and saves. FREE bytes are left
  // below the names.
  const s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
  const edge=s.RUNFOOT-s.FOOT
  const e=await codec(process.argv[2],'build/packed.com','build/packed.json')
  const size=row=>{e.reset();return e.scan(row).length}
  // Rows that fill the document to FREE bytes, by the sizes the scanner
  // gives them. The longest come first, as each needs room to be scanned.
  function fill(head,free,names=0){
    const rows=[head],rem=(no,n)=>no+' REM '+'x'.repeat(n)
    let left=0xb600-s.FOOT-2-free-size(head)-names
    for(let no=2;left;no++){
      let n=234
      while(size(rem(no,n))>left||left-size(rem(no,n))>0&&left-size(rem(no,n))<10)if(--n<0)throw Error('cannot fill '+left)
      rows.push(rem(no,n));left-=size(rows.at(-1))
    }
    return rows
  }
  const texts={},files={}
  // Zeroing the cells passes their end by two bytes. A variable has a cell of
  // four bytes and a name of four. Run refuses a program whose cells do not
  // fit before it loads anything.
  const top=s.MATHTOP-s.FOOT+2,low=edge+2
  const runs=[['full',40,''],['one short',low-1,''],['just runs',low,''],
    ['maths one short',top-1,';SQR(4)'],['maths just runs',top,';SQR(4)'],
    ['cells one short',low+3,';A',4],['cells just runs',low+4,';A',4]]
  runs.forEach(([name,free,more,names],i)=>{
    texts[name]=fill('1 PRINT "HI"'+more,free,names)
    files['ROWS'+i+'.BAS']=Buffer.from(texts[name].join('\r')+'\x1a')
  })
  runs.forEach(([name,free,more],i)=>{
    const {m,disk}=boot({'BASE.COM':read('build/packed.com'),['ROWS'+i+'.BAS']:files['ROWS'+i+'.BAS']})
    const word=p=>m.read(p)+256*m.read(p+1)
    const wait=what=>{m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length&&on(m,'EDKEY')},400e6,name+' '+what)}
    m.type('BASE ROWS'+i+'\r');wait('open')
    assert.equal(word(s.MEMTOP)-word(s.CLIP),free,name+' free')
    const from=m.output.length
    m.enqueueInput('\x12','matrix');wait('run')
    if(/short|full/.test(name)){
      assert.match(m.text(from),/Out of memory/,name)
      assert.doesNotMatch(m.text(from),/HI/,name)
    }else assert.match(m.text(from),{'':/HI/,';A':/HI 0/,';SQR(4)':/HI 2/}[more],name)
    m.enqueueInput(' ','matrix');wait('edit')
    assert.equal(word(s.MEMTOP)-word(s.CLIP),free,name+' free after')
    m.enqueueInput('\x13COPY.BAS\r','matrix');wait('save')
    assert.equal(Buffer.from(disk.read('COPY.BAS')).toString().split('\x1a')[0],texts[name].join('\r\n'),name)
  })
  console.log('Run with little room passed')
}
