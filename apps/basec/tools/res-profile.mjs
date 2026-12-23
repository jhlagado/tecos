// Where the scanner and the expander spend their cycles.
// node tools/res-profile.mjs TECOS [COM MAP [OUT.json]]
// Each row is scanned and expanded once on a bare Z80. "calls" times a
// routine from its entry to the matching return, outermost entries only,
// and counts every entry. "self" gives the cycles spent between one label
// and the next, so a routine entered by a jump is seen too. A routine that
// leaves by a jump is timed to its caller's return.
import {writeFileSync} from 'node:fs'
import {codec} from './res-codec.mjs'
import {listing} from './res-boot.mjs'

const [,,root,com='build/packed.com',map='build/packed.json',out]=process.argv
const CALLS=['PKEXPAND','PKSCAN','PKPRINT','PKITEM','PKWORDAT','PKVAR','PKDIGITS','WDEC','TOKSKIP',
  'BZLINE','KWORD','UPPER','POBSERVE','BZTFIND','PKTRIM','PKDIFF','PKEMIT','PKLOWER','PKBOUND']
function dense(n){
  let t='20 PRINT A'
  while(t.length+23<=n)t+=':IF A THEN PRINT ABS(B)'
  while(t.length+8<=n)t+=':PRINT A'
  return t
}
const LIFE=listing('LIFE'),BOUNCE=listing('BOUNCE')
const mid=LIFE.length>>1
const sets={
  LIFE:[LIFE,()=>true],BOUNCE:[BOUNCE,()=>true],
  // The row the latency tool leaves, in its document.
  lifeMiddle:[LIFE,i=>i===mid],
  keywords:[[dense(248)],()=>true],
  rem:[['30 REM '+'a'.repeat(248)],()=>true]
}
const report={bytes:0,sets:{}}
for(const [name,[rows,wanted]] of Object.entries(sets)){
  const e=await codec(root,com,map),{s}=e
  report.bytes=s.FILEEND-256
  const labels=Object.entries(s).filter(([k,v])=>v>=256&&v<s.FILEEND&&!/^(BZ[A-Z]+|MSG)/.test(k)||k==='BZLINE'||k==='BZTFIND').sort((a,b)=>a[1]-b[1])
  const at=new Array(65536)
  labels.forEach(([k,v],i)=>{for(let p=v;p<(labels[i+1]?.[1]??s.FILEEND);p++)at[p]=k})
  const entry=new Map(CALLS.filter(k=>s[k]).map(k=>[s[k],k]))
  const result={rows:0,characters:0}
  for(const phase of ['scan','expand'])result[phase]={cycles:0,calls:{},self:{}}
  let r,frames,last
  const hook=(pc,sp,n)=>{
    if(last)r.self[last.k]=(r.self[last.k]??0)+n-last.n
    last={k:at[pc]??'?',n}
    while(frames.length&&sp>frames.at(-1).sp){const f=frames.pop();r.calls[f.k][1]+=n-f.n}
    const k=entry.get(pc)
    if(!k)return
    const t=r.calls[k]??=[0,0]
    t[0]++
    if(!frames.some(f=>f.k===k))frames.push({k,sp,n})
  }
  const time=(phase,run)=>{
    r=result[phase];frames=[];last=null;e.hook=hook
    const v=run()
    e.hook=null
    r.cycles+=e.cycles
    return v
  }
  // Fill the dictionary first, as Open does, then profile each row.
  const held=rows.map(row=>{e.scan(row);return e.keep()})
  rows.forEach((row,i)=>{
    if(!wanted(i))return
    result.rows++
    result.characters+=row.length
    time('scan',()=>e.scan(row))
    const text=time('expand',()=>e.expand(held[i]))
    if(text.length<row.length-4)throw Error(name+' '+i+' '+text)
  })
  for(const phase of ['scan','expand']){
    const p=result[phase]
    const top=Object.entries(p.self).sort((a,b)=>b[1]-a[1])
    p.self=Object.fromEntries(top.slice(0,30))
    console.log(`\n${name} ${phase}: ${result.rows} rows, ${result.characters} characters, ${p.cycles} cycles, ${Math.round(p.cycles/result.characters)} a character`)
    console.log('  '+Object.entries(p.calls).sort((a,b)=>b[1][1]-a[1][1]).map(([k,[n,c]])=>`${k} ${n} calls ${c}`).join('\n  '))
    console.log('  self '+top.slice(0,22).map(([k,c])=>k+' '+c).join(', '))
  }
  report.sets[name]=result
}
if(out)writeFileSync(out,JSON.stringify(report,null,1)+'\n')
