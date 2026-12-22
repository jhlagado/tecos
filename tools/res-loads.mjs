// The time from Run to the program's first statement and from its end to the
// editor's first key, in milliseconds at 4 MHz, with both parts in memory and
// with a card load of each.
// node tools/res-loads.mjs TECOS [OUT.json]
import assert from 'node:assert/strict'
import {readFileSync as read,writeFileSync} from 'node:fs'
import {boot,at} from './res-boot.mjs'
import {codec,padded} from './res-codec.mjs'
const com='build/packed.com',map='build/packed.json'
const s=JSON.parse(read(map)),on=at(com,map),e=await codec(process.argv[2],com,map)
const lines={plain:['10 PRINT "OK"'],maths:['10 PRINT SQR(9)']}
// Where a run finds the clipboard: room for both parts, room for a copy of
// the editor during the load, and no room for one.
const places={kept:0,copied:s.KEEPTOP-1500,bare:s.RUNIDLE+s.SWAPLEN-600}
const out={file:read(com).length,ms:{}}
for(const [name,text] of Object.entries(lines))for(const [shape,want] of Object.entries(places)){
  const {m}=boot({'BASE.COM':read(com),'P.BAS':Buffer.from(padded(e,text,want,0).join('\r')+'\x1a')})
  // The first cycle at one of LABELS from now on.
  const reach=(...labels)=>{
    m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return labels.some(l=>on(m,l))},400e6,labels.join())
    return m.cycles
  }
  const release=()=>m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length},50e6,'release')
  const ms=n=>Math.round(n/4000)
  m.type('BASE P\r')
  const launched=reach('EDMAIN');reach('EDKEY')
  if(shape==='kept'&&name==='plain')out.ms.open=ms(m.cycles-launched)
  for(const turn of ['first','again']){
    m.enqueueInput('\x12','matrix')
    const run=reach('PRUN'),go=reach('GORUN','GOKEPT'),kept=on(m,'GOKEPT'),start=reach('RUNLINE'),end=reach('GOEDIT'),back=reach('EDBACK')
    assert.equal(kept,shape==='kept',name+' '+shape)
    out.ms[name+' '+shape+' '+turn]={link:ms(go-run),switch:ms(start-go),return:ms(back-end)}
    reach('EDKEY');release()
    m.enqueueInput(' ','matrix');reach('PSHOW');reach('EDKEY');release()
  }
}
console.log(JSON.stringify(out,null,1))
if(process.argv[3])writeFileSync(process.argv[3],JSON.stringify(out,null,1)+'\n')
