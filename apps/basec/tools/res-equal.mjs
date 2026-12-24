// The scanner's tokens and the expander's text, compared byte for byte
// with the build at a21667b. The spelling script after the tokens is
// left out, because its rules have changed since. It is checked by the
// text it gives, which must be the old build's, byte for byte.
// node tools/res-equal.mjs TECOS                compare with the fixture
// node tools/res-equal.mjs TECOS OLD.com OLD.json [--write]
// The second form compares with another build directly. --write records
// that build's results as test/tokens/codec.json, and is refused unless
// OLD.com is the build of commit a21667b, by its SHA-256. Every row of
// the four listings, rows built to be awkward, seeded random rows, rows
// staged into too little memory and a dictionary of 250 names and more
// are scanned and expanded. For each the tokens, the text, the end of the
// text, the names and the type table must match, and nothing past the
// expander's buffers may change. A row must fit wherever it fitted in the
// old build. Three workers share the rows.
// The fixture differs from that build in 34 results. The name after FN is
// now whole, so it takes no keyword from inside it. It shortens to two
// characters and later names move.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {readFileSync,writeFileSync} from 'node:fs'
import {codec} from './res-codec.mjs'
import {listing} from './res-boot.mjs'
import {Worker,isMainThread,parentPort,workerData} from 'node:worker_threads'

const args=isMainThread?process.argv.slice(2):workerData.args,write=args.includes('--write')
const [root,oldCom,oldMap]=args.filter(a=>!a.startsWith('--'))
const FIXTURE='test/tokens/codec.json'
const OLD='f5a59aac1c2acb0ea1c1b7248bd5add085b16b1242294835cef5c7df0346ccd7'
if(write){
  assert(oldCom,'--write needs the build of a21667b and its map')
  assert.equal(createHash('sha256').update(readFileSync(oldCom)).digest('hex'),OLD,oldCom+' is not the build of a21667b')
}
// The spellings come from the scanner's own list.
const KEYS=[...readFileSync('src/base/keywords.inc','latin1').split('KEYWORDS:')[0].matchAll(/^KWL_(\w):|^ +DB +\$\w\w,(.*)$/gm)]
  .reduce((all,[,letter,tail])=>{
    if(letter)all.at=letter
    else all.push(all.at+tail.replace(/"([^"]*)"|\$(\w\w)|,/g,(_,text,end)=>text??(end?String.fromCharCode(parseInt(end,16)&127):'')))
    return all
  },[])
assert.equal(KEYS.length,87)
const fill=(head,unit)=>{let t=head;while(t.length+unit.length<=255)t+=unit;return t}
const mixed=t=>[...t].map((c,i)=>i&1?c.toLowerCase():c).join('')

const awkward=[
  // Each keyword alone, in both cases, next to names and digits.
  ...KEYS.flatMap(k=>[`10 ${k}`,`10 ${mixed(k)} 5`,`10 A${k}B`,`10 X1${k.toLowerCase()}9`,`10 ${k}(A)`,
    `10 PRINT "${k}":Q$="${mixed(k)}"`,`10 DATA ${k},"${k}:"`,`10 REM ${k}`,`10 ${k.slice(0,-1)}`,`10 ${k[0]} ${k.slice(1)}`]),
  // Full rows and one short of it.
  ...['?','PRINT','?:','A','AB ','+','1','9 ','X1=','(',':','"','""','"A"','^','A$','ab%,','RANDOMIZE','restore','.5 ',
    ' ','\t','1,2,','GOTO 1:','GOSUB63999:',"'",'{|}~','&H7F:','IF A THEN PRINT ABS(B):','NEXT'].flatMap(u=>[
    fill('1 ',u),fill('1 ',u).slice(0,254),fill('1 REM ',u),fill('1 DATA ',u),fill('1 PRINT "',u),fill('63999',u),fill('0\t',mixed(u))]),
  ...[0,1,8,9,30,31,32,33,62,63,64,65,250].flatMap(n=>['1 REM'+'q'.repeat(n),'1rem '+'Q'.repeat(n),'1 A="'+'x'.repeat(n)+'"','1 '+'?'.repeat(n&127)+' '+'"y"'.repeat(n>>2)]),
  // Names that shorten, touch keywords and take each kind.
  '10 ALPHA=BETA:ALP$="x":ALQ%=3:ALR(1)=2:ALS$(2)="y":ALT%(3)=4','10 AB12ANDCD34','10 PRINT AF1ORCD2:PRINT AF ORCD',
  '10 ab 12 cd 34 = ef 56','10 LETTER=TOTAL:FORT=1TOPS','10 A1TO2=B9 9:C 1 $="Z"','10 SCORE=SCORE+1:SC=SC1','10 XTHEN YELSEZ',
  '10 IFA=BTHEN20ELSE30','10 ONKGOTO10,20,30:ON K GOSUB 40 , 50','10 FORI=ATOBSTEPC:NEXTI','10 GOTO 10:GO TO 20:GO SUB 30',
  '10 DEFFNA(X)=X*X:PRINTFNA(3)','10 DEF FN LONGNAME ( X ) = X + 1','10 CALL VPOKE,HL=16384,A=B:C=D','10 CALL thing,BC=1,DE=2,HL=3,B=4,C=5,D=6,E=7,H=8,L=9',
  '10 DEFINTA-Z','20 DEFSTRS:S="x":T=S','30 DEFSNG A-C,X','40 DEF INT Q','50 DEFDBL A','10 DEFINT','10 DEF',
  // Numbers.
  ...['0','9','10','99','100','255','256','999','1000','32767','32768','63999','64000','65535','65536','99999','1.5','.5','1E5','1E+5','1e-5','1.2.3','&HFF','&HFFFF','&h8000','&H12345','& H1','&','00012','1 2 3','1E','12ELSE','3.04E-3']
    .flatMap(n=>[`10 A=${n}`,`10 GOTO ${n}`,`10 IF A THEN ${n} ELSE ${n}`,`10 PRINT ${n};${n},${n}`,`${n} PRINT`]),
  '10 ON ERROR GOTO 0','10 ON ERR GOTO 0:RESUME 0','10 RESTORE 100:RUN 200','10 A=B<>C:D=E<=F:G=H>=I:J=K=<L','10 -1+-1*-1/-1^-1',
  // Spacing.
  '  10   PRINT\t\tA  ;  B  ','10PRINT','\t10\tPRINT','10 PRINT ','10','10 ','','   ','0 A','00 A','000010 A=1','1 0 PRINT','10 P R I N T A',
  // Rows stored raw.
  'hello','PRINT 1','10 PRINT "open','10 DATA "open','10 GOTO','10 GOTO A','10 A=\x7f','70000 A','x'.repeat(255),'10 PRINT "'+'z'.repeat(245),'-5 A'
].map(t=>t.slice(0,255)).filter(t=>!/[^\t\x20-\x7e]/.test(t)||t.includes('\x7f'))

// Seeded rows made of keywords, names, numbers, text and spacing.
let seed=0x5e5e
const rnd=n=>(seed=(Math.imul(seed,1103515245)+12345)>>>0,(seed>>>8)%n)
const pick=a=>a[rnd(a.length)]
const piece=[()=>pick(KEYS),()=>mixed(pick(KEYS)),()=>pick(['A','B1','ZZ','COUNT','x','name','Q9'])+pick(['','','$','%','(','(1)','$(2)']),
  ()=>String(rnd(pick([10,300,70000]))),()=>pick([...'+-*/^=<>()[],;:?!#@&.\'_`~']),()=>'"'+pick(['','a','IF A THEN','x:y','  '])+'"',
  ()=>' '.repeat(1+rnd(3)),()=>pick(['\t',':',' ',',','=']),()=>pick(['GOTO ','THEN ','GOSUB '])+rnd(65000)]
function random(){
  let t=rnd(20)?String(rnd(64000)):''
  if(rnd(5))t+=' '
  const n=pick([1,3,8,20,60])
  for(let i=0;i<n;i++)t+=pick(piece)()+(rnd(3)?'':' ')
  return t.slice(0,pick([255,255,255,100,40]))
}
const randoms=Array.from({length:12},()=>Array.from({length:150},random))

const docs={}
for(const n of ['TIMES','LIFE','BOUNCE','CAVERNS'])docs[n]=listing(n)
docs.awkward=awkward
randoms.forEach((r,i)=>docs['random'+i]=r)
// Rows staged in too little memory fail at the same gap.
const tight=['10 DEF FNA(X)=X+1','20 '+'.:'.repeat(100),'30 '+'pRiNt 1:'.repeat(25),'40 A  =  B1$  :  C%','50 AB12ANDCD34 = 5  ','60 '+'?'.repeat(120),
  '70 REM '+'q'.repeat(60),'80 PRINT "abc" , 1.5','90 '+'a1=1:'.repeat(50)]

// The sections WANTED, for one build.
async function results(com,map,wanted){
  const e=await codec(root,com,map),{s,m,word,c}=e,out={},cycles={}
  let kept=0
  const guard=()=>m.fill(0x5a,s.PKTOP,s.PKTOP+26)
  const check=what=>assert(m.subarray(s.PKTOP,s.PKTOP+26).every(b=>b===0x5a),'past the buffers: '+what)
  // Bit 5 of a kind is the case a name is written in.
  const names=()=>[Buffer.from(m.subarray(word(s.MEMTOP),word(s.WIN))).map((b,i)=>i%4===2?b&7:b).toString('hex'),m[s.NNUM],m[s.NSTR],m.toString('hex',s.DEFTAB,s.DEFTAB+26),m[s.PKTYPES]].join()
  // A record without its header or script, or a raw row whole.
  const tokens=at=>{
    const label=at+(m[at]?1:3)
    if(word(label)===65535)return 'raw '+m.toString('hex',label,at+(m[at]||2+m[at+1]*256+m[at+2]))
    e.call(s.PKPRINT,label)
    return m.toString('hex',label,c.h*256+c.l)
  }
  const document=()=>{
    const all=[]
    for(const at of e.doc.rows())all.push(tokens(at))
    return all
  }
  const row=t=>{
    guard()
    const record=e.scan(t)
    cycles.scan+=e.cycles
    if(!record)return 'full'
    const at=word(s.PKSTART),end=word(s.PKTAIL)
    const text=e.expand(at)
    cycles.expand+=e.cycles
    // A row whose scan dropped no letter gives back its own text.
    if(s.RESPELT&&!m[s.RESPELT+1]){assert.equal(text,t,'respelling not flagged');kept++}
    check(t)
    assert.equal(c.h*256+c.l,end,'expander returns the next row')
    assert.equal(c.d*256+c.e-s.PKLINE,text.length,'expander returns the end of the text')
    assert(m.subarray(at,end).equals(record),'record unchanged by expansion')
    return tokens(at)+' '+JSON.stringify(text)
  }
  for(const [name,rows] of Object.entries(docs)){
    if(!wanted.includes(name))continue
    cycles.scan=cycles.expand=0
    e.reset()
    out[name]=rows.map(t=>{
      const v=row(t)
      // Start again when 250 names fill the dictionary.
      if(m[s.NSLOTS]>200)e.reset()
      return v
    })
    out[name].push(names())
    console.log(com,name,rows.length,'rows, scan',cycles.scan,'expand',cycles.expand)
  }
  // Each row is refused up to some gap, then kept whole. The gap comes
  // last, as it may fall but not rise.
  for(const [i,t] of tight.entries()){
    if(!wanted.includes('tight'+i))continue
    let kept='',from=0
    for(let gap=0;gap<=1100;gap++){
      const top=s.FOOT+2+gap
      e.reset(top)
      m.fill(0xa5,top,top+32)
      const got=row(t)
      if(got==='full'){
        assert(!kept,t+' refused again at gap '+gap)
        assert.equal(m[s.NSLOTS],0,'names left by a refused row')
      }else{
        const all=got+' '+m[s.NSLOTS]+' '+names().slice(names().indexOf(','))
        if(!kept){kept=all;from=gap}
        assert.equal(all,kept,t+' gap '+gap)
      }
      assert(m.subarray(top,top+32).every(b=>b===0xa5),t+' gap '+gap)
    }
    assert(kept,t+' never kept')
    out['tight'+i]=[kept,from]
  }
  // A dictionary near its limit of 255 names, of every kind, under
  // ceilings on and off a page. Every third row is scanned and dropped,
  // so its names are dead. Rows then use names from all of it, a sweep
  // reclaims the dead and the rest are looked up again.
  for(const ceiling of [0xb600,0xb5ff,0xa381,0xe406]){
    if(!wanted.includes('names '+ceiling.toString(16)))continue
    e.reset(ceiling)
    const full=[],held=[],uses=[]
    const name=i=>{
      const two=String.fromCharCode(65+i%26)+'BCDGHJKLMQVWXYZ0123456789'[i*7%25]
      return [two,two+'%',two+'$',two+'(1)',two+'%(2)',two+'$(3)'][i%6]
    }
    for(let i=0;i<256;i+=4){
      const four=[0,1,2,3].map(j=>name(i+j)),n=10+i
      const t=n+' PRINT '+four.join(';')
      uses.push(four[i/4%4])
      // The last row has no room for its names, so it isn't kept.
      const got=row(t)
      full.push(got+' '+m[s.NSLOTS])
      if(i/4%3!==2&&got!=='full')held.push(e.keep())
    }
    assert(m[s.NSLOTS]>=250,'names '+m[s.NSLOTS])
    const again=()=>{for(let i=0;i<uses.length;i+=6)full.push(row('9 PRINT '+uses.slice(i,i+6).join(';')+':DEF FNQ(X)=X')+' '+m[s.NSLOTS])}
    again()
    for(const i of held)full.push(e.expand(e.row(i)))
    e.call(s.PKSWEEP)
    full.push('swept '+m[s.NSLOTS])
    assert(m[s.NSLOTS]<200,'dead names kept')
    for(const i of held)full.push(e.expand(e.row(i)))
    again()
    full.push(...document(),names())
    out['names '+ceiling.toString(16)]=full
  }
  // Names used by no row are reclaimed, and the rest renumbered.
  if(!wanted.includes('sweep'))return out
  e.reset()
  const lines=[]
  for(const t of docs.LIFE.slice(0,60))lines.push(t)
  for(const t of ['1 '+Array.from({length:40},(_,i)=>'Z'+String.fromCharCode(65+i%26)+(i>25?'$':'')+'=1').join(':'),...lines]){
    e.scan(t)
    if(t[0]!=='1'||t[1]!==' '||!t.includes('ZA='))e.keep()
  }
  e.call(s.PKSWEEP)
  const text=[]
  for(const at of e.doc.rows())text.push(e.expand(at))
  out.sweep=[...document(),...text,names()]
  return out
}
const short=v=>typeof v==='number'?v:createHash('sha256').update(v).digest('hex').slice(0,12)
const digest=r=>Object.fromEntries(Object.entries(r).map(([k,v])=>[k,v.map(short)]))

// Sections in three shares of about equal work.
const sections=[...Object.keys(docs),...tight.map((_,i)=>'tight'+i),'names b600','names b5ff','names a381','names e406','sweep']
const share=k=>sections.filter((_,i)=>i%3===k)
if(!isMainThread){
  parentPort.postMessage(await results(workerData.com,workerData.map,workerData.wanted))
}else{
  const all=async(com,map)=>{
    const parts=await Promise.all([0,1,2].map(k=>new Promise((done,fail)=>
      new Worker(new URL(import.meta.url),{argv:args,workerData:{args,com,map,wanted:share(k)}}).on('message',done).on('error',fail))))
    const got=Object.assign({},...parts)
    return Object.fromEntries(sections.map(k=>[k,got[k]]))
  }
  let count=0
  const compare=(now,was)=>{
    assert.deepEqual(Object.keys(now),Object.keys(was))
    for(const k of Object.keys(was)){
      was[k].forEach((v,i)=>{
        if(typeof v==='number')assert(now[k][i]<=v,`${k} needs ${now[k][i]} bytes, not ${v}`)
        else assert.equal(now[k][i],v,`${k} ${i} ${docs[k]?.[i]??''}`)
      })
      assert.equal(now[k].length,was[k].length)
    }
  }
  const now=await all('build/packed.com','build/packed.json')
  if(oldCom){
    const was=await all(oldCom,oldMap)
    compare(now,was)
    if(write)writeFileSync(FIXTURE,JSON.stringify(digest(was)).replace(/\],/g,'],\n')+'\n')
  }
  compare(digest(now),JSON.parse(readFileSync(FIXTURE)))
  for(const k of Object.keys(now))count+=now[k].length
  console.log('gaps '+tight.map((_,i)=>now['tight'+i][1]).join(' '))
  console.log(count+' results match the build at a21667b, with whole FN names')
  // The longest canonical text: each ? is six characters, and the last
  // item may start just before the limit of 510.
  const e=await codec(root,'build/packed.com','build/packed.json'),{m,s}=e
  const size=s.PKTOP-s.PKCANON,row=(n,end)=>('1'+'?'.repeat(n)+end).padEnd(255,'x')
  let most=0
  for(let n=1;n<249;n++)for(const end of ['REM','DATA','PRINT"','?:REM'," REM"]){
    e.reset();e.scan(row(n,end));e.keep()
    m.fill(0xA5,s.PKCANON,s.PKTOP)
    const tail=Buffer.from(m.subarray(s.PKTOP,s.EDVARS))
    assert.equal(e.expand(e.row(0)),row(n,end))
    assert(tail.equals(m.subarray(s.PKTOP,s.EDVARS)),'past the expander')
    let used=size
    while(used&&m[s.PKCANON+used-1]===0xA5)used--
    most=Math.max(most,used)
  }
  assert(most<size,'expander full')
  console.log('expander uses '+most+' of '+size)
}
