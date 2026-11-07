// Native unary component qualification; no BASIC expression coverage claim.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {canonical} from './numeric-reference.mjs';
const [root,packet,out,mode]=process.argv.slice(2);
const mutation=mode?.startsWith('vectors:')?null:mode;
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),cases=[];
function add(op,bits,offset=0){bits>>>=0;let status=0,result;try{if(op>2)throw Object.assign(new Error('invalid op'),{code:'ILLEGAL QUANTITY'});const b=canonical(bits);result=op===0?(b?(b^0x80000000)>>>0:0):op===1?(b&0x7fffffff):b?((b&0x80000000)|0x3f800000)>>>0:0;}catch(e){assert.equal(e.code,'ILLEGAL QUANTITY');status=1;result=bits;}cases.push({op,bits,offset,status,result});}
for(let e=0;e<256;e++)for(const s of [0,0x80000000])for(const f of [0,1,0x3fffff,0x7fffff])for(let op=0;op<3;op++)add(op,(s|(e<<23)|f)>>>0,(e+op)%5);
let seed=0x51232;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<1024;i++)add(i%3,next(),i%5);
for(const op of [3,4,127,255])for(const bits of [0,0x3f800000,0xffc00001])for(let offset=0;offset<5;offset++)add(op,bits,offset);
let independentVectorSha256;
if(mode?.startsWith('vectors:')){const raw=readFileSync(mode.slice(8));independentVectorSha256=sha(raw);cases.splice(0,cases.length,...JSON.parse(raw).rows);assert.ok(cases.length>0);}
let helper=readFileSync(new URL('../src/runtime/f32/f32una.asm',import.meta.url),'utf8');const sourceSha256=sha(Buffer.from(helper));
if(mutation){const changes={zero:['jr z,FUSTORE\n  ld a,d','jr nz,FUSTORE\n  ld a,d'],sign:['set 7,d        ; negative one','res 7,d        ; negative one'],operation:['cp 3           ; internal operation id','cp 4           ; internal operation id'],preservation:['ret\n\nUNAEND:','ld ix,0\n  ret\n\nUNAEND:']};assert.ok(changes[mutation]);const [before,after]=changes[mutation];assert.ok(helper.includes(before),'mutation applied');helper=helper.replace(before,after);}
const loader=readFileSync(new URL('../src/runtime/f32/f32bin.asm',import.meta.url),'utf8'),includes={'F32UNA.ASM':helper,'F32BIN.ASM':loader,'UCOUNT.INC':`NCASES EQU ${cases.length}\n`},source=readFileSync(new URL('../test/programs/unarun.asm',import.meta.url),'utf8'),a=h.assemble(source,'UNARUN',includes),b=h.assemble(source,'UNARUN',includes);assert.deepEqual(a.bytes,b.bytes,'reproducible native builds');
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('UNAC');assert.ok(tag>=0);const names=['next','call','returned','store','count','op','src','value','stackBase','stackTop','start','kernel','end','loader','loaderEnd','quantity'],addr=Object.fromEntries(names.map((n,i)=>[n,bytes.readUInt16LE(tag+4+i*2)]));
const image=h.card(),v=h.volume(image);v.write('UNARUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead;
let active=false,index=0,entries=0,loadedHash,caller,minSP=addr.stackTop,callCycle,original,ceiling,operandReads=0;const violations=[],unexpectedReads=[],rows=[];
const snapshot=c=>({ix:c.ix,iy:c.iy,a_prime:c.a_prime,b_prime:c.b_prime,c_prime:c.c_prime,d_prime:c.d_prime,e_prime:c.e_prime,h_prime:c.h_prime,l_prime:c.l_prime,flags_prime:structuredClone(c.flags_prime)});
const kernel=()=>m.pc>=addr.kernel&&m.pc<addr.loaderEnd;
m.cpu.hardware.memWrite=(p,n)=>{if(active&&m.pc>=256&&m.pc<addr.count){const c=cases[index],begin=addr.value+(c?.offset??0);if(!((p>=addr.stackBase&&p<addr.stackTop)||(kernel()&&p>=begin&&p<begin+4)||(!kernel()&&p>=addr.count&&p<addr.count+2)))violations.push({pc:m.pc,address:p,value:n});}write(p,n);};
m.cpu.hardware.memRead=p=>{if(active&&kernel()){const c=cases[index];if(p>=addr.value&&p<addr.value+8){operandReads++;assert.ok(c.op<3,'invalid operation must not read operand');}if(p>=addr.value&&p<addr.value+24&&(p<addr.value+c.offset||p>=addr.value+c.offset+4)){unexpectedReads.push(p);assert.fail('read beyond four-byte operand');}assert.ok(p<ceiling,'read beyond TPA');}return read(p);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;active=true;ceiling=m.read(6)|(m.read(7)<<8);loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));}
if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
if(m.pc===addr.next){operandReads=0;const c=cases[index];assert.ok(c);original=Buffer.alloc(8,0xc3);original.writeUInt32LE(c.bits,c.offset);for(let j=0;j<8;j++)write(addr.value+j,original[j]);write(addr.op,c.op);write(addr.src,(addr.value+c.offset)&255);write(addr.src+1,(addr.value+c.offset)>>8);for(let j=0;j<16;j++){write(addr.value+8+j,0xa0+j);write(addr.stackBase-16+j,0xb0+j);}}
if(m.pc===addr.call){caller=snapshot(cpu);callCycle=m.cycles;}
if(m.pc===addr.returned)assert.deepEqual(snapshot(cpu),caller,'public ABI '+index);
if(m.pc===addr.store){const c=cases[index];assert.equal(cpu.a,c.status,'error '+index);assert.equal(operandReads,c.op<3?4:0,'exact operand read count '+index);const expected=Buffer.from(original);if(!c.status)expected.writeUInt32LE(c.result,c.offset);const actual=Buffer.from(Array.from({length:8},(_,j)=>m.read(addr.value+j)));assert.deepEqual(actual,expected,'result/atomicity '+index);for(let j=0;j<16;j++){assert.equal(m.read(addr.value+8+j),0xa0+j);assert.equal(m.read(addr.stackBase-16+j),0xb0+j);}rows.push({...c,cycles:m.cycles-callCycle});index++;}
if(m.pc===0)active=false;}return step();};
const stdout=m.command('UNARUN',{maxCycles:2000000000});assert.equal(index,cases.length);assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.deepEqual(violations,[]);assert.deepEqual(unexpectedReads,[]);assert.deepEqual(m.violations,[]);
writeFileSync(out,JSON.stringify({pins:h.pins,independentVectorSha256,sourceSha256,loaderSourceSha256:sha(Buffer.from(loader)),fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,mutation:mutation??null,cases:cases.length,successfulCases:rows.filter(c=>!c.status).length,quantityErrors:rows.filter(c=>c.status).length,kernelCodeBytes:addr.end-addr.kernel,fixtureLoaderModuleBytes:addr.loaderEnd-addr.loader,staticBytes:0,workspaceBytes:0,observedStackBytes:addr.stackTop-minSP,addresses:addr,tpaCeiling:ceiling,minCycles:Math.min(...rows.map(c=>c.cycles)),maxCycles:Math.max(...rows.map(c=>c.cycles)),cycleMetric:'CALL through fixture status entry',violations,unexpectedReads,rows,stdout,scope:'Native isolated negate/ABS/SGN and shared canonical loader. No BASIC expression integration or coverage credit; compiler binary unchanged. Fixture includes whole existing arithmetic adapter with unreachable arithmetic entries trapped, not an output link recommendation.'},null,2)+'\n');console.log(JSON.stringify({result:'pass',cases:cases.length,kernelCodeBytes:addr.end-addr.kernel,staticBytes:0,workspaceBytes:0,stackBytes:addr.stackTop-minSP}));
