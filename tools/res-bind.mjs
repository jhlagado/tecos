// Rebinding names after a type declaration changes.
// node tools/res-bind.mjs TECOS [COUNT [SEED]]
// Each case loads seeded rows, changes one DEF row as a commit would and
// binds the document as Run does. Every row must keep its text, each
// name must take the kind a fresh load of the same rows gives it, and the
// cursor, the top row and the selection must stay on their rows. Every
// fourth case has too little room for some growth: the text must still
// be whole, and the document must still ask to be bound.
import assert from 'node:assert/strict'
import {codec} from './res-codec.mjs'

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
const load=(texts,ceiling)=>{
  e.reset(ceiling)
  for(const t of texts){assert(e.scan(t),'full');e.keep()}
}
let moved=0,refused=0,bound=0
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
  const before=rows(),places=[s.CURSOR,s.PKTOP,s.ANCHOR].map(p=>[p,rnd(before.length)])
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
assert(moved&&refused,'moved '+moved+' refused '+refused)
console.log(`${bound} documents bound, ${moved} with rows that changed length, ${refused} refused for room`)
