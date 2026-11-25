// Private conversion work helpers; native component tests, not BASIC execution.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),mask=(1n<<1024n)-1n,cases=[];
const encode=n=>Buffer.from((n&mask).toString(16).padStart(256,'0'),'hex').reverse();
const decode=b=>BigInt('0x'+Buffer.from(b).reverse().toString('hex'));
const add=(op,a,b=0n,param=0)=>{let x=a,y=b,carry,zero,bits;
 if(op===0)x=0n;
 if(op===1)y=x;
 if(op===2){const p=x*10n+BigInt(param);x=p&mask;carry=p>mask;}
 if(op===3){carry=false;for(let i=0;i<param;i++){carry=!!(x&(1n<<1023n));x=(x<<1n)&mask;if(carry)break;}}
 if(op===4){carry=!!(x&1n);x>>=1n;}
 if(op===5){carry=x<y;zero=x===y;}
 if(op===6){carry=x<y;x=(x-y)&mask;}
 if(op===7)bits=x===0n?0:x.toString(2).length;
 if(op>=8){const spanMask=(1n<<BigInt(param*8))-1n,lo=a&spanMask,ro=b&spanMask,hi=a&~spanMask;
  if(op===8){carry=!!(lo&1n);x=hi|(lo>>1n);}
  if(op===9){carry=lo<ro;zero=lo===ro;}
  if(op===10){carry=lo<ro;x=hi|((lo-ro)&spanMask);}
  if(op>=11&&op<=13){let part=lo;carry=false;const count=op===11?7:op===12?0:149;for(let j=0;j<count;j++){carry=!!(part&(1n<<BigInt(param*8-1)));part=(part<<1n)&spanMask;if(carry)break;}x=hi|part;}
 }
 if(op>=14){const spanMask=(1n<<BigInt(param*8))-1n,part=(a&spanMask)*10n+BigInt(op===14?9:op===15?0:1);carry=part>spanMask;x=(a&~spanMask)|(part&spanMask);}
 cases.push({op,param,a,b,x,y,carry,zero,bits});};
const edge=[0n,1n,255n,256n,1n<<127n,1n<<255n,1n<<1023n,mask,(1n<<1023n)-1n,BigInt('0x'+'aa'.repeat(128)),10n**254n-1n];
for(let op=0;op<8;op++)for(const[i,a]of edge.entries()){if(op===2)for(const digit of [0,1,9])add(op,a,edge[(i+op)%edge.length],digit);else if(op===3)for(const count of [0,1,7,8,127,128,149,255])add(op,a,0n,count);else add(op,a,edge[(i+op)%edge.length]);}
for(const a of edge){add(5,a,a);add(6,a,a);}
let seed=0xdec128;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
const big=()=>{let n=0n;for(let j=0;j<32;j++)n=(n<<32n)|BigInt(next());return n;};
for(let i=0;i<160;i++)add(i%8,big(),big(),i%8===2?next()%10:next()%256);
for(let width=1;width<=128;width++)for(const op of [8,9,10,11,12,13,14,15,16])add(op,big(),big(),width);
const source=readFileSync(new URL('../test/programs/decwrun.asm',import.meta.url),'utf8'),helper=readFileSync(new URL('../src/runtime/f32/decwide.asm',import.meta.url),'utf8'),includes={'DECWIDE.ASM':helper,'DCOUNT.INC':`NCASES EQU ${cases.length}\n`};
const a=h.assemble(source,'DECWRUN',includes),b=h.assemble(source,'DECWRUN',includes);assert.deepEqual(a.bytes,b.bytes);
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('DWID');assert.ok(tag>=0);const names=['next','call','returned','op','param','left','right','stackBase','stackTop','start','zero','bits'];const addr=Object.fromEntries(names.map((k,i)=>[k,bytes.readUInt16LE(tag+4+i*2)]));
const image=h.card(),v=h.volume(image);v.write('DECWRUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite;
let active=false,index=0,entries=0,loadedHash,caller,callerC,minSP=addr.stackTop;const violations=[],rows=[];
const snapshot=cpu=>({ix:cpu.ix,iy:cpu.iy,a_prime:cpu.a_prime,b_prime:cpu.b_prime,c_prime:cpu.c_prime,d_prime:cpu.d_prime,e_prime:cpu.e_prime,h_prime:cpu.h_prime,l_prime:cpu.l_prime,flags_prime:structuredClone(cpu.flags_prime)});
const buffer=p=>Buffer.from(Array.from({length:128},(_,i)=>m.read(p+i)));
const allowed=p=>(p>=addr.left&&p<addr.right+128)||(p>=addr.stackBase&&p<addr.stackTop)||(p>=addr.op-2&&p<addr.left);
m.cpu.hardware.memWrite=(p,n)=>{if(active&&m.pc>=256&&m.pc<addr.op-2&&!allowed(p))violations.push({pc:m.pc,address:p,value:n});write(p,n);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));for(let j=0;j<16;j++)write(addr.stackBase-16+j,0xa0+j);active=true;}
 if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
 if(m.pc===addr.next){const c=cases[index];assert.ok(c,'native fixture must not overrun vectors');write(addr.op,c.op);write(addr.param,c.param);const x=encode(c.a),y=encode(c.b);for(let j=0;j<128;j++){write(addr.left+j,x[j]);write(addr.right+j,y[j]);}}
 if(m.pc===addr.call){caller=snapshot(cpu);callerC=cpu.c;}
 if(m.pc===addr.returned){const c=cases[index],actual=snapshot(cpu);if(c.op===2||c.op>=14)actual.ix=caller.ix;assert.deepEqual(actual,caller,'private register contract '+index);if(c.op===4||c.op===8)assert.equal(cpu.c,callerC,'right shift preserves C');assert.equal(decode(buffer(addr.left)),c.x,'left '+index);assert.equal(decode(buffer(addr.right)),c.y,'right '+index);if(c.carry!==undefined)assert.equal(!!cpu.flags.C,c.carry,'carry '+index);if(c.zero!==undefined)assert.equal(!!cpu.flags.Z,c.zero,'zero '+index);if(c.bits!==undefined)assert.equal(cpu.b*256+cpu.c,c.bits,'bit length '+index);rows.push({op:c.op,param:c.param,leftHex:encode(c.a).toString('hex'),rightHex:encode(c.b).toString('hex'),carry:cpu.flags.C,zero:cpu.flags.Z,bc:cpu.b*256+cpu.c});index++;}
 if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('DECWRUN');assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.equal(index,cases.length);assert.deepEqual(violations,[]);assert.deepEqual(m.violations,[]);for(let j=0;j<16;j++)assert.equal(m.read(addr.stackBase-16+j),0xa0+j);
writeFileSync(out,JSON.stringify({pins:h.pins,helperSourceSha256:sha(Buffer.from(helper)),fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,entries,cases:cases.length,helperCodeBytes:addr.start-259,addresses:addr,tpaCeiling:m.read(6)|(m.read(7)<<8),extraStaticBytes:0,bufferBytes:128,observedStackBytes:addr.stackTop-minSP,violations,rows,stdout,scope:'Host-authored input data seeded at native fixture iteration; actual native helper dispatch/results under TEC-OS; no decimal parsing or BASIC qualification yet'},null,2)+'\n');console.log(JSON.stringify({cases:cases.length,helperCodeBytes:addr.start-259,stackBytes:addr.stackTop-minSP,result:'pass'}));
