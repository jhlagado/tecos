import {resident} from './resident.mjs'
import {writeFileSync} from 'node:fs'
const {bytes,s}=resident()
writeFileSync('build/packed.com',bytes)
writeFileSync('build/packed.json',JSON.stringify(s))
console.log(bytes.length,s.TEXTBASE)
import assert from 'node:assert/strict'
import {resolve} from 'node:path'
const {createZ80Runtime}=await import(resolve(process.argv[2],'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const z=createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
const m=Buffer.from(z.hardware.memory.buffer), c=z.cpu
const word=p=>m.readUInt16LE(p)
m.set(bytes,256)
function call(pc,hl=0) {
  const sp=s.BZSTKTOP-2
  m.writeUInt16LE(0xf000,sp)
  Object.assign(c,{pc,sp,h:hl>>8,l:hl&255})
  let cycles=0
  while(c.pc!==0xf000) {
    cycles+=z.step().cycles
    if(cycles>5e6) throw Error('Stuck at '+c.pc.toString(16))
  }
  assert.equal(c.sp,sp+2)
}
call(s.PKINIT)
for (const [line,want=line] of [
  ['10 PRINT "HELLO"'],['10 PRINT AB12ANDCD34:PRINT AF1ORCD2','10 PRINT ABANDCD:PRINT AF ORCD'],
  ['10 DATA "unfinished'],['10 CALL change,HLXYZ=AB123','10 CALL change,HLXYZ=AB'],['100 AB123=7:XY=99','100 AB=7:XY=99'],
  ['20 DEF FNAB1(XY1)=XY1+AB','20 DEF FNAB(XY)=XY+AB'],
  ['30 PRINT FNAB2(3);XY;AB','30 PRINT FNAB(3);XY;AB'],
  ['10 CALL change,A=(HL9=AB123)','10 CALL change,A=(HL=AB)'],
  ['5 PRINT 1.2,3.04E-3:REM Hi'],['0 DATA "A:B",AB1,3'],
  ['20 GOTO 32768 :END'],['20 ON 2 GOSUB 0,63999'],
  ['10 A$="Hello"'],['10 DEFINT A-C'],[''],['hello'],['1 '+'?'.repeat(253)],['4 GOTO'],['7 PRINT "unfinished'],['7 REM '+'q'.repeat(249)]
]) {
  m.write(line+'\r',s.PKLINE)
  call(s.PKSCAN)
  const at=word(s.PKSTART),end=word(s.PKTAIL)
  const encoded=m.subarray(at,end)
  assert(end<=s.KEYBASE)
  const raw=encoded.readUInt16LE(encoded[0]?1:3)===65535
  assert.equal(raw,!line||line==='hello'||line.includes('unfinished')||line==='4 GOTO',line)
  m.fill(0,s.PKLINE,s.PKLINE+256)
  call(s.PKEXPAND,at)
  assert.equal(m.toString('ascii',s.PKLINE,s.PKLINE+want.length+1),want+'\r')
}
let p=s.TEXTBASE
function append(line){
  m.write(line+'\r',s.PKLINE)
  call(s.PKSCAN)
  p+=m.copy(m,p,word(s.PKSTART),word(s.PKTAIL))
  m.writeUInt16LE(0,p)
}
append('10 Z%=3:Q$="a":GOTO 63999')
const dest=p
append('63999 PRINT Z%;Q$')
call(s.PKSWEEP)
assert.equal(m[s.NSLOTS],2)
assert.equal(m[s.NNUM],1)
assert.equal(m[s.NSTR],1)
call(s.PKEXPAND,dest)
assert.equal(m.toString('ascii',s.PKLINE,s.PKLINE+18),'63999 PRINT Z%;Q$\r')
c.d=s.PKCANON>>8
c.e=s.PKCANON&255
call(s.LKLINK,s.TEXTBASE)
assert.equal(c.a,0)
assert.equal(word(m.indexOf(Buffer.from([16,255,249]),s.TEXTBASE)+3),dest)
