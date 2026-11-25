// Native component execution under real TEC-OS; no BASIC compilation claim.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {basename} from 'node:path';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {binary} from './numeric-reference.mjs';
import {arithmeticSchema} from './arithmetic-binding-format.mjs';
const [root,packet,out,variant]=process.argv.slice(2);
const minimal=variant==='minimal',mutation=minimal?null:variant;
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),manifest=JSON.parse(readFileSync(new URL('../test/f32-source.json',import.meta.url)));
const cases=[],ops=['add','sub','mul','div'];
const u32=n=>{const b=Buffer.alloc(4);b.writeUInt32LE(n>>>0);return b;};
function add(op,left,right,offset=4,leftOffset=0){const data=Buffer.concat([u32(left),u32(right)]),actualRight=data.readUInt32LE(offset);left=data.readUInt32LE(leftOffset);let status=0,bits;try{if(op>3)throw Object.assign(new Error(),{code:'ILLEGAL QUANTITY'});bits=binary(ops[op],left,actualRight);}catch(e){status={'ILLEGAL QUANTITY':1,'DIVISION BY ZERO':2,OVERFLOW:3}[e.code];if(!status)throw e;bits=left>>>0;}cases.push({op,left:left>>>0,right:actualRight,offset,leftOffset,data,expectedStatus:status,expectedBits:bits});}
const edges=[0,0x80000000,1,0x80000001,0x7fffff,0x807fffff,0x800000,0x80800000,0x3f800000,0xbf800000,0x3f800001,0x7f7fffff,0x7f800000,0xffc00001];
for(let op=0;op<4;op++)for(const a of edges)for(const b of edges)add(op,a,b);
let seed=0xbaba32;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<640;i++){const a=((next()&0x807fffff)|((1+next()%254)<<23))>>>0,b=((next()&0x807fffff)|((1+next()%254)<<23))>>>0;add(i%4,a,b);}
for(let op=0;op<4;op++)for(let offset=0;offset<4;offset++)for(let i=0;i<8;i++)add(op,next(),next(),offset);
for(let op=0;op<4;op++)for(let leftOffset=1;leftOffset<=4;leftOffset++)for(let i=0;i<8;i++)add(op,next(),next(),0,leftOffset);
for(let op=0;op<4;op++)for(let leftOffset=1;leftOffset<4;leftOffset++)for(let offset=1;offset<4;offset++)for(let i=0;i<2;i++)add(op,next(),next(),offset,leftOffset);
for(const op of [4,5,127,255])add(op,0x3f800000,0x40000000);
for(let op=0;op<4;op++)for(const b of [0x3effffff,0x3f000000,0x3f7fffff,0x3f800001])add(op,0x800000,b);
for(const c of [[0,0x3f800000,0x33800000],[0,0x3f800001,0x33800000],[0,0xbf800000,0xb3800000],[0,0xbf800001,0xb3800000],[0,0x7f7fffff,0x72800000],[0,0x7f7fffff,0x73000000],[2,0x800000,0x3f7ffffe],[2,0x800000,0x3f7fffff],[2,0x80800000,0x3f7ffffe],[2,0x80800000,0x3f7fffff],[3,0x3f800000,0x40400000],[1,0x4b800001,0x4b800000]])add(...c);
const vectors=Buffer.concat(cases.map(c=>Buffer.concat([Buffer.from([c.op,(c.leftOffset<<4)|c.offset]),c.data])));
const includes={},sourceHashes={};let core='';
const modules=manifest.modules.filter(m=>!minimal||/^src\/runtime\/f32\/f03[6-9a-d]\.asm$/.test(m.path));
for(const m of modules){const name=basename(m.path).toUpperCase();includes[name]=readFileSync(new URL('../'+m.path,import.meta.url),'utf8');sourceHashes[m.path]=sha(Buffer.from(includes[name]));core+=`%include "${name}"\n`;}
includes['F32OPER.ASM']=readFileSync(new URL('../src/runtime/f32/f32oper.asm',import.meta.url),'utf8');sourceHashes['src/runtime/f32/f32oper.asm']=sha(Buffer.from(includes['F32OPER.ASM']));
includes['F32LOAD.ASM']=readFileSync(new URL('../src/runtime/f32/f32load.asm',import.meta.url),'utf8');sourceHashes['src/runtime/f32/f32load.asm']=sha(Buffer.from(includes['F32LOAD.ASM']));
includes['FPCORE.INC']=core;includes['F32BIN.ASM']=readFileSync(new URL('../src/runtime/f32/f32bin.asm',import.meta.url),'utf8');
if(mutation){
 const changes={zero:['ld de,0        ; canonical +zero','ld de,$8000    ; canonical +zero'],quantity:['jp z,TRAP_IQ','jp z,TRAP_DIV'],preservation:['pop iy         ; restore public ABI','pop ix         ; restore public ABI']};
 assert.ok(changes[mutation],'known native source mutation');
 const [before,after]=changes[mutation];
 const target=mutation==='preservation'?'F32OPER.ASM':'F32LOAD.ASM';
 assert.ok(includes[target].includes(before),'mutation applied');
 includes[target]=includes[target].replace(before,after);
}
let vectorSource=`NCASES EQU ${cases.length}\nVECTORS:\n`;for(let i=0;i<vectors.length;i+=10)vectorSource+='  DB '+[...vectors.subarray(i,i+10)].map(n=>'$'+n.toString(16).toUpperCase().padStart(2,'0')).join(',')+'\n';includes['VECTORS.INC']=vectorSource;
const source=readFileSync(new URL('../test/programs/f32run.asm',import.meta.url),'utf8'),a=h.assemble(source,'F32RUN',includes),b=h.assemble(source,'F32RUN',includes);assert.deepEqual(a.bytes,b.bytes,'reproducible native fixture builds');
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('F32T');assert.ok(tag>=0);
const names=['call','returned','store','left','results','imageEnd','stackBase','stackTop','scratch','adapter','quantity','division','overflow','narrow','add','sub','mul','div','adapterEnd','vectors'];
const addr=Object.fromEntries(names.map((name,i)=>[name,bytes.readUInt16LE(tag+4+2*i)]));
assert.equal(addr.imageEnd,tag+256);assert.equal(addr.adapter,259+(minimal?arithmeticSchema.core.bytes:manifest.codeBytes)+manifest.scratchBytes,'the adapter follows the core and its scratch');
const image=h.card(),v=h.volume(image);v.write('F32RUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite;
let active=false,entries=0,loadedHash,callState,callCount=0,returned=0,minSP=addr.stackTop;const unexpectedWrites=[],outsideReads=[],trapCounts={quantity:0,division:0,overflow:0,narrow:0};
const snapshot=cpu=>({ix:cpu.ix,iy:cpu.iy,a_prime:cpu.a_prime,b_prime:cpu.b_prime,c_prime:cpu.c_prime,d_prime:cpu.d_prime,e_prime:cpu.e_prime,h_prime:cpu.h_prime,l_prime:cpu.l_prime,flags_prime:structuredClone(cpu.flags_prime)});
const codeEnd=addr.narrow+4,ownedPC=()=>m.pc>=256&&m.pc<codeEnd;
const permitted=p=>(p>=addr.scratch&&p<addr.scratch+24)||(p>=addr.left-8&&p<addr.left+8)||(p>=addr.results&&p<addr.results+cases.length*9)||(p>=addr.stackBase&&p<addr.stackTop);
m.cpu.hardware.memWrite=(p,n)=>{if(active&&ownedPC()&&!permitted(p))unexpectedWrites.push({pc:m.pc,address:p,value:n});write(p,n);};
const read=m.cpu.hardware.memRead;m.cpu.hardware.memRead=p=>{if(active&&ownedPC()&&p>=(m.read(6)|(m.read(7)<<8)))outsideReads.push(p);return read(p);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));for(let i=0;i<16;i++)write(addr.stackBase-16+i,0xa0+i);active=true;}
 if(active){if(ownedPC()&&cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);if(m.pc===addr.call){callCount++;callState=snapshot(cpu);}if(m.pc===addr.returned){assert.deepEqual(snapshot(cpu),callState,'public ABI preserved');returned++;}for(const name of Object.keys(trapCounts))if(m.pc===addr[name])trapCounts[name]++;if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('F32RUN');assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.equal(callCount,cases.length);assert.equal(returned,cases.filter(c=>!c.expectedStatus).length);assert.deepEqual(unexpectedWrites,[]);assert.deepEqual(outsideReads,[]);assert.deepEqual(m.violations,[]);
for(let i=0;i<16;i++)assert.equal(m.read(addr.stackBase-16+i),0xa0+i,'stack guard');
const rows=cases.map((c,i)=>{const p=addr.results+i*9,status=m.read(p),observed=Buffer.from(Array.from({length:8},(_,j)=>m.read(p+1+j))),bits=observed.readUInt32LE(c.leftOffset),expected=Buffer.from(c.data);if(!c.expectedStatus)expected.writeUInt32LE(c.expectedBits,c.leftOffset);assert.deepEqual(observed,expected,"whole operand buffer/atomicity "+i);assert.equal(status,c.expectedStatus,'error '+i);assert.equal(bits,c.expectedBits,'result/atomicity '+i);const {data,...row}=c;return{...row,status,bits};});
writeFileSync(out,JSON.stringify({pins:h.pins,minimal,mutation,sourceHashes,adapterSourceSha256:sha(Buffer.from(includes['F32BIN.ASM'])),fixtureSourceSha256:sha(Buffer.from(source)),vectorsSha256:sha(vectors),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,entries,cases:cases.length,successfulReturns:returned,trapCounts,adapterBytes:addr.adapterEnd-addr.adapter,extraStaticBytes:0,coreCodeBytes:minimal?arithmeticSchema.core.bytes:manifest.codeBytes,coreScratchBytes:24,observedStackBytes:addr.stackTop-minSP,addresses:addr,unexpectedWrites,outsideReads,stdout,rows,scope:'Actual native component under TEC-OS with fixture trap hooks; no BASIC compilation, decimal/display, floor conversion or generated-program diagnostics claim'},null,2)+'\n');
console.log(JSON.stringify({cases:cases.length,successfulReturns:returned,trapCounts,adapterBytes:addr.adapterEnd-addr.adapter,stackBytes:addr.stackTop-minSP,result:'pass'}));
