// Native component tests: host code supplies edit records and checks state;
// all index arithmetic, searches and overlap copies execute on the Z80.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out]=process.argv.slice(2);await checkAssemblyStyle(root);
const h=await createHarness(root,packet),source=readFileSync(new URL('../test/programs/nindex.asm',import.meta.url),'utf8'),library=readFileSync(new URL('../src/normal.asm',import.meta.url),'utf8');
const native=h.assemble(source,'NINDEX',{'NORMAL.ASM':library}),repeat=h.assemble(source,'NINDEX',{'NORMAL.ASM':library});assert.deepEqual(native.bytes,repeat.bytes);
const tag=Buffer.from(native.bytes).indexOf('BZNI');assert.ok(tag>0);const labels=['MAIN','TICK','CHECK','INPUT','MODE','NBASE','NEND','NLIMIT','NENTRY','CAP'];const a=Object.fromEntries(labels.map((n,i)=>[n,native.bytes[tag+4+i*2]|native.bytes[tag+5+i*2]<<8]));
const record=(line,seed=0)=>Buffer.from([line&255,line>>8,seed&255,seed>>8&255,seed>>16&255,seed*17&127,seed*19&255,seed>>3&255]);
let rng=0x819325;const random=()=>{rng=(Math.imul(rng,1664525)+1013904223)>>>0;return rng;};
const fixtures=[{id:"inverted-initialization",capacity:-1,edits:[]}];
for(const capacity of [0,7,8,15,16,64])fixtures.push({id:'capacity-'+capacity,capacity,edits:[[1,record(20,1)],[1,record(10,2)],[1,record(30,3)],[1,record(20,4)],[0,record(20)],[0,record(99)],[1,record(0,0xffffff)],[1,record(63999,0xabcdef)],[1,record(64000)],[2,record(1)],[255,record(2)]]});
fixtures.push({id:'unsigned-order-replace-delete',capacity:80,edits:[0,1,255,256,32767,32768,63999].reverse().map((n,i)=>[1,record(n,i+1)]).concat([[1,record(32768,0xffffff)],[0,record(0)],[0,record(63999)],[0,record(256)],[0,record(256)]])});
fixtures.push({id:'seeded-edit-stream',capacity:512,edits:Array.from({length:1200},()=>[random()%4?1:0,record(random()%100,random())])});
fixtures.push({id:'reverse-2048-lines',capacity:16384,edits:Array.from({length:2048},(_,i)=>[1,record(2047-i,i*65793)]).concat([[1,record(3000)],[1,record(1024,0xffffff)],[0,record(0)],[1,record(3000,0x123456)]])});
const rows=[];
for(const f of fixtures){
 const m=h.boot(Uint8Array.from(native.image));m.type('NINDEX\r');m.runUntil(()=>m.pc===a.MAIN,20000000,'native component entry');
 const word=(p,v)=>{m.write(p,v&255);m.write(p+1,v>>8);},readWord=p=>m.read(p)|(m.read(p+1)<<8);word(a.CAP,0x4000+f.capacity);
 m.runUntil(()=>m.pc===a.TICK,10000,'native index initialization');assert.equal(m.cpu.cpu.a,f.capacity<0?1:0);assert.equal(m.cpu.cpu.flags.C,f.capacity<0?1:0);
 if(f.capacity<0){for(const key of ['NBASE','NEND','NLIMIT'])assert.equal(readWord(a[key]),0,'refused init leaves state unchanged');rows.push({id:f.id,initializationRefused:true,edits:0});continue;}
 const expected=new Map(),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead,badWrites=[],badReads=[];
 const canary=Uint8Array.from({length:16},(_,i)=>0xa0+i);for(let i=0;i<16;i++){m.write(0x3ff0+i,canary[i]);m.write(0x4000+f.capacity+i,canary[i]);}
 m.cpu.hardware.memWrite=(p,v)=>{if(!(p>=a.NBASE&&p<a.NENTRY+8)&&!(p>=0x3000&&p<0x3100)&&!(p>=0x4000&&p<0x4000+f.capacity))badWrites.push({pc:m.pc,address:p});write(p,v);};
 m.cpu.hardware.memRead=p=>{if(p>=0x4000&&p<0x8000&&!(p<0x4000+f.capacity))badReads.push({pc:m.pc,address:p});return read(p);};
 const start=m.cycles;
 for(const [operation,bytes]of f.edits){
  const line=bytes.readUInt16LE(0),before=Buffer.from(Array.from({length:f.capacity},(_,i)=>m.read(0x4000+i)));let status=0;
  if(operation>1||line>=64000)status=2;else if(operation===1&&!expected.has(line)&&(expected.size+1)*8>f.capacity)status=1;else if(operation===0)expected.delete(line);else expected.set(line,bytes);
  for(let i=0;i<8;i++)m.write(a.INPUT+i,bytes[i]);m.write(a.MODE,operation);
  m.runUntil(()=>m.pc===a.CHECK,1000000,'native edit result');assert.equal(m.cpu.cpu.a,status,f.id+' status line '+line);assert.equal(m.cpu.cpu.flags.C,status?1:0,f.id+' carry');
  const actual=Buffer.from(Array.from({length:expected.size*8},(_,i)=>m.read(0x4000+i))),wanted=Buffer.concat([...expected.entries()].sort(([x],[y])=>x-y).map(([,b])=>b));assert.deepEqual(actual,wanted,f.id+' retained records');assert.equal(readWord(a.NEND),0x4000+expected.size*8);
  if(status)assert.deepEqual(Buffer.from(Array.from({length:f.capacity},(_,i)=>m.read(0x4000+i))),before,'failed edit preserved entire arena');
  m.step();m.runUntil(()=>m.pc===a.TICK,10000,'next edit');
 }
 m.cpu.hardware.memRead=read;m.cpu.hardware.memWrite=write;
 assert.deepEqual(badWrites,[]);assert.deepEqual(badReads,[]);assert.deepEqual(m.violations,[]);for(let i=0;i<16;i++){assert.equal(m.read(0x3ff0+i),canary[i]);assert.equal(m.read(0x4000+f.capacity+i),canary[i]);}
 rows.push({id:f.id,capacityBytes:f.capacity,edits:f.edits.length,retainedLines:expected.size,cycles:m.cycles-start,outsideWrites:badWrites.length,outsideReads:badReads.length,canariesIntact:true});
}
writeFileSync(out,JSON.stringify({kind:'native-normalization-index-component',pins:h.pins,nativeArtifactSha256:sha(native.bytes),sourceSha256:sha(Buffer.from(library)),reproducibleNativeBuilds:true,indexEntryBytes:8,rows,scope:'Native TAS-built component under pinned TEC-OS with host-supplied records. Not integrated source normalization, a native Baza compilation, or full BZG-4 closure.'},null,2)+'\n');console.log(JSON.stringify({fixtures:rows.length,edits:rows.reduce((n,r)=>n+r.edits,0),result:'pass'}));
