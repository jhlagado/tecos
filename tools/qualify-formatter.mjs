// Native seven-digit text component; no BASIC PRINT/STR$ acceptance claim.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {format} from './numeric-reference.mjs';
const [root,packet,out,group='boundaries',mutation]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),all=new Map();
function add(bits,kind){bits>>>=0;if(all.has(bits))return;let expected,status=0;try{expected=format(bits);}catch(e){if(e.code!=='ILLEGAL QUANTITY')throw e;status=1;}all.set(bits,{bits,kind,expected,status});}
for(const bits of [0,0x3f800000,0xbf800000,0x3dcccccd,0x3c23d70a,0x3a83126f,0x4b189680,0x3f810000,0x3f830000,0x00800000,0x7f7fffff,0x80000000,0x80800000,0xff7fffff,0x49742400,0x4b7fffff,0x4b800000,0x4b800001,0xbc23d70a,0x3c23d709,0x3c23d70b,0x4b18967f,0x4b189681,0x7f800000,0xff800000,0x7fc00000,0xffc00000,0x7f800001,0xff800001,0x007fffff,0x807fffff,1,0x80000001,0x00400000,0x80400000])add(bits,'boundaries');
let seed=0xf032;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<24;i++){add((next()&0x807fffff)>>>0,'boundaries');add(((next()&0x807fffff)|0x7f800000)>>>0,'boundaries');}
for(let exponent=1;exponent<=254;exponent++)for(const sign of [0,0x80000000])for(const fraction of [0,1,0x7fffff])add((sign|(exponent<<23)|fraction)>>>0,sign?'negative':'positive');
for(let i=0;i<512;i++)add(((next()&0x807fffff)|((1+next()%254)<<23))>>>0,'random');
let cases=[...all.values()],independentVectorSha256;if(group.startsWith('vectors:')){const raw=readFileSync(group.slice(8));independentVectorSha256=sha(raw);cases=JSON.parse(raw).rows.map(c=>({...c,status:c.expected===null?1:0}));}else if(group==='smoke')cases=cases.slice(0,12);else if(group!=='all'){assert.ok(['boundaries','positive','negative','random'].includes(group));cases=cases.filter(c=>c.kind===group);}assert.ok(cases.length);
const paths=['src/runtime/f32/decwide.asm','src/runtime/f32/fmtstate.asm','src/runtime/f32/f32fmt.asm'],includes={},sourceHashes={};
for(const path of paths){const name=path.split('/').at(-1).toUpperCase();includes[name]=readFileSync(new URL('../'+path,import.meta.url),'utf8');sourceHashes[path]=sha(Buffer.from(includes[name]));}
if(mutation){
 const changes={
  tie:['and 1          ; exact tie retains','xor 1          ; exact tie retains'],
  zero:['FZEROV:\n  xor a','FZEROV:\n  ld a,$80'],
  notation:['cp 7\n','cp 8\n'],
  preservation:['pop ix\n','pop iy\n'],
  span:['ld b,32        ; owned32-byte span','ld b,128       ; owned32-byte span'],
  atomic:['jp z,TRAP_IQ   ; NaN/infinity not','jp z,FBADIQ    ; NaN/infinity not']
 };
 assert.ok(changes[mutation],'known native formatter mutation');
 const [before,after]=changes[mutation],name='F32FMT.ASM';assert.ok(includes[name].includes(before),'mutation applied');includes[name]=includes[name].replace(before,after);
 if(mutation==='atomic')includes[name]+='\nFBADIQ:\n  ld (FTEXT),a\n  jp TRAP_IQ\n';
}
includes['FCOUNT.INC']=`NCASES EQU ${cases.length}\n`;
const source=readFileSync(new URL('../test/programs/fmtrun.asm',import.meta.url),'utf8'),a=h.assemble(source,'FMTRUN',includes),b=h.assemble(source,'FMTRUN',includes);assert.deepEqual(a.bytes,b.bytes,'two clean native fixture builds');
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('FMTC');assert.ok(tag>=0);const names=['next','call','returned','store','count','value','stackBase','stackTop','start','formatter','table','end','work','text','quantity'];const addr=Object.fromEntries(names.map((n,i)=>[n,bytes.readUInt16LE(tag+4+i*2)]));assert.equal(addr.text-addr.work,112);assert.ok(addr.stackTop+64<addr.work-16);
const image=h.card(),v=h.volume(image);v.write('FMTRUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead,ceiling=m.read(6)|(m.read(7)<<8);assert.ok(addr.work+144<=ceiling);
let active=false,index=0,entries=0,loadedHash,caller,returnedState,minSP=addr.stackTop,callCycle;const violations=[],unexpectedReads=[],rows=[];
const snapshot=cpu=>({ix:cpu.ix,iy:cpu.iy,a_prime:cpu.a_prime,b_prime:cpu.b_prime,c_prime:cpu.c_prime,d_prime:cpu.d_prime,e_prime:cpu.e_prime,h_prime:cpu.h_prime,l_prime:cpu.l_prime,flags_prime:structuredClone(cpu.flags_prime)});
const kernelPC=()=>m.pc>=259&&m.pc<addr.end;
m.cpu.hardware.memWrite=(p,n)=>{if(active&&m.pc>=256&&m.pc<addr.count){const allowed=(p>=addr.work&&p<addr.work+128)||(p>=addr.stackBase&&p<addr.stackTop)||(!kernelPC()&&p>=addr.count&&p<addr.count+2);if(!allowed)violations.push({pc:m.pc,address:p,value:n});}write(p,n);};
m.cpu.hardware.memRead=p=>{if(active&&kernelPC()){if(p>=addr.value&&p<addr.value+20&&p>=addr.value+4){unexpectedReads.push(p);assert.fail('formatter read beyond input4');}if(p>=addr.work-16&&p<addr.work+144&&(p<addr.work||p>=addr.work+128)){unexpectedReads.push(p);assert.fail('formatter read beyond128 workspace');}assert.ok(p<ceiling,'formatter read beyond TPA');}return read(p);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));active=true;}
 if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
 if(m.pc===addr.next){const c=cases[index];assert.ok(c,'native fixture iteration bound');for(let j=0;j<4;j++)write(addr.value+j,(c.bits>>>(8*j))&255);for(let j=0;j<128;j++)write(addr.work+j,0xcc);for(let j=0;j<14;j++)write(addr.text+j,0xc3);for(let j=0;j<16;j++){write(addr.work-16+j,0xa0+j);write(addr.work+128+j,0xb0+j);write(addr.stackBase-16+j,0xd0+j);}returnedState=undefined;}
 if(m.pc===addr.call){caller=snapshot(cpu);callCycle=m.cycles;}
 if(m.pc===addr.returned){assert.deepEqual(snapshot(cpu),caller,'formatter public ABI '+index);returnedState={pointer:cpu.h*256+cpu.l,length:cpu.b};}
 if(m.pc===addr.store){const c=cases[index],status=cpu.a,actual=Buffer.from(Array.from({length:14},(_,j)=>m.read(addr.text+j))),expected=Buffer.alloc(14,0xc3);assert.equal(status,c.status,'formatter status '+index);if(!status){const text=Buffer.from(c.expected,'latin1');assert.ok(text.length>=2&&text.length<=13);text.copy(expected);expected[text.length]=0;assert.deepEqual(returnedState,{pointer:addr.text,length:text.length},'formatter result descriptor '+index);}assert.deepEqual(actual,expected,'formatter exact text/atomicity '+index+' bits='+c.bits.toString(16));const input=(m.read(addr.value)+m.read(addr.value+1)*256+m.read(addr.value+2)*65536+m.read(addr.value+3)*16777216)>>>0;assert.equal(input,c.bits,'source value unchanged');for(let j=0;j<16;j++){assert.equal(m.read(addr.work-16+j),0xa0+j);assert.equal(m.read(addr.work+128+j),0xb0+j);assert.equal(m.read(addr.stackBase-16+j),0xd0+j);}assert.equal(m.read(addr.work+126),0xcc);assert.equal(m.read(addr.work+127),0xcc);rows.push({bits:c.bits,kind:c.kind,status,text:c.expected,length:returnedState?.length,cycles:m.cycles-callCycle});index++;}
 if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('FMTRUN',{maxCycles:2000000000});assert.equal(index,cases.length);assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.deepEqual(violations,[]);assert.deepEqual(unexpectedReads,[]);assert.deepEqual(m.violations,[]);
writeFileSync(out,JSON.stringify({pins:h.pins,group,mutation:mutation??null,independentVectorSha256,sourceHashes,fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,entries,cases:cases.length,successfulCases:rows.filter(r=>!r.status).length,quantityErrors:rows.filter(r=>r.status).length,formatterCodeBytes:addr.table-addr.formatter,constantBytes:addr.end-addr.table,sharedWideCodeBytes:addr.formatter-259,workspaceBytes:128,textBytesIncludedInWorkspace:14,observedStackBytes:addr.stackTop-minSP,addresses:addr,tpaCeiling:ceiling,minCycles:Math.min(...rows.map(r=>r.cycles)),maxCycles:Math.max(...rows.map(r=>r.cycles)),cycleMetric:'fixture CALL through status-hook entry, includes normal XOR or fatal hook',cycleAllowance:2000000000,violations,unexpectedReads,rows,stdout,scope:'Native isolated seven-digit formatter with host-authored raw input values and exact-ratio target oracle under TEC-OS; no BASIC PRINT/STR$ compilation, external runtime or hardware acceptance claim'},null,2)+'\n');console.log(JSON.stringify({cases:cases.length,formatterCodeBytes:addr.table-addr.formatter,constantBytes:addr.end-addr.table,sharedWideCodeBytes:addr.formatter-259,workspaceBytes:128,stackBytes:addr.stackTop-minSP,result:'pass'}));
