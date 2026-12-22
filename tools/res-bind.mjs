// Rebinding names after a type declaration changes.
// node tools/res-bind.mjs TECOS [COUNT [SEED]]
// Each case loads seeded rows, changes one DEF row as a commit would and
// binds the document as Run does. Every row must keep its text, each
// name must take the kind a fresh load of the same rows gives it, and the
// cursor and the top row must stay on their rows. Run clears a selection
// before it binds. Every
// fourth case has too little room for some growth: the text must still
// be whole, and the document must still ask to be bound. An edit after a
// refusal must fit wherever a sweep of unused names makes room for it.
// The last cases run the editor. They check that no selected row stays
// highlighted, and that a name keeps its case once its first row is gone.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {codec} from './res-codec.mjs'
import {boot,at} from './res-boot.mjs'

const [root,count='600',seed0='1']=process.argv.slice(2)
let seed=Number(seed0)*7919
const rnd=n=>(seed=(Math.imul(seed,1103515245)+12345)>>>0,(seed>>>8)%n)
const pick=a=>a[rnd(a.length)]
const names=['A','a','Ab','AB','aB','b1','B1','Co','S','s','tQ','Zz']
const name=()=>pick(names)+pick(['','','','','%','$'])
const defs=['DEFSTR A-Z','DEFINT A-Z','DEFSTR S','defint a-c','DEFSNG A-Z','DEFSTR B,S,Z','DEFINT T:DEFSTR A','REM none']
const piece=()=>pick([()=>name()+'='+name(),()=>'PRINT '+name()+';'+name(),()=>'IF '+name()+'='+name()+' THEN 10',
  ()=>'DIM '+name()+'('+rnd(20)+')',()=>'for '+name()+' = 1 to 9',()=>name()+'(1)="x"+'+name(),()=>'DEF FN'+pick(['A','b'])+'(X)=X+'+name(),
  ()=>'?'+name(),()=>pick(defs)])()
const e=await codec(root,'build/packed.com','build/packed.json'),{s,m,word,c}=e
const on=at('build/packed.com','build/packed.json')
const next=at=>at+(m[at]||2+m[at+1]*256+m[at+2])
const rows=()=>{const all=[];for(let at=s.TEXTBASE;at<word(s.TEXTEND);at=next(at))all.push(at);return all}
// The tokens of a row with each slot as its name and kind.
const meaning=at=>{
  const label=at+(m[at]?1:3)
  if(word(label)===65535)return 'raw'
  const key={}
  for(let p=word(s.MEMTOP);p<word(s.WIN);p+=4){
    const kind=m[p+2]&7,page=kind===2?'s':'n'
    key[page+m[p+3]]=String.fromCharCode(m[p],m[p+1])+kind
  }
  let out=''
  for(let p=label+2;m[p];){
    const from=p
    if(m[p]<8)out+='<'+key[(m[p]===3?'s':'n')+m[p+1]]+'>'
    e.call(s.TOKSKIP,p)
    p=c.h*256+c.l
    if(m[from]>7)out+=m.toString('hex',from,p)+'.'
  }
  return out
}
const load=texts=>{
  e.reset()
  for(const t of texts){assert(e.scan(t),'full');e.keep()}
}
// The least gap that takes this row when it brings no new name.
const extra='7 PRINT 1'
let least=0
for(let gap=1;!least;gap++){
  e.reset()
  m.writeUInt16LE(s.TEXTBASE+2+gap,s.CLIP)
  e.call(s.PKINIT)
  if(e.scan(extra))least=gap
}
// Stage and append the row as a commit does, from a stub.
// It polls for a key, so the BDOS at the TPA top answers that none waits.
const stub=0xf010
m.set([0xc3,0,0xb6],5)
m.set([0xaf,0xc9],0xb600)
const append=()=>{
  m.set([0xcd,s.PSTAGE&255,s.PSTAGE>>8,0xcd,s.PAPPEND&255,s.PAPPEND>>8,0xc9],stub)
  m.write(extra+'\r',s.PKLINE,'latin1')
  let failed=false
  e.hook=pc=>{if(pc===s.EDERROR)throw 'refused'}
  try{e.call(stub)}catch(x){if(x!=='refused')throw x;failed=true}
  e.hook=null
  return !failed
}
// Leave GAP bytes between the text and the names.
const squeeze=gap=>{
  const low=word(s.TEXTEND)+2+gap,size=word(s.WIN)-word(s.MEMTOP)
  m.copyWithin(low,word(s.MEMTOP),word(s.WIN))
  m.writeUInt16LE(low,s.MEMTOP);m.writeUInt16LE(low+size,s.WIN);m.writeUInt16LE(low+size,s.CLIP)
}
let moved=0,refused=0,bound=0,reclaimed=0
for(let n=0;n<Number(count);n++){
  const texts=Array.from({length:3+rnd(24)},(_,i)=>(i+1)*10+' '+Array.from({length:1+rnd(4)},piece).join(pick([':',' : '])))
  const at=rnd(3)?0:rnd(texts.length)
  texts[at]=(at+1)*10+' '+pick(defs)
  load(texts)
  // Commit the new declaration over the old.
  const now=(at+1)*10+' '+pick(defs)
  assert(e.scan(now))
  const record=Buffer.from(m.subarray(word(s.PKSTART),word(s.PKTAIL)))
  const from=rows()[at],end=word(s.TEXTEND)
  const tail=Buffer.from(m.subarray(next(from),end))
  m.set(record,from);m.set(tail,from+record.length)
  const last=from+record.length+tail.length
  m.writeUInt16LE(last,s.TEXTEND);m.writeUInt16LE(0,last)
  texts[at]=now
  m[s.REBIND]=m[s.PKTYPES]=1
  m[s.UNSWEPT]=1
  const before=rows(),places=[s.CURSOR,s.PKTOP].map(p=>[p,rnd(before.length)])
  for(const [p,i] of places)m.writeUInt16LE(before[i],p)
  e.call(s.PKSWEEP)
  // Leave little above the text in some cases by moving the names down.
  if(n%4===3){
    const longest=Math.max(...texts.map(t=>t.length))
    const low=word(s.TEXTEND)+2+longest+8+rnd(120),size=word(s.WIN)-word(s.MEMTOP)
    if(low<word(s.MEMTOP)){
      m.copyWithin(low,word(s.MEMTOP),word(s.WIN))
      m.writeUInt16LE(low,s.MEMTOP);m.writeUInt16LE(low+size,s.WIN);m.writeUInt16LE(low+size,s.CLIP)
      m.fill(0xa5,low+size,low+size+64)
    }
  }
  let failed=false
  e.hook=pc=>{if(pc===s.EDERROR)throw 'refused'}
  try{e.call(s.PBIND)}catch(x){if(x!=='refused')throw x;failed=true}
  e.hook=null
  const after=rows()
  assert.equal(after.length,texts.length)
  assert.equal(after.length?next(after.at(-1)):0,word(s.TEXTEND))
  texts.forEach((t,i)=>assert.equal(e.expand(after[i]),t,'case '+n+' row '+i))
  for(const [p,i] of places)assert.equal(word(p),after[i],'case '+n+' pointer '+p.toString(16))
  if(n%4===3){const w=word(s.WIN);assert(m.subarray(w,w+64).every(b=>b===0xa5||w>0xb000),'names')}
  if(failed){
    refused++
    assert(m[s.REBIND]&&m[s.PKTYPES],'a refused bind forgets')
    const kept=Buffer.from(m),slots=m[s.NSLOTS]
    e.call(s.PKSWEEP)
    const dead=slots-m[s.NSLOTS]
    kept.copy(m)
    if(dead&&reclaimed<40){
      squeeze(least-1)
      assert(append(),'case '+n+': '+dead+' unused names, no room to edit')
      kept.copy(m)
      reclaimed++
    }
    continue
  }
  bound++
  assert.equal(m[s.REBIND],0)
  if(before.some((a,i)=>a!==after[i]))moved++
  const got=after.map(meaning)
  load(texts)
  assert.deepEqual(got,rows().map(meaning),'case '+n)
  assert.equal(m[s.PKTYPES],texts.some(t=>/\bdef(str|int|sng)/i.test(t))?1:0)
}
assert(moved&&refused&&reclaimed,'moved '+moved+' refused '+refused+' reclaimed '+reclaimed)

// A name keeps the case of its first use after that row is gone, and
// takes the case of the next use once no row names it.
for(const [first,second] of [['ab','AB'],['Ab$','aB$'],['cd(1)','CD(1)']]){
  const key=()=>Array.from({length:m[s.NSLOTS]},(_,i)=>m[word(s.WIN)-4*i-2]&32)
  e.reset()
  assert(e.scan('10 '+first+'=1'))
  const at=e.keep(),end=word(s.TEXTEND)
  assert(e.scan('20 '+second+'='+second+':'+first+'='+second))
  e.keep()
  const stored=key()
  // Delete the first row.
  const last=word(s.TEXTEND)
  m.copyWithin(at,end,last+2)
  m.writeUInt16LE(last-(end-at),s.TEXTEND)
  e.call(s.PKSWEEP)
  assert.deepEqual(key(),stored,'case of '+first)
  assert.equal(e.expand(at),'20 '+second+'='+second+':'+first+'='+second)
  m.writeUInt16LE(at,s.TEXTEND);m.writeUInt16LE(0,at)
  e.call(s.PKSWEEP)
  assert.equal(m[s.NSLOTS],0)
  assert(e.scan('30 '+second+'=1'))
  assert.equal(e.expand(e.keep()),'30 '+second+'=1')
  assert.deepEqual(key(),[second.charCodeAt(0)&32])
}

// Run with rows selected in a document that must be bound again, up to a
// missing label or out of memory. Reverse video is bit 7 of a cell, and
// the cursor shows as one such cell.
for(const [label,message] of [['label',/Missing label/],['memory',/Out of memory/]]){
  const text=['10 DEFINT A-C','20 AB=1','30 GOTO 99','40 X=2','50 PRINT X','60 END']
  const {m}=boot({'BASE.COM':readFileSync('build/packed.com'),'SEL.BAS':Buffer.from(text.join('\r\n')+'\x1a')})
  const word=p=>m.read(p)+256*m.read(p+1),put=(p,v)=>{m.write(p,v&255);m.write(p+1,v>>8)}
  // Run for a time with the queued keys delivered, then to the key wait.
  const idle=(what,time=5e6)=>{
    for(const from=m.cycles;m.pending?.length||m.cycles<from+time||!on(m,'EDKEY');m.step()){
      if(m.cycles>from+time+60e6)throw Error('no '+what)
      m.pumpInput()
    }
  }
  const press=k=>{m.enqueueInput(k,'matrix');idle(JSON.stringify(k))}
  const reversed=()=>{let n=0;for(let y=0;y<24;y++)for(let x=0;x<m.tmsLayout().cols;x++)n+=m.cell(y,x)>>7;return n}
  m.type('BASE SEL\r')
  idle('editor',20e6)
  for(const k of ['\x1b[B','\x1b[B','\x1b[B','\x1b[F',':','\x1b[1;2B','\x1b[1;2B'])m.type(k),idle(k)
  assert(reversed()>6,'nothing selected')
  if(label==='memory'){
    m.enqueueInput('\x12','matrix')
    for(;!on(m,'PBIND');m.step())m.pumpInput()
    const low=word(s.TEXTEND)+10,size=word(s.WIN)-word(s.MEMTOP),names=Array.from({length:size},(_,i)=>m.read(word(s.MEMTOP)+i))
    names.forEach((b,i)=>m.write(low+i,b))
    put(s.MEMTOP,low);put(s.WIN,low+size);put(s.CLIP,low+size)
  }else m.enqueueInput('\x12','matrix')
  const from=m.output.length
  idle('message')
  assert.match(m.text(from),message)
  press(' ')
  assert.equal(word(s.ANCHOR),0,label+': still selected')
  assert(reversed()<=1,label+': '+reversed()+' cells still highlighted')
}
console.log(`${bound} documents bound, ${moved} with rows that changed length, ${refused} refused for room, ${reclaimed} edited after it`)
