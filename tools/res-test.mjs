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
m.writeUInt16LE(0xb600,s.CLIP)
m.writeUInt16LE(s.TEXTBASE,s.TEXTEND)
call(s.PKINIT)
for (const [line,want=line] of [
  ['10   print  ab% ; xy$'],['0010 pRiNt\t12'],
  ...[31,32,33,64,247].map(n=>['1 rem '+'Q'.repeat(n)]),
  ['0 DATA 1,2,3'],['0DATA 1,2,3'],['001 DATA 1,2,3'],
  ['1 DATA '+'1,'.repeat(42)+'1'],['10 REM '+ 'a'.repeat(248)],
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
  assert(end<=word(s.MEMTOP))
  if(line==='0 DATA 1,2,3')assert.equal(encoded.at(-1),0,'canonical row has no script')
  const raw=encoded.readUInt16LE(encoded[0]?1:3)===65535
  assert.equal(raw,!line||line==='hello'||line.includes('unfinished')||line==='4 GOTO',line)
  m.fill(0,s.PKLINE,s.PKLINE+256)
  call(s.PKEXPAND,at)
  assert.equal(m.toString('ascii',s.PKLINE,s.PKLINE+want.length+1),want+'\r')
}
let p=s.TEXTBASE
function append(line){
  m.write(line+'\r',s.PKLINE)
  m.writeUInt16LE(p,s.TEXTEND)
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

// Try every gap up to a full row. Keys and clipboard above it
// must survive rejection during token emission or spelling.
for(const line of ['10 DEF FNA(X)=X+1','20 '+'.:'.repeat(100),'30 '+'pRiNt 1:'.repeat(25)]){
  for(let gap=0;gap<=520;gap++){
    const top=s.TEXTBASE+2+gap
    m.writeUInt16LE(top,s.CLIP)
    m.writeUInt16LE(s.TEXTBASE,s.TEXTEND)
    call(s.PKINIT)
    m.fill(0x5a,top,top+32)
    m.write(line+'\r',s.PKLINE)
    call(s.PKSCAN)
    assert(m.subarray(top,top+32).every(b=>b===0x5a),line+' gap '+gap)
  }
}

// Replace the first row of a document of blank rows with R bytes of
// staged blank records under a TPA ending at top. pSwapTo must report
// Out of memory, or complete, without forming NewTail plus the growth
// past FFFFh. These states are set directly. On the card a paste
// cannot reach the wrap: it needs at least 65536-(6) bytes staged
// from a clipboard of under ((6)*2-TEXTBASE-65541)/2 bytes, 18,944
// from 543, and a source byte encodes to a few bytes at most. A 64K
// CP/M with (6) at E406h can reach it.
function swap(top,rows,r){
  const clip=top-rows
  m.writeUInt16LE(top,6)
  m.writeUInt16LE(clip,s.CLIP)
  m.fill(13,clip,top)
  m.writeUInt16LE(s.TEXTBASE,s.TEXTEND)
  call(s.PKINIT)
  const blank=n=>Buffer.from(Array.from({length:n},(_,i)=>[3,255,255][i%3]))
  m.set(blank(3*rows),s.TEXTBASE)
  const end=s.TEXTBASE+3*rows,stage=end+2
  m.writeUInt16LE(end,s.TEXTEND)
  m.writeUInt16LE(0,end)
  m.set(blank(r),stage)
  for(const [k,v] of [['LOW',s.TEXTBASE],['LOWBACK',s.TEXTBASE],['HIGH',s.TEXTBASE+3],
    ['STAGE',stage],['NEWTAIL',stage+r],['PKTOP',s.TEXTBASE]])m.writeUInt16LE(v,s[k])
  m[s.UNSWEPT]=0
  m[s.STAGING]=1
  // The replacement looks for a key. Here the BDOS has none.
  m[5]=0xc9
  const page=Buffer.from(m.subarray(0,256))
  const sp=s.BZSTKTOP-2
  m.writeUInt16LE(0xf000,sp)
  Object.assign(c,{pc:s.PSWAPTO,sp})
  for(let n=0;c.pc!==0xf000&&c.pc!==s.EDERROR;n++){
    if(n>2e6)throw Error('Stuck at '+c.pc.toString(16))
    if(c.pc===s.PMOVE&&c.e+256*c.d+c.c+256*c.b>0x10000)
      throw Error('move past FFFFh, room '+word(s.MEMTOP).toString(16)+' growth '+(r-3))
    z.step()
  }
  assert.deepEqual(m.subarray(0,256),page)
  assert(m.subarray(clip,top).every(b=>b===13),'clipboard')
  const fits=stage+r+r-3<word(s.MEMTOP)
  if(c.pc===s.EDERROR){
    assert(!fits,'reported a growth that fits')
    assert.equal(c.d*256+c.e,s.MSGMEM)
  }else{
    assert(fits,'completed a growth that does not fit')
    assert.equal(word(s.TEXTEND),end+r-3)
    assert.deepEqual(m.subarray(s.TEXTBASE,end+r-1),Buffer.concat([blank(r+3*rows-3),Buffer.alloc(2)]))
  }
}
for(const top of [0xb600,0xe406]){
  for(const rows of [1,500]){
    const room=top-rows-s.TEXTBASE-3*rows-2
    for(const r of [0,3,Math.floor((room+3)/6)*3,Math.ceil((room+3)/6)*3,Math.floor(room/3)*3,19500])
      if(s.TEXTBASE+3*rows+2+r<top-rows)swap(top,rows,r)
  }
}
console.log('pSwapTo room checks passed')
