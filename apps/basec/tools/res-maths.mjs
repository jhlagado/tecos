// Compare the packed maths with the baseline editor's, bit for bit, over
// arguments across the f32 range. Both images run alone on a bare Z80.
// node tools/res-maths.mjs TECOS [COUNT [SEED]]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {resolve} from 'node:path'
const {createZ80Runtime}=await import(resolve(process.argv[2],'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const count=Number(process.argv[3]??700)
const X=0xe000,Y=0xe010
function image(com,map) {
  const s=JSON.parse(read(map)),z=createZ80Runtime({memory:new Uint8Array(65536),startAddress:0},0)
  const m=Buffer.from(z.hardware.memory.buffer),c=z.cpu
  const file=read(com)
  m.set(file,256)
  // The interpreter lies where the loader puts it.
  if(s.EDITMEM)m.set(file.subarray(128*s.RUNREC,128*(s.RUNREC+s.RUNCNT)),s.RUNORG)
  // The maths runs its programs through restart 2, which a run claims.
  if(s.MFRUN)m.set([0xc3,s.MFRUN&255,s.MFRUN>>8],16)
  const hooks={[s.QHOOK]:'quantity',[s.DHOOK]:'division',[s.OHOOK]:'overflow'}
  return {cycles:0,low:0xffff,call(pc,a,x,y=0) {
    m.writeUInt32LE(x,X);m.writeUInt32LE(y,Y)
    m.writeUInt16LE(0xf000,0xdffe)
    Object.assign(c,{pc:s[pc],sp:0xdffe,a,h:X>>8,l:X&255,d:Y>>8,e:Y&255})
    for(let n=0;c.pc!==0xf000;) {
      if(hooks[c.pc])return hooks[c.pc]
      n=z.step().cycles
      this.cycles+=n
      this.low=Math.min(this.low,c.sp)
      if(this.cycles>4e9)throw Error('stuck')
    }
    assert.equal(c.sp,0xe000)
    return m.readUInt32LE(X)
  }}
}
const old=image('build/BASE.COM','build/symbols.json'),now=image('build/packed.com','build/packed.json')
const bits=v=>{const b=Buffer.alloc(4);b.writeFloatLE(v);return b.readUInt32LE()}
let seed=Number(process.argv[4]??1)
const next=()=>(seed=Math.imul(seed,1103515245)+12345>>>0)
// An exponent from LO to HI with random sign and mantissa.
const some=(lo,hi)=>((next()&0x807fffff)|(127+lo+(next()>>>8)%(hi-lo+1))<<23)>>>0
const edges=[0,1,-1,2,-2,0.5,-0.5,3,64,65,-64,-65,63,100,101,1.4142135,1.4142137,0.26794919,0.2679492,
  0.785,0.787,1.5707963,3.1415927,6400,6500,1e6,1e20,3.4e38,1e-20,1.2e-38,88.7,88.8,-87.3,-87.4,-104,1/3].map(bits)
let checked=0,errors=0
const names=['SQR',,'LOG','EXP','COS','SIN','TAN','ATN']
function same(name,pc,a,x,y) {
  const p=old.call(pc,a,x,y),q=now.call(pc,a,x,y)
  assert.equal(q,p,[name,x.toString(16),y?.toString(16)].join(' '))
  checked++
  if(typeof p==='string')errors++
}
for(const a of [0,2,3,4,5,6,7]) {
  for(const x of edges)same(names[a],'MF_FN',a,x)
  for(let i=0;i<count/7;i++)same(names[a],'MF_FN',a,some(-12,a===3?7:i%4?6:30))
  for(let i=0;i<count/28;i++)same(names[a],'MF_FN',a,some(-126,127))
}
for(const x of edges)for(const y of [0,1,-1,2,3,-3,0.5,-0.5,7,64,65,66,-65,-66,1e10].map(bits))same('POW','MF_POW',0,x,y)
for(let i=0;i<count/2;i++)same('POW','MF_POW',0,some(-6,6),i%2?bits((next()>>>9)%41-20):some(-4,3))
const stack=[old,now].map(v=>0xdffe-v.low)
console.log({checked,errors,cycles:now.cycles/old.cycles,stack})
