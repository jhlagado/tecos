// The time BASE takes to load each part, in emulated cycles at 4 MHz.
// node tools/res-loads.mjs TECOS [OUT.json]
import {readFileSync as read,writeFileSync} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const com='build/packed.com',map='build/packed.json'
const s=JSON.parse(read(map)),on=at(com,map)
const lines={plain:['10 PRINT "OK"'],maths:['10 PRINT SQR(9)']}
const out={file:read(com).length,ms:{}}
for(const [name,text] of Object.entries(lines)){
  const {m}=boot({'BASE.COM':read(com),'P.BAS':Buffer.from(text.join('\r')+'\x1a')})
  // The first cycle at LABEL from now on.
  const reach=(label,cycles=200e6)=>{
    m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return on(m,label)},cycles,label)
    return m.cycles
  }
  const ms=n=>Math.round(n/4000)
  m.type('BASE P\r')
  const launched=reach('EDMAIN'),opened=reach('EDKEY')
  if(name==='plain')out.ms.open=ms(opened-launched)
  for(const turn of ['first','again']){
    m.enqueueInput('\x12','matrix')
    const r=out.ms[name+' '+turn]={},run=reach('PRUN'),go=reach('GORUN'),core=reach('LDMATHS'),start=reach('RUNSTART')
    Object.assign(r,{link:ms(go-run),interpreter:ms(core-go),maths:ms(start-core)})
    const end=reach('GOEDIT'),back=reach('EDBACK')
    Object.assign(r,{run:ms(end-start),editor:ms(back-end)})
    reach('EDKEY');m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length},50e6,'release')
    const key=m.cycles;m.enqueueInput(' ','matrix');reach('PSHOW');reach('EDKEY')
    r.page=ms(m.cycles-key)
    m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return !m.pending?.length},50e6,'release')
  }
}
console.log(JSON.stringify(out,null,1))
if(process.argv[3])writeFileSync(process.argv[3],JSON.stringify(out,null,1)+'\n')
