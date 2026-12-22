import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
const root=resolve(process.argv[2])
const {Machine,symbolsFromD8}=await import(root+'/host/machine.mjs')
const {parseContainer,findVolume,volumePayload}=await import(root+'/tools/lib/container.mjs')
const {CpmVolume}=await import(root+'/tools/lib/cpmfs.mjs')
const read=n=>readFileSync(root+'/dist/'+n)
const rom=read('tecos.rom'),symbols=symbolsFromD8(JSON.parse(read('tecos.d8.json')))
function basic(){
  const sdImage=Uint8Array.from(read('starter.img'))
  const volume=findVolume(parseContainer(sdImage),'BASIC')
  return {sdImage,disk:new CpmVolume(volumePayload(sdImage,volume),volume.g)}
}
// The rows of a listing on the starter's BASIC volume.
export function listing(name){
  const text=Buffer.from(basic().disk.read(name+'.BAS')).toString('latin1').split('\x1a')[0]
  const rows=text.split(/\r\n|\r|\n/)
  if(!rows.at(-1))rows.pop()
  return rows
}
export function boot(replacements={},drive='A') {
  const {sdImage,disk}=basic()
  for(const [name,file] of Object.entries(replacements)) {
    if(disk.list().some(f=>f.name===name)) disk.erase(name)
    disk.write(name,file)
  }
  const m=new Machine({rom,symbols,sdImage,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD '+drive+':BASIC')
  return {m,disk}
}

// The packed editor's cursor row: the draft once the row has changed,
// otherwise the record expanded by the editor's own pkExpand, run as a
// subroutine from the idle editor with every register restored.
export function cursorRow(m,s){
  const word=p=>m.read(p)+256*m.read(p+1)
  const len=n=>Buffer.from(Array.from({length:n},(_,i)=>m.read(s.DRAFT+i))).toString('latin1')
  if(m.read(s.CHANGED))return len(m.read(s.LEN))
  const cpu=m.cpu.cpu,ret=cpu.pc,sp=cpu.sp
  const keep=Object.entries(cpu).filter(([k,v])=>typeof v!=='object'||/^flags/.test(k)).map(([k,v])=>[k,typeof v==='object'?{...v}:v])
  cpu.sp=sp-2
  m.write(sp-2,ret&255)
  m.write(sp-1,ret>>8)
  const at=word(s.CURSOR)
  Object.assign(cpu,{pc:s.PKEXPAND,h:at>>8,l:at&255})
  m.runUntil(()=>m.pc===ret&&cpu.sp===sp,50e6,'pkExpand')
  for(const [k,v] of keep)
    if(typeof v==='object')Object.assign(cpu[k],v)
    else cpu[k]=v
  let n=0
  while(m.read(s.PKLINE+n)!==13)n++
  return Buffer.from(Array.from({length:n},(_,i)=>m.read(s.PKLINE+i))).toString('latin1')
}

// Whether the machine is at a label of one build. The bytes there must be
// that build's too, as other programs and other parts of BASE run at the
// same addresses. on(M,'EDKEY') is true at the editor's key wait.
export function at(com,map) {
  const s=JSON.parse(readFileSync(map)),image=readFileSync(com),bytes={}
  return (m,name)=>{
    if(m.pc!==s[name])return false
    const from=(s.$FILE?.[name]??s[name])-256
    const want=bytes[name]??=image.subarray(from,from+6)
    return want.every((b,i)=>m.read(s[name]+i)===b)
  }
}

// The row index waits in the gap that copies, staged rows and the start of
// a run write to. Each time the editor is about to use one it takes as
// valid, compare it with the rows. Return the count of those looked at.
export function watchIndex(m,s,on){
  const word=p=>m.read(p)+256*m.read(p+1),seen={count:0},step=m.step.bind(m)
  m.step=()=>{
    if(m.pc===s.PPRIOR&&on(m,'PPRIOR')&&m.read(s.PKINDEXV)){
      let at=word(s.CLIP),row=word(s.WIN)
      seen.count++
      for(let n=0;row!==word(s.TEXTEND);n++){
        if(n%16===0){
          if(word(at)!==row)throw Error('stale row index at row '+n)
          at+=2
        }
        row+=m.read(row)||256*m.read(row+1)+m.read(row+2)
      }
      if(word(at)!==0xffff)throw Error('stale end of the row index')
    }
    return step()
  }
  return seen
}
