// Runs existing released Vea helpers, not Baza and not TEC-OS.
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
import {parseLibrary,linkStudy} from './f32-artifact.mjs';
import {quantize} from './numeric-model.mjs';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
const [libraryPath,emulatorCpu]=process.argv.slice(2);
const {init,execute}=await import(pathToFileURL(resolve(emulatorCpu)));
const lib=parseLibrary(libraryPath),traps=new Map([[11,0x200],[12,0x210],[13,0x220]]);
const ops={add:0x3a,sub:0x3b,mul:0x3c,div:0x3d,cmp:0x3e,i2f:0x3f,u2f:0x40,f2i:0x41,f2u:0x42};
const image=linkStudy(lib,Object.values(ops),traps);
const buf=new DataView(new ArrayBuffer(4));
const bits=x=>{buf.setFloat32(0,x,true);return buf.getUint32(0,true);};
const float=x=>{buf.setUint32(0,x,true);return buf.getFloat32(0,true);};
const min=2**-126,flush=x=>Math.abs(x)<min?(Object.is(x,-0)||x<0?-0:0):x;
function ratio(u){const e=(u>>>23)&255;let n=BigInt((u&0x7fffff)|0x800000),d=1n;if(e===0)return {n:0n,d:1n};const shift=e-127-23;if(shift>=0)n<<=BigInt(shift);else d<<=BigInt(-shift);return {n:u>>>31?-n:n,d};}
function exactArithmetic(op,a,b){
 const x=ratio(a),y=ratio(b);let n,d;
 if(op==='add'||op==='sub'){n=x.n*y.d+(op==='add'?y.n:-y.n)*x.d;d=x.d*y.d;}
 else if(op==='mul'){n=x.n*y.n;d=x.d*y.d;}
 else {n=x.n*y.d;d=x.d*y.n;if(d<0n){n=-n;d=-d;}}
 if(n===0n)return {bits:bits(op==='add'?flush(float(a))+flush(float(b)):op==='sub'?flush(float(a))-flush(float(b)):op==='mul'?flush(float(a))*flush(float(b)):flush(float(a))/flush(float(b)))};
 const sign=n<0n?0x80000000:0,mag=n<0n?-n:n;
 if(mag*(1n<<126n)<d){const scaled=mag<<149n;let q=scaled/d;const rem=scaled%d;if(rem*2n>d||(rem*2n===d&&q%2n))q++;return {bits:(sign+(q>=(1n<<23n)?0x800000:0))>>>0};}
 const q=quantize(n,d,24,'even'),v=Number(q.n)/Number(q.d);return Math.abs(v)>=2**128?{trap:13}:{bits:bits(v)};
}
function expected(op,a,b){
 const x=flush(float(a)),y=flush(float(b));
 if(op==='cmp')return {bits:(x<y?1:0)|(x===y?2:0)};
 if(op==='f2i'){const v=Math.trunc(x);return v<-(2**31)||v>2**31-1?{trap:11}:{bits:v>>>0};}
 if(op==='f2u'){const v=Math.trunc(x);return x<0||v>2**32-1?{trap:11}:{bits:v>>>0};}
 if(op==='i2f')return {bits:bits(a|0)};
 if(op==='u2f')return {bits:bits(a>>>0)};
 if(op==='div'&&y===0)return {trap:12};
 return exactArithmetic(op,a,b);
}
function run(op,a,b,mutation=false){
 const memory=new Uint8Array(image.memory),cpu=init();
 Object.assign(cpu,{pc:image.address(ops[op]),sp:0xf000,d:a>>>24,e:(a>>>16)&255,h:(a>>>8)&255,l:a&255,d_prime:b>>>24,e_prime:(b>>>16)&255,h_prime:(b>>>8)&255,l_prime:b&255,ix:0x4321,iy:0x6543});
 memory[0xf000]=0;memory[0xf001]=1;
 cpu.b=0xA5;cpu.c=0x5A;cpu.b_prime=0xC3;cpu.c_prime=0x3C;cpu.a=0x96;for(const k of Object.keys(cpu.flags))cpu.flags[k]=1;
 if(mutation)memory[image.address(ops[op])]=0xc9;
 const fpBase=image.address(0x36),writes=[];let cycles=0,steps=0,minSp=cpu.sp;
 const cb={mem_read:a=>memory[a&65535],mem_write:(a,v)=>{a&=65535;if(!(a>=fpBase&&a<fpBase+24)&&!(a>=0xef00&&a<0xf002))writes.push(a);memory[a]=v&255;},io_read:()=>{throw Error('unexpected I/O');},io_write:()=>{throw Error('unexpected I/O');}};
 while(cpu.pc!==0x100&&![...traps.values()].includes(cpu.pc)){
  if(++steps>20000)throw Error('helper instruction bound');cycles+=execute(cpu,cb);minSp=Math.min(minSp,cpu.sp);
 }
 if(writes.length||cpu.ix!==0x4321)throw Error('memory/IX corruption '+writes);
 const trap=[...traps].find(([,a])=>a===cpu.pc)?.[0];
 if(trap===undefined&&cpu.sp!==0xf002)throw Error('stack imbalance');
 return {bits:op==='cmp'?(cpu.flags.C?1:0)|(cpu.flags.Z?2:0):((cpu.d*16777216)+(cpu.e<<16)+(cpu.h<<8)+cpu.l)>>>0,trap,cycles,steps,stackBelowEntry:0xf000-minSp,iyPreserved:cpu.iy===0x6543};
}
const cases=[];
for(const op of ['add','sub','mul','div','cmp'])for(const a of [0,-0,1,-1,0.1,1.2,2**24,16777218,min,Math.fround(3.4028234e38)])for(const b of [0,-0,1,-1,0.5,Math.fround(1.0000001192092896)])cases.push({op,a:bits(a),b:bits(b),source:'boundary'});
for(const op of ['f2i','f2u'])for(const a of [-2.75,-0,0,0.5,-32768.5,32767.9,-(2**31),2**31,2**32])cases.push({op,a:bits(a),b:0,source:'conversion'});
for(const op of ['i2f','u2f'])for(const a of [0,1,0xffffffff,16777217,0x80000000,0x7fffffff])cases.push({op,a:a>>>0,b:0,source:'integer'});
let seed=0xbaba17;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<1800;i++){const op=['add','sub','mul','div','cmp'][i%5];const a=((next()&0x807fffff)|((1+next()%254)<<23))>>>0;let b=((next()&0x807fffff)|((1+next()%254)<<23))>>>0;if(i%3===0)b=((b&0x807fffff)|(a&0x7f800000))>>>0;cases.push({op,a,b,source:'seeded-normal'});}
const results=cases.map(c=>{const got=run(c.op,c.a,c.b),want=expected(c.op,c.a,c.b);return {...c,got,want,pass:want.trap?got.trap===want.trap:got.trap===undefined&&got.bits===want.bits};});
// A result comparator must reject deliberately corrupted observations.
const comparatorRejects=results.slice(0,9).filter(r=>r.want.trap?({...r.got,trap:255}).trap!==r.want.trap:({...r.got,bits:r.want.bits^1}).bits!==r.want.bits).length;
const nativeMutants=['add','mul','div'].map(op=>{const a=bits(6),b=bits(2),got=run(op,a,b,true),want=expected(op,a,b);return {op,mutation:'replace helper entry instruction with RET',detected:got.bits!==want.bits||got.trap!==want.trap};});
const domainProbes=[];for(const op of ['add','sub','mul','div','cmp'])for(const a of [0x00400000,0x80400000,0x00000001,0x80000001])for(const b of [bits(0),bits(-0)]){const got=run(op,a,b),want=expected(op,a,b);domainProbes.push({op,a,b,pass:want.trap?got.trap===want.trap:got.trap===undefined&&got.bits===want.bits,got,want});}
const summary={domainProbeCases:domainProbes.length,offDomainDisagreements:domainProbes.filter(x=>!x.pass),nativeMutants,kind:'released-Z80-f32-isolated-emulation',librarySha256:lib.sha256,libraryBytes:lib.fileBytes,emulatorCpuSha256:createHash('sha256').update(readFileSync(emulatorCpu)).digest('hex'),cases:results.length,passed:results.filter(x=>x.pass).length,failures:results.filter(x=>!x.pass).slice(0,30),comparatorCorruptionsRejected:comparatorRejects,coreCodeBytes:image.codeBytes,scratchBytes:image.bssBytes,closure:image.needed.map(n=>({ordinal:n,bytes:lib.blobs.get(n).size,kind:lib.blobs.get(n).kind})),perOperation:Object.fromEntries(Object.keys(ops).map(op=>{const r=results.filter(x=>x.op===op);return [op,{cases:r.length,failures:r.filter(x=>!x.pass).length,minCycles:Math.min(...r.map(x=>x.got.cycles)),maxCycles:Math.max(...r.map(x=>x.got.cycles)),successfulReturns:r.filter(x=>x.got.trap===undefined).length,trapEntries:r.filter(x=>x.got.trap!==undefined).length,minSuccessCycles:Math.min(...r.filter(x=>x.got.trap===undefined).map(x=>x.got.cycles)),maxSuccessCycles:Math.max(...r.filter(x=>x.got.trap===undefined).map(x=>x.got.cycles)),maxStackBelowEntry:Math.max(...r.map(x=>x.got.stackBelowEntry)),iyClobberCases:r.filter(x=>!x.got.iyPreserved).length}];})),limits:'Existing release binary only; no source rebuild/parity proof, no TEC-OS/BDOS, no Baza/native compilation, no historical BASIC oracle, no full emulator suite. Trap entrypoints intercepted before diagnostics. Arithmetic oracle uses exact BigInt ratios, ties-even/subnormal rounding then flush; Math.fround only encodes test inputs and integer conversions; finite normal/zero inputs. Seeded sample is not proof of full arithmetic correctness.'};
console.log(JSON.stringify(summary,null,2));if(summary.failures.length||comparatorRejects!==9||nativeMutants.some(x=>!x.detected))process.exitCode=1;
