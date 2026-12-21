// Committed names must be short in the stored text and in the spelling
// dictionary. The scanner already resolves aliases to the same slot.
import assert from 'node:assert/strict'
import {Session,boot} from './token-execute.mjs'
import {unpack} from './token-pack.mjs'

const e=new Session()
const open=text=>e.open([Buffer.from(text)],'NAMES.BAS')
const check=text=>{
  const d=e.doc
  assert.equal(unpack(d.buffer,true).source,text)
  const bytes=Buffer.from(d.buffer)
  open(text)
  assert.deepEqual(d.buffer,bytes)
}
open('10 AB1=7:AB2=9:PRINT AB1')
check('10 AB=7:AB=9:PRINT AB')
assert.deepEqual(e.doc.env.names,[['AB'],[]])
assert.match(e.run().out,/ 9 /)
open('10 Ab123%=1:QW123$="ABC":REM ZZZ\r20 DATA AB123,XY234\r30 DIM V123%(5):V123%(2)=3')
check('10 Ab%=1:QW$="ABC":REM ZZZ\r20 DATA AB123,XY234\r30 DIM V1%(5):V1%(2)=3')
open('10 CALL change,HLXYZ=AB123')
check('10 CALL change,HLXYZ=AB')
open('10 PRINT AB12ANDCD34:PRINT AF1ORCD2')
check('10 PRINT ABANDCD:PRINT AF ORCD')
open('10 CALL change,A=(HL9=AB123)')
check('10 CALL change,A=(HL9=AB123)')
open('10 PRXINT(1)')
check('10 PR INT(1)')
open('10 PRINT "AB123')
check('10 PRINT "AB123')
open('')
for(const ch of '10 AB123=42') e.insert(ch)
assert.throws(()=>e.save(()=>{throw Error('disk')}),/disk/)
assert.equal(e.text,'10 AB123=42')
let saved
e.save((_,parts)=>{saved=Buffer.concat([...parts])})
assert.equal(saved.toString(),'10 AB=42\x1a')
assert.equal(e.text,'10 AB=42')
e.split()
for(const ch of '20 PRINT AB99') e.insert(ch)
e.travel(-1)
assert.equal(e.doc.line(1),'20 PRINT AB')
assert.match(e.run().out,/ 42 /)

open('10 AB=7:XY=99\r20 DEF FNAB1(XY1)=XY1+AB\r30 PRINT FNAB2(3);XY;AB')
const listing='10 AB=7:XY=99\r20 DEF FNAB(XY)=XY+AB\r30 PRINT FNAB(3);XY;AB'
check(listing)
const value=/10\s+99\s+7/
assert.match(e.run().out,value)
assert.equal(unpack(e.doc.buffer,true).source,listing)
const result=e.build()
assert.equal(result.code,0,result.message)
assert.match(boot({'NAMES.COM':result.program}).m.command('NAMES'),value)
console.log('Two-character names, save/reopen, DEF FN, Run and Build passed')
