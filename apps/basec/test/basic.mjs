// Run the shipped BASIC on Tecos as a user does. The same programs run in the
// editor and as compiled .COM files, and both must print the same.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {test} from 'node:test'
import {Machine,symbolsFromD8} from '../../../host/machine.mjs'
import {findVolume,parseContainer,volumePayload} from '../../../tools/lib/container.mjs'
import {CpmVolume} from '../../../tools/lib/cpmfs.mjs'
import {files,programs,typed} from './programs.mjs'

const root=resolve(import.meta.dirname,'../../..'),read=n=>readFileSync(root+'/'+n)
const texts={0:/NOT IMPLEMENTED ERROR IN 10\b/,2:/SYNTAX ERROR IN 10\b/,5:/ILLEGAL QUANTITY ERROR IN 10\b/,9:/BAD SUBSCRIPT ERROR IN 10\b/,13:/TYPE MISMATCH ERROR IN 10\b/}
const plain=t=>t.replace(/\x1b\[[\d;]*[A-Za-z]/g,'').trim().replace(/\s+/g,' ')
const all=[...programs,...files,...typed.map(([n,s,keys,want])=>[n,s,want,undefined,keys])]

// One machine, with BASE or BASEC, that runs one program after another.
export function basic(compiled) {
  const sdImage=Uint8Array.from(read('dist/starter.img')),v=findVolume(parseContainer(sdImage),'BASIC')
  const disk=new CpmVolume(volumePayload(sdImage,v),v.g)
  const put=(name,data)=>{if(disk.list().some(f=>f.name===name))disk.erase(name);disk.write(name,data)}
  for(const name of ['BASE.COM','BASEC.COM','BASEC.RTL'])put(name,read('apps/basec/dist/'+name))
  // Everything goes on the card before the machine starts, since Tecos holds
  // disk blocks in memory. Each program has a SCORE.DAT of its own.
  all.forEach(([,source],i)=>{
    put('T'+i+'.BAS',Buffer.from(source.trim().replaceAll('SCORE.DAT','S'+i+'.DAT').replaceAll('\n','\r\n')+'\r\n\x1a'))
    put('S'+i+'.DAT',Buffer.from('OLD\x1a'))
  })
  const m=new Machine({rom:read('dist/tecos.rom'),symbols:symbolsFromD8(JSON.parse(read('dist/tecos.d8.json'))),sdImage,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD A:BASIC')
  const pump=()=>{if(m.pending?.length)m.pumpInput()}
  const wait=n=>{const end=m.cycles+n;m.runUntil(()=>{pump();return m.cycles>end},n+1e6,'time')}
  const shown=(from,re,what)=>{let n=-1;m.runUntil(()=>{pump();if(m.output.length===n)return false;n=m.output.length;return re.test(m.text(from).slice(-60))},2500e6,what)}
  // The editor waits for a key once it has sent nothing for a while.
  const idle=what=>{let n=-1,since=0;m.runUntil(()=>{pump();if(m.output.length!==n||m.pending?.length){n=m.output.length;since=m.cycles}return m.cycles-since>3e6},400e6,what)}
  let open=false
  const ctrlC=down=>{m.tec1g.applyMatrixKey(0,1,down);m.tec1g.applyMatrixKey(4,6,down)}
  const type=(keys,from,done)=>{
    wait(8e6)
    for(const c of keys.replace('^C','\x03'))if(c==='\x03')ctrlC(true)
      else{m.enqueueInput(c,'matrix');m.runUntil(()=>{pump();return !m.pending?.length},300e6,'a key');wait(1e6)}
    if(keys.endsWith('^C')){m.runUntil(()=>{pump();return /Break in \d+/.test(m.text(from).slice(-60))},300e6,'Break');ctrlC(false)}
    done()
  }
  return (i,keys)=>{
    let text
    if(compiled){
      const said=m.command('BASEC T'+i,{maxCycles:3000e6})
      if(!/COM written/.test(said))return {text:plain(said)}
      const from=m.output.length,end=()=>m.runUntil(()=>{pump();return m.ready()},2500e6,'the program')
      m.enqueueInput('T'+i+'\r','matrix')
      m.runUntil(()=>{pump();return !m.ready()&&!m.pending?.length},100e6,'the start')
      if(keys)type(keys,from,end);else end()
      text=plain(m.text(from)).replace(new RegExp('^T'+i+' ?'),'').replace(/( ?\d*[A-P]:\S*>)+$/,'')
    }else{
      let from=m.output.length
      m.enqueueInput(open?'\x0fT'+i+'.BAS\r':'BASE T'+i+'\r','matrix');open=true
      wait(2e6);idle('the editor')
      from=m.output.length
      m.enqueueInput('\x12','matrix')
      const end=()=>shown(from,/\[Edit\]$/,'the program')
      if(keys)type(keys,from,end);else end()
      text=plain(m.text(from).split('\x1b[2J\x1b[H').at(-1)).replace(/ ?\[Edit\]$/,'')
      m.enqueueInput(' ','matrix');wait(2e6);idle('the editor')
    }
    return {text,file:Buffer.from(disk.read('S'+i+'.DAT')).toString('latin1').split('\x1a')[0]}
  }
}

// SHARE of SHARES runs part of the list, so parts can run at once.
export function suite(compiled,share=0,shares=1) {
  const run=basic(compiled)
  all.forEach(([name,,want,file,keys],i)=>i%shares===share&&test(name,async()=>{
    await new Promise(setImmediate)
    const r=run(i,keys)
    if(Array.isArray(want)){
      const got=r.text.split(' ').map(Number)
      assert.equal(got.length,want.length,r.text)
      want.forEach((w,n)=>assert(Math.abs(got[n]-w)<=Math.abs(w)*1e-6,got[n]+' is not '+w))
    }else if(typeof want==='number')assert.match(r.text,texts[want])
    else if(want instanceof RegExp)assert.match(r.text,want)
    else assert.equal(r.text,want)
    if(file!==undefined)assert.equal(r.file,file)
  }))
}
