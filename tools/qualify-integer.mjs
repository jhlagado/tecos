// Exact native INT and signed16 component tests, not BASIC statement coverage.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {floorInteger,signed16,rounded} from './numeric-reference.mjs';
const [root,packet,out,group='all',mutation]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),cases=[];
function add(op,bits,offset=4,sourceOffset=0){bits>>>=0;if(op===0)offset=sourceOffset;let status=0,result;try{result=op===0?rounded(floorInteger(bits)):op===1?signed16(bits)&65535:rounded(BigInt((bits<<16)>>16));}catch(e){if(e.code!=='ILLEGAL QUANTITY')throw e;status=1;}cases.push({op,bits,offset,sourceOffset,status,result});}
const edge=[0,0x80000000,1,0x807fffff,0x800000,0x80800000,0x3f000000,0xbf000000,0x3f800000,0xbf800000,0x3f800001,0xbf800001,0x3fffffff,0xbfffffff,0x47000000,0xc7000000,0x46ffffff,0xc6ffffff,0x47000001,0xc7000001,0x46fffe00,0xc6fffe00,0x4affffff,0xcaffffff,0x4b000000,0xcb000000,0x7f7fffff,0xff7fffff,0x7f800000,0xff800000,0x7fc00000];
for(const b of edge){add(0,b);for(let o=0;o<=6;o++)add(1,b,o);}
for(let e=1;e<=254;e++)for(const sign of [0,0x80000000])for(const fraction of [0,1,0x7fffff]){const b=(sign|(e<<23)|fraction)>>>0;add(0,b);add(1,b);}
let seed=0x1632;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<768;i++){add(0,next());add(1,next(),next()%7);}
for(const n of [-32768,-32767,-1,0,1,32766,32767])for(let o=0;o<=4;o++)add(2,n&65535,o);
for(let i=0;i<512;i++)add(2,next(),next()%5);
for(const bits of edge)for(let sourceOffset=0;sourceOffset<=4;sourceOffset++)for(let offset=0;offset<=6;offset++)add(1,bits,offset,sourceOffset);
for(const n of [-32768,-1,0,1,32767])for(let sourceOffset=0;sourceOffset<=6;sourceOffset++)for(let offset=0;offset<=4;offset++)add(2,n&65535,offset,sourceOffset);
for(const bits of edge)for(let sourceOffset=1;sourceOffset<=4;sourceOffset++)add(0,bits,0,sourceOffset);
let independentVectorSha256;
if(group.startsWith('vectors:')){const raw=readFileSync(group.slice(8));independentVectorSha256=sha(raw);cases.splice(0,cases.length,...JSON.parse(raw).rows);}
else if(group==='promote-positive'||group==='promote-negative'){cases.splice(0);const base=group==='promote-negative'?32768:0;for(let n=base;n<base+32768;n++)add(2,n,n%5);}
else if(group==='floor-slice')cases.splice(0,cases.length,...cases.filter(c=>c.op===0));
else if(group==='smoke')cases.splice(248);else assert.equal(group,'all');
const selectedSource=group==='floor-slice'?'f32floor':'f32int';
let helper=readFileSync(new URL('../src/runtime/f32/'+selectedSource+'.asm',import.meta.url),'utf8');const sourceSha256=sha(Buffer.from(helper)),includeSourceHashes={};
for(const name of ['FLOORENT','FLOOROPS']){const text=readFileSync(new URL('../src/runtime/f32/'+name.toLowerCase()+'.asm',import.meta.url),'utf8');includeSourceHashes[name]=sha(Buffer.from(text));helper=helper.replace('%include "'+name+'.ASM"',text);}
if(group==='floor-slice'){assert.ok(cases.every(c=>c.op===0));helper='F32I16 EQU $0000\nI16F32 EQU $0000\n'+helper+'\nINTEND:\n';}
if(mutation){const changes={negative:['set 0,b        ; discarded fraction','res 0,b        ; discarded fraction'],zero:['FLZERO:\n  ld de,0','FLZERO:\n  ld de,$8000'],limit:['cp 142         ; exponent15 boundary','cp 143         ; exponent15 boundary'],sign:['or b           ; original integer sign','or 0           ; original integer sign']};assert.ok(changes[mutation]);const [before,after]=changes[mutation];assert.ok(helper.includes(before),'mutation applied');helper=helper.replace(before,after);}
const includes={'F32INT.ASM':helper,'ICOUNT.INC':`NCASES EQU ${cases.length}\n`},source=readFileSync(new URL('../test/programs/intrun.asm',import.meta.url),'utf8'),a=h.assemble(source,'INTRUN',includes),b=h.assemble(source,'INTRUN',includes);assert.deepEqual(a.bytes,b.bytes);
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('INTC');assert.ok(tag>=0);const names=['next','promoteCall','floorCall','narrowCall','returned','store','count','op','dest','src','value','stackBase','stackTop','start','kernel','end','quantity'],addr=Object.fromEntries(names.map((n,i)=>[n,bytes.readUInt16LE(tag+4+i*2)]));
const image=h.card(),v=h.volume(image);v.write('INTRUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead,ceiling=m.read(6)|(m.read(7)<<8);
let active=false,index=0,entries=0,loadedHash,caller,minSP=addr.stackTop,callCycle,original;const violations=[],unexpectedReads=[],rows=[];
const snapshot=c=>({ix:c.ix,iy:c.iy,a_prime:c.a_prime,b_prime:c.b_prime,c_prime:c.c_prime,d_prime:c.d_prime,e_prime:c.e_prime,h_prime:c.h_prime,l_prime:c.l_prime,flags_prime:structuredClone(c.flags_prime)});
const kernel=()=>m.pc>=addr.kernel&&m.pc<addr.end;
m.cpu.hardware.memWrite=(p,n)=>{if(active&&m.pc>=256&&m.pc<addr.count){const c=cases[index],len=c?.op===1?2:4,begin=addr.value+(c?.offset??0);if(!((p>=addr.stackBase&&p<addr.stackTop)||(kernel()&&p>=begin&&p<begin+len)||(!kernel()&&p>=addr.count&&p<addr.count+2)))violations.push({pc:m.pc,address:p,value:n});}write(p,n);};
m.cpu.hardware.memRead=p=>{if(active&&kernel()){const c=cases[index],count=c.op===2?2:4;if(p>=addr.value&&p<addr.value+24&&(p<addr.value+(c.sourceOffset??0)||p>=addr.value+(c.sourceOffset??0)+count)){unexpectedReads.push(p);assert.fail('integer helper read beyond input');}assert.ok(p<ceiling,'integer read beyond TPA');}return read(p);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;active=true;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));}
 if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
 if(m.pc===addr.next){const c=cases[index];assert.ok(c);original=Buffer.alloc(8,0xc3);if(c.op===2)original.writeUInt16LE(c.bits&65535,c.sourceOffset??0);else original.writeUInt32LE(c.bits,c.sourceOffset??0);for(let j=0;j<8;j++)write(addr.value+j,original[j]);write(addr.op,c.op);write(addr.src,(addr.value+(c.sourceOffset??0))&255);write(addr.src+1,(addr.value+(c.sourceOffset??0))>>8);write(addr.dest,(addr.value+c.offset)&255);write(addr.dest+1,(addr.value+c.offset)>>8);for(let j=0;j<16;j++){write(addr.value+8+j,0xa0+j);write(addr.stackBase-16+j,0xb0+j);}}
 if([addr.promoteCall,addr.floorCall,addr.narrowCall].includes(m.pc)){caller=snapshot(cpu);callCycle=m.cycles;}
 if(m.pc===addr.returned)assert.deepEqual(snapshot(cpu),caller,'integer public ABI '+index);
 if(m.pc===addr.store){const c=cases[index];assert.equal(cpu.a,c.status,'integer error '+index+' bits='+c.bits.toString(16));const expected=Buffer.from(original);if(!c.status){if(c.op===1)expected.writeUInt16LE(c.result,c.offset);else expected.writeUInt32LE(c.result,c.offset);}const actual=Buffer.from(Array.from({length:8},(_,j)=>m.read(addr.value+j)));assert.deepEqual(actual,expected,'integer result/atomicity '+index+' bits='+c.bits.toString(16));for(let j=0;j<16;j++){assert.equal(m.read(addr.value+8+j),0xa0+j);assert.equal(m.read(addr.stackBase-16+j),0xb0+j);}rows.push({...c,cycles:m.cycles-callCycle});index++;}
 if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('INTRUN',{maxCycles:2000000000});assert.equal(index,cases.length);assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.deepEqual(violations,[]);assert.deepEqual(unexpectedReads,[]);assert.deepEqual(m.violations,[]);
writeFileSync(out,JSON.stringify({pins:h.pins,sourceSha256,selectedSource,includeSourceHashes,fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,group,mutation:mutation??null,independentVectorSha256,cases:cases.length,successfulCases:rows.filter(c=>!c.status).length,quantityErrors:rows.filter(c=>c.status).length,kernelCodeBytes:addr.end-addr.kernel,staticBytes:0,workspaceBytes:0,observedStackBytes:addr.stackTop-minSP,addresses:addr,tpaCeiling:ceiling,minCycles:Math.min(...rows.map(c=>c.cycles)),maxCycles:Math.max(...rows.map(c=>c.cycles)),cycleMetric:'CALL through fixture status entry',cycleAllowance:2000000000,violations,unexpectedReads,rows,stdout,scope:'Native isolated floor/signed16/promotion helpers, host-seeded raw inputs only; not BASIC INT/%/Boolean compilation'},null,2)+'\n');console.log(JSON.stringify({result:'pass',cases:cases.length,kernelCodeBytes:addr.end-addr.kernel,staticBytes:0,workspaceBytes:0,stackBytes:addr.stackTop-minSP}));
