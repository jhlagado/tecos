// The packed editor's scanner and expander run alone on a bare Z80.
// codec(TECOS, COM, MAP) loads one build. scan(ROW) stages the row past
// the document and keep() adds the staged record to it as its last row,
// returning its number. row(N) is where that row lies now. expand(AT)
// returns the text of the record at AT.
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {doc} from './res-doc.mjs'

export async function codec(root,com,map,top=0xb600){
  const {createZ80Runtime}=await import(resolve(root,'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
  const s=JSON.parse(readFileSync(map))
  const z=createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
  const m=Buffer.from(z.hardware.memory.buffer),c=z.cpu
  const word=p=>m.readUInt16LE(p)
  const d=doc(s,m)
  d.load(readFileSync(com))
  // HOOK, when set, sees the PC, stack and cycles before each step.
  const e={s,m,c,word,doc:d,hook:null,cycles:0,call(pc,hl=0){
    const sp=(s.EDSTKTOP??s.BZSTKTOP)-2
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
  },reset(ceiling=top){
    d.empty(ceiling)
    e.call(s.PKINIT)
  },scan(row){
    m.write(row+'\r',s.PKLINE,'latin1')
    e.call(s.PKSCAN)
    // Carry reports a full memory, with nothing staged.
    if(c.flags.C)return null
    return Buffer.from(m.subarray(word(s.PKSTART),word(s.PKTAIL)))
  },keep(){
    d.append(m.subarray(word(s.PKSTART),word(s.PKTAIL)))
    return d.rows().length-1
  },row:i=>d.rows()[i],expand(at){
    m.fill(0,s.PKLINE,s.PKLINE+256)
    e.call(s.PKEXPAND,at)
    return m.toString('latin1',s.PKLINE,m.indexOf(13,s.PKLINE))
  }}
  e.reset()
  return e
}

// LINES and more rows after them, for the editor E, so that a run with the
// first row in the clipboard, or CLIP bytes, finds the clipboard at WANT.
export function padded(e,lines,want,clip=lines[0].length+1){
  if(!want)return lines
  e.reset()
  for(const l of lines){if(!e.scan(l))throw Error('no room for '+l);e.keep()}
  let left=e.word(e.s.MEMTOP)-clip-want,no=60000
  const rows=[...lines],size=n=>e.scan(no+' REM '+'x'.repeat(n)).length
  if(left<=20)throw Error('no room to pad')
  for(;left;no++){
    let n=234
    while(size(n)>left||left-size(n)>0&&left-size(n)<12)if(--n<0)throw Error('cannot fill '+left)
    left-=size(n);rows.push(no+' REM '+'x'.repeat(n))
  }
  return rows
}
