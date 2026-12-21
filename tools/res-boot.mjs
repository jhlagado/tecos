import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
const root=resolve(process.argv[2])
const {Machine,symbolsFromD8}=await import(root+'/host/machine.mjs')
const {parseContainer,findVolume,volumePayload}=await import(root+'/tools/lib/container.mjs')
const {CpmVolume}=await import(root+'/tools/lib/cpmfs.mjs')
const read=n=>readFileSync(root+'/dist/'+n)
const rom=read('tecos.rom'),symbols=symbolsFromD8(JSON.parse(read('tecos.d8.json')))
export function boot(replacements={}) {
  const sdImage=Uint8Array.from(read('starter.img'))
  const volume=findVolume(parseContainer(sdImage),'BASIC')
  const disk=new CpmVolume(volumePayload(sdImage,volume),volume.g)
  for(const [name,file] of Object.entries(replacements)) {
    if(disk.list().some(f=>f.name===name)) disk.erase(name)
    disk.write(name,file)
  }
  const m=new Machine({rom,symbols,sdImage,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD A:BASIC')
  return {m,disk}
}
