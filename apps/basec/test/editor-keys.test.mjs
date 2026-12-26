import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {test} from 'node:test'
import {Machine,symbolsFromD8} from '../../../host/machine.mjs'
import {findVolume,parseContainer,volumePayload} from '../../../tools/lib/container.mjs'
import {CpmVolume} from '../../../tools/lib/cpmfs.mjs'

test('BASE matrix F5 runs the draft, F9 saves and builds, Ctrl-K saves as and Ctrl-Q exits',()=>{
  const read=path=>readFileSync(new URL(path,import.meta.url))
  const image=Uint8Array.from(read('../../../dist/starter.img'))
  const v=findVolume(parseContainer(image),'BASIC')
  const disk=new CpmVolume(volumePayload(image,v),v.g)
  for(const file of ['BASE.COM','BASEC.COM','BASEC.RTL']){
    disk.erase(file)
    disk.write(file,read('../dist/'+file))
  }
  const m=new Machine({rom:read('../../../dist/tecos.rom'),symbols:symbolsFromD8(JSON.parse(read('../../../dist/tecos.d8.json'))),sdImage:image,tms:true,matrix:true})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD A:BASIC')
  const send=(key,until)=>{
    const from=m.output.length
    if(typeof key==='number')m.enqueueKey(0x13+(key%10),2)
    else m.enqueueInput(key,'matrix')
    let since=m.cycles,n=from
    m.runUntil(()=>{
      m.pumpInput()
      if(m.pending.length||n!==m.output.length){since=m.cycles;n=m.output.length}
      return m.cycles-since>2e6 && (!until||until.test(m.text(from)))
    },400e6,'editor input')
    return m.text(from)
  }
  const banner=/F5 Run F9 Build \^Q/
  send('base\r',banner)
  send('10 PRINT 42')
  send(10) // Fn+0 must leave the draft open.
  const before=image.slice()
  assert.match(send(5,/\[Edit\]/),/ 42 /)
  assert.ok(Buffer.from(image).equals(before), "Run must leave the card unchanged")
  send(' ',/\*Untitled/)
  send('\x0b',/File:/)
  send('CHECK.BAS\r',banner)
  assert.match(Buffer.from(disk.read('CHECK.BAS')).toString(),/^10 PRINT 42\x1a/)
  send('1')
  send(9,/COM WRITTEN/)
  assert.match(Buffer.from(disk.read('CHECK.BAS')).toString(),/^10 PRINT 421\x1a/)
  send(' ',banner)
  assert.match(send('\x12',/\[Edit\]/),/ 421 /)
  send(' ',banner)
  send('\x02',/COM WRITTEN/)
  send(' ',banner)
  send('\x11',/A:BASIC>/)
  assert.match(m.command('CHECK'),/ 421 /)
})
