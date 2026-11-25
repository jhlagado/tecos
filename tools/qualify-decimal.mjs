// Native counted decimal conversion component; no BASIC compilation claim.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {parseDecimal} from './numeric-reference.mjs';
const [root,packet,out,group='all',mutation]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),cases=[];
function add(text,mode=0,label='contract'){
 const input=Buffer.isBuffer(text)?text:Buffer.from(text,'latin1');assert.ok(input.length<=255);
 let normalized='',positions=[];for(let i=0;i<input.length;i++){let c=input[i];if(c===32||c===9&&(mode&2))continue;if(mode&1){if(c===170)c=43;if(c===171)c=45;}positions.push(i);normalized+=String.fromCharCode(c);}
 const prefix=normalized.match(/^[+-]?(?:\d*(?:\.\d*)?)(?:E[+-]?\d*)?/)?.[0]??'',cursor=positions[prefix.length]??input.length;let status=0,bits;
 try{bits=parseDecimal(normalized,{prefix:true});}catch(e){if(e.code!=='OVERFLOW')throw e;status=1;}
 cases.push({input,mode,label,cursor,remaining:input.length-cursor,status,bits});
}
for(const x of ['0','1','2','-1','.1','1E2','1E-2','16777217','1.000000059604644775390625','1.000000059604644775390626','3.4028235E38','1E-38'])add(x);
for(const x of ['', '+','-','.', '-.', 'E2','+E-2','   ','X','NaN','1e2','1E+','1E-','1E++2','1.2.3','  + 1 . 2 E - 1 X','-0E9999999999999999','1E999999999999','1E-999999999999','16777219','-16777217','-.001','1E39','9E-40','1E1000X','1\0JUNK'])add(x);
for(const x of ['\t1','1\t2','1 E\t- 2','1E\xab2','\xab.5','1E\xaa2'])for(const mode of [0,1,2,3])add(x,mode,'source/runtime lexical options');
const threshold=((1n<<24n)-1n)*5n**150n;
for(const n of [threshold-1n,threshold,threshold+1n])for(const sign of ['','-'])add(sign+n+'E-150',0,'smallest-normal rounding boundary');
add((5n**126n)+'E-126',0,'exact smallest normal');
const top=(1n<<128n)-(1n<<103n);
for(const n of [top-1n,top,top+1n])for(const sign of ['','-'])add(sign+n,0,'overflow rounding boundary');
for(const x of ['0'.repeat(255),'9'.repeat(255),'0'.repeat(254)+'1','1'+'0'.repeat(248)+'E-249','.'+'1'.repeat(247)+'E-39','1'+'0'.repeat(248)+'E-287',' 1'+' '.repeat(253)])add(x,0,'counted255-byte boundary');
for(const x of ['1E32768','1E-32768','1E65536','1E-65536','1E327680','1E-327680'])add(x,0,'exponent saturation boundary');
let seed=0xdec032;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
for(let i=0;i<80;i++){const n=1+next()%180;let digits=String(1+next()%9);for(let j=1;j<n;j++)digits+=String(next()%10);const exponent=-n+(next()%81)-40;add((next()&1?'-':'')+digits+'E'+exponent,0,'seeded exact-ratio decimal');}
if(group==='smoke')cases.splice(12);else assert.equal(group,'all');
const paths=['decstate','decwide','decparse','decf32'],includes={},sourceHashes={};
for(const name of paths){const path='src/runtime/f32/'+name+'.asm';includes[name.toUpperCase()+'.ASM']=readFileSync(new URL('../'+path,import.meta.url),'utf8');sourceHashes[path]=sha(Buffer.from(includes[name.toUpperCase()+'.ASM']));}
if(mutation){
 const changes={span:['DECF32.ASM','ld hl,31','ld hl,23'],tie:['DECF32.ASM','and 1          ; exact tie: keep even','xor 1          ; exact tie: keep even'],zero:['DECF32.ASM','ld de,0\n','ld de,$8000\n'],counted:['DECPARSE.ASM','ret z          ; cannot read beyond','nop            ; cannot read beyond'],preservation:['DECF32.ASM','pop ix\n','pop iy\n'],atomic:['DECF32.ASM','DFOV:\n  jp TRAP_FOV','DFOV:\n  ld bc,(DRESULT)\n  xor a\n  ld (bc),a\n  jp TRAP_FOV']};
 assert.ok(changes[mutation],'known native decimal mutation');
 const [name,before,after]=changes[mutation];assert.ok(includes[name].includes(before),'mutation applied');includes[name]=includes[name].replace(before,after);
}
for(const name of paths)sourceHashes['src/runtime/f32/'+name+'.asm']=sha(Buffer.from(includes[name.toUpperCase()+'.ASM']));
includes['DCOUNT.INC']=`NCASES EQU ${cases.length}\n`;
const source=readFileSync(new URL('../test/programs/decrun.asm',import.meta.url),'utf8'),a=h.assemble(source,'DECRUN',includes),b=h.assemble(source,'DECRUN',includes);assert.deepEqual(a.bytes,b.bytes,'two native fixture builds');
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('DPRS');assert.ok(tag>=0);const names=['next','call','returned','store','length','mode','text','output','stackBase','stackTop','start','kernelEnd','overflow','invariant','work'];const addr=Object.fromEntries(names.map((k,i)=>[k,bytes.readUInt16LE(tag+4+i*2)]));assert.ok(addr.stackTop+32<addr.work-16);
const image=h.card(),v=h.volume(image);v.write('DECRUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite,ceiling=m.read(6)|(m.read(7)<<8);assert.ok(addr.work+416<=ceiling);
let active=false,index=0,entries=0,loadedHash,caller,returnedState,minSP=addr.stackTop,callCycle;const violations=[],unexpectedReads=[],rows=[];
const snapshot=cpu=>({ix:cpu.ix,iy:cpu.iy,a_prime:cpu.a_prime,b_prime:cpu.b_prime,c_prime:cpu.c_prime,d_prime:cpu.d_prime,e_prime:cpu.e_prime,h_prime:cpu.h_prime,l_prime:cpu.l_prime,flags_prime:structuredClone(cpu.flags_prime)});
const output=()=>Buffer.from(Array.from({length:4},(_,i)=>m.read(addr.output+i)));
const kernelPC=()=>m.pc>=259&&m.pc<addr.kernelEnd;
const allowed=p=>(p>=addr.work&&p<addr.work+400)||(p>=addr.output&&p<addr.output+4)||(p>=addr.stackBase&&p<addr.stackTop)||(p>=addr.length-2&&p<addr.mode+1&&!kernelPC());
m.cpu.hardware.memWrite=(p,n)=>{if(active&&m.pc>=256&&m.pc<addr.length-2&&!allowed(p))violations.push({pc:m.pc,address:p,value:n});write(p,n);};
const read=m.cpu.hardware.memRead;
m.cpu.hardware.memRead=p=>{
 if(active&&kernelPC()){
  if(p>=addr.text&&p<addr.text+256&&p>=addr.text+cases[index].input.length){unexpectedReads.push({pc:m.pc,address:p});assert.fail('kernel read beyond counted input');}
  if(p>=addr.work-16&&p<addr.work+416&&(p<addr.work||p>=addr.work+400)){unexpectedReads.push({pc:m.pc,address:p});assert.fail('kernel read beyond400byte workspace');}
  assert.ok(p<ceiling,'kernel read beyond TPA');
 }
 return read(p);
};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));active=true;}
 if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
 if(m.pc===addr.next){const c=cases[index];assert.ok(c,'native iteration bound');write(addr.length,c.input.length);write(addr.mode,c.mode);for(let j=0;j<256;j++)write(addr.text+j,c.input[j]??0xa5);for(let j=0;j<4;j++)write(addr.output+j,0xc3);for(let j=0;j<400;j++)write(addr.work+j,0xcc);for(let j=0;j<16;j++){write(addr.work-16+j,0xa0+j);write(addr.work+400+j,0xb0+j);write(addr.stackBase-16+j,0xd0+j);}returnedState=undefined;}
 if(m.pc===addr.call){caller=snapshot(cpu);callCycle=m.cycles;}
 if(m.pc===addr.returned){assert.deepEqual(snapshot(cpu),caller,'public parser ABI '+index);returnedState={cursor:cpu.h*256+cpu.l-addr.text,remaining:cpu.b};}
 if(m.pc===addr.store){const c=cases[index],status=cpu.a,bits=output().readUInt32LE();assert.equal(status,c.status,'status '+index+' '+c.label);if(!status){assert.equal(bits,c.bits,'rounded bits '+index+' '+c.input.toString('latin1'));assert.deepEqual(returnedState,{cursor:c.cursor,remaining:c.remaining},'consumed prefix '+index);}else assert.equal(bits,0xc3c3c3c3,'atomic overflow '+index);assert.deepEqual(Buffer.from(Array.from({length:c.input.length},(_,j)=>m.read(addr.text+j))),c.input,'input read-only');for(let j=0;j<16;j++){assert.equal(m.read(addr.work-16+j),0xa0+j);assert.equal(m.read(addr.work+400+j),0xb0+j);assert.equal(m.read(addr.stackBase-16+j),0xd0+j);}rows.push({label:c.label,inputHex:c.input.toString('hex'),mode:c.mode,status,bits,expectedBits:c.bits,cursor:returnedState?.cursor,remaining:returnedState?.remaining,cycles:m.cycles-callCycle});index++;}
 if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('DECRUN',{maxCycles:2000000000});assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.equal(index,cases.length);assert.deepEqual(violations,[]);assert.deepEqual(unexpectedReads,[]);assert.deepEqual(m.violations,[]);
writeFileSync(out,JSON.stringify({pins:h.pins,group,mutation,sourceHashes,fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,entries,cases:cases.length,kernelCodeBytes:addr.kernelEnd-259,kernelSha256:sha(bytes.subarray(3,addr.kernelEnd-256)),addresses:addr,tpaCeiling:ceiling,workspaceBytes:400,observedStackBytes:addr.stackTop-minSP,successfulCases:rows.filter(r=>!r.status).length,overflowCases:rows.filter(r=>r.status===1).length,minCycles:Math.min(...rows.map(r=>r.cycles)),maxCycles:Math.max(...rows.map(r=>r.cycles)),violations,unexpectedReads,rows,stdout,cycleAllowance:2000000000,cycleMetric:"native fixture CALL through status-hook entry; includes4T normal XOR or17T fatal hook; not latencySLA",scope:'Native counted prefix conversion component with host-authored input data and exact-ratio oracle under TEC-OS; no BASIC expression/INPUT/READ/VAL compilation or generated-program diagnostics qualification'},null,2)+'\n');console.log(JSON.stringify({cases:cases.length,kernelCodeBytes:addr.kernelEnd-259,kernelSha256:sha(bytes.subarray(3,addr.kernelEnd-256)),addresses:addr,tpaCeiling:ceiling,workspaceBytes:400,stackBytes:addr.stackTop-minSP,result:'pass'}));
