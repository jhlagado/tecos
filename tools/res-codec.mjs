// The packed editor's scanner and expander run alone on a bare Z80.
// codec(TECOS, COM, MAP) loads one build. scan(ROW) stages the row past
// the document and keep() adds the staged record to it. expand(AT)
// returns the text of the record at AT.
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'

export async function codec(root,com,map,ceiling=0xb600){
  const {createZ80Runtime}=await import(resolve(root,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
  const s=JSON.parse(readFileSync(map))
  const z=createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
  const m=Buffer.from(z.hardware.memory.buffer),c=z.cpu
  const word=p=>m.readUInt16LE(p)
  m.set(readFileSync(com),256)
  // HOOK, when set, sees the PC, stack and cycles before each step.
  const e={s,m,c,word,hook:null,cycles:0,call(pc,hl=0){
    const sp=s.BZSTKTOP-2
    m.writeUInt16LE(0xf000,sp)
    Object.assign(c,{pc,sp,h:hl>>8,l:hl&255})
    let n=0
    while(c.pc!==0xf000){
      if(e.hook)e.hook(c.pc,c.sp,n)
      n+=z.step().cycles
      if(n>2e7)throw Error('Stuck at '+c.pc.toString(16))
    }
    if(e.hook)e.hook(c.pc,c.sp,n)
    if(c.sp!==sp+2)throw Error('stack')
    return e.cycles=n
  },reset(){
    m.writeUInt16LE(ceiling,s.CLIP)
    m.writeUInt16LE(s.TEXTBASE,s.TEXTEND)
    m.fill(0,s.TEXTBASE,s.TEXTBASE+2)
    e.call(s.PKINIT)
  },scan(row){
    m.write(row+'\r',s.PKLINE,'latin1')
    e.call(s.PKSCAN)
    // Carry reports a full memory, with nothing staged.
    if(c.flags.C)return null
    return Buffer.from(m.subarray(word(s.PKSTART),word(s.PKTAIL)))
  },keep(){
    const at=word(s.TEXTEND)
    const end=at+m.copy(m,at,word(s.PKSTART),word(s.PKTAIL))
    m.writeUInt16LE(end,s.TEXTEND)
    m.writeUInt16LE(0,end)
    return at
  },expand(at){
    m.fill(0,s.PKLINE,s.PKLINE+256)
    e.call(s.PKEXPAND,at)
    return m.toString('latin1',s.PKLINE,m.indexOf(13,s.PKLINE))
  }}
  e.reset()
  return e
}
