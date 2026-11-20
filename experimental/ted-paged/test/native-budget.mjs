// Compare actual native journal lifecycle files/allocation with group accounting.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32} from 'node:zlib';
import {assemble} from '../../../tools/tas.mjs';
import {symbols} from '../../../tools/dbg-sym.mjs';
import {groupCost} from '../group-cost.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const tecos=resolve(process.env.TECOS ?? join(root,'../tec-os'));
const {boot,standardCard,volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const sha=b=>createHash('sha256').update(b).digest('hex');
const files=['jsprobe.asm','jio.asm','jprep.asm','jcheck.asm','japply.asm','jwcore.asm','ovprobe.asm','orig.asm','edit.asm','cache.asm','spans.asm','index.asm','idcore.asm','crc32.asm'];
const sources=Object.fromEntries(files.map(f=>[f,sha(readFileSync(join(root,'experimental/ted-paged/src',f)))]));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url)));
const modelSha256=sha(readFileSync(join(root,'experimental/ted-paged/group-cost.mjs')));
const allocationSha256=sha(readFileSync(join(root,'experimental/ted-paged/cost.mjs')));
const runtimeFiles=['test/lib/fixtures.mjs','test/lib/machine.mjs','tools/lib/cpmfs.mjs'];
const runtimeHashes=Object.fromEntries(runtimeFiles.map(f=>[f,sha(readFileSync(join(tecos,f)))]));
const bin=await assemble({dir:join(root,'experimental/ted-paged/src'),root:'jsprobe.asm',out:'JS.COM'});
assert.equal(bin.code,0,bin.console);
const s=Object.fromEntries(symbols(bin.dbg)),rows=[];
const word=(m,p)=>m.read(p)|m.read(p+1)<<8;
const wide=(m,p)=>word(m,p)+word(m,p+2)*65536;
const put=(m,p,n)=>{for(let i=0;i<4;i++)m.write(p+i,n>>>i*8&255);};
const geometry=v=>({blockRecords:1<<v.g.dpb.bsh,extentRecords:128*(v.g.dpb.exm+1)});
function rig(length,workDrive) {
  const image=standardCard(),a=volume(image,'A');
  const original=Buffer.from(Array.from({length},(_,i)=>65+i%26)),model=Buffer.from(original);
  a.write('JS.COM',bin.bytes);a.write('SOURCE.TXT',Buffer.concat([original,Buffer.from([26])]));
  a.write('KEEP.BIN',Buffer.from([0,255,26,13,10]));
  const keep=Buffer.from(a.read('KEEP.BIN')),m=boot(image),cpu=m.cpu.cpu;
  m.type('JS\r');m.runUntil(()=>m.pc===s.PARK,1_000_000_000);
  const calls=[],step=m.step.bind(m);let watching=false,onPrepared,onPeak;
  const sectors={read:0,write:0},read=m.sym('SDREAD'),write=m.sym('SDWRITE');
  m.step=()=>{
    if(watching) {
      if(m.pc===read)sectors.read++;if(m.pc===write)sectors.write++;
      if(m.pc===5){const t={fn:cpu.c,de:cpu.d*256+cpu.e};calls.push(t);
        if(t.fn===34&&t.de===s.JSRCFCB&&onPrepared){const f=onPrepared;onPrepared=null;f();}
        if(t.fn===19&&t.de===s.JFCB0&&onPeak){const f=onPeak;onPeak=null;f();}}
    }
    return step();
  };
  function call(name) {
    const start=m.cycles,at=calls.length,old={...sectors};
    cpu.sp=s.STACK-2;m.write(cpu.sp,s.PARK&255);m.write(cpu.sp+1,s.PARK>>8);cpu.pc=s[name];
    m.runUntil(()=>m.pc===s.PARK,20_000_000_000,name);assert.deepEqual(m.violations,[]);
    const field=name.startsWith('ED')?s.EDERR:name.startsWith('ID')?s.IDERR:name.startsWith('OV')?s.OVERR:s.JERR;
    const seen=calls.slice(at),writes=fcbs=>seen.filter(t=>t.fn===34&&fcbs.includes(t.de)).length;
    return {error:m.read(field),result:m.read(s.JRESULT),cycles:m.cycles-start,secondsAt4MHz:(m.cycles-start)/4_000_000,
      sourceRecordWrites:writes([s.JSRCFCB]),journalRecordWrites:writes([s.JFCB0,s.JFCB1]),
      originalRecordWrites:writes([s.OVDFCB]),witnessRecordWrites:writes([s.JWFCB0,s.JWFCB1]),
      sdReadRoutineEntries:sectors.read-old.read,sdWriteRoutineEntries:sectors.write-old.write};
  }
  for(const name of ['EDINIT','IDCAP'])assert.equal(call(name).error,0,name);
  m.write(s.OVWORK,workDrive.charCodeAt(0)-64);assert.equal(call('OVINIT').error,0);
  const source=()=>Buffer.from(volume(image,'A').read('SOURCE.TXT'));
  const basePhysical=source();let backed=[],witnesses=false;
  const geometries=Object.fromEntries(['A','B'].map(d=>[d,geometry(volume(image,d))]));
  const scratch=()=>['EDIT.$$$','EDIT.IXA','EDIT.IXB'].map(name=>({name,drive:'A',records:volume(image,'A').read(name).length/128}));
  function edit(at,bytes) {
    put(m,s.EDITPOS,at);put(m,s.DELETE,bytes.length);m.write(s.PUTLEN,bytes.length&255);m.write(s.PUTLEN+1,bytes.length>>8);
    bytes.forEach((b,i)=>m.write(s.PUTBUF+i,b));assert.equal(call('EDREPL').error,0);bytes.copy(model,at);
  }
  function snapshot(predicted,baseFree) {
    const actual=[];
    for(const f of predicted.files){const v=volume(image,f.drive),found=v.find(f.name);assert.ok(found,f.name);
      assert.equal(v.read(f.name).length,f.bytes,f.name+' physical file length');
      assert.equal(found.entries.length,f.directoryEntries,f.name+' extents');
      // Independent read-only allocation inspection: count actual allocated block pointers.
      const blocks=found.entries.flatMap(e=>e.blocks).filter(Boolean);
      assert.equal(new Set(blocks).size*geometry(v).blockRecords,f.allocatedRecords,f.name+' allocation');
      actual.push({name:f.name,drive:f.drive,records:f.records,allocatedRecords:f.allocatedRecords,directoryEntries:found.entries.length});}
    for(const d of ['A','B']) {const expected=predicted.byDrive[d]?.allocatedRecords??0;
      const initial=baseFree.before.byDrive[d]?.allocatedRecords??0;
      assert.equal(baseFree.free[d]-volume(image,d).freeBytes()/128,expected-initial,d+' free-space delta');
      assert.deepEqual(volume(image,d).verify(),[]);}
    for(const n of ['EDIT.JA0','EDIT.JA1','EDIT.WT0','EDIT.WT1'])if(!predicted.files.some(f=>f.name===n))assert.equal(volume(image,workDrive).find(n),undefined,n+' absence');
    assert.deepEqual(Buffer.from(volume(image,'A').read('KEEP.BIN')),keep);
    return actual;
  }
  function save(label) {
    const before=source(),expected=Buffer.from(before);model.copy(expected);
    if(model.length%128)expected.fill(26,model.length,Math.ceil(model.length/128)*128);
    const dirty=[];for(let n=0;n<before.length/128;n++)if(!before.subarray(n*128,(n+1)*128).equals(expected.subarray(n*128,(n+1)*128)))dirty.push(n);
    const cost=groupCost({physicalRecords:before.length/128,dirtyRecords:dirty,backedRecords:backed,
      sourceDrive:'A',workDrive,geometries,scratch:scratch(),witnessesPresent:witnesses});
    const base={before:cost.before,free:Object.fromEntries(['A','B'].map(d=>[d,volume(image,d).freeBytes()/128]))};
    snapshot(cost.before,base);let prepFiles,peakFiles;
    onPrepared=()=>{assert.deepEqual(source(),before);prepFiles=snapshot(cost.prepared,base);};
    onPeak=()=>{peakFiles=snapshot(cost.retirementPeak,base);};watching=true;
    const saved=call('JSAVE');assert.equal(saved.error,0,JSON.stringify(saved));
    assert.equal(saved.result,dirty.length?2:1);assert.equal(saved.sourceRecordWrites,cost.sourceRecordWrites);
    assert.equal(saved.originalRecordWrites,cost.newBackupRecords.length*4);
    assert.deepEqual(source(),expected);assert.equal(wide(m,s.IDBASE),crc32(expected));
    const committed=snapshot(cost.committed,base);assert.equal(wide(m,s.OVCNT),cost.retainedBackupRecords.length);
    assert.equal(wide(m,s.OVTAIL),cost.retainedBackupRecords.length*4);
    if(dirty.length) {
      assert.ok(prepFiles,'prepared snapshot reached');
      const js=Buffer.from(volume(image,workDrive).read('EDIT.JA0'));
      assert.equal(js.readUInt32LE(48),cost.groups.length);assert.equal(js.length/128,cost.journalRecordsEach);
      assert.equal(saved.journalRecordWrites,2*(cost.journalRecordsEach+8),'initial placeholder/header and terminal rewrites');
      const retired=call('JRETIRE');assert.equal(retired.error,0,JSON.stringify(retired));assert.ok(peakFiles,'retirement peak reached');
      assert.equal(retired.sourceRecordWrites,0);assert.equal(retired.witnessRecordWrites,2);
      const after=snapshot(cost.retired,base);assert.deepEqual(source(),expected);
      rows.push({case:label,workDrive,length,geometries,sourceSha256:sha(expected),cost,preparedFiles:prepFiles,committedFiles:committed,retirementPeakFiles:peakFiles,retiredFiles:after,save:saved,retirement:retired});
      witnesses=true;
    } else rows.push({case:label,workDrive,length,geometries,cost,save:saved});
    watching=false;backed=cost.retainedBackupRecords;
    console.log(`Budget: ${label} ${workDrive}; ${dirty.length} changed records, ${cost.groups.length} groups`);
    return cost;
  }
  return {edit,save,basePhysical,model};
}
for(const drive of ['A','B']) {
  const r=rig(4097,drive);r.edit(511,Buffer.from('!?'));r.save('two neighboring groups plus canonical EOF padding');
  r.edit(0,Buffer.from('?'));r.edit(1024,Buffer.from('!'));
  const second=r.save('reuse originals plus newly touched group');assert.equal(second.newBackupRecords.length,4);
  r.save('unchanged after explicit retirement keeps completion files');
  const empty=rig(0,drive);empty.save('empty text with physical SUB record');
}
const sparse=rig(65537,'B');sparse.edit(65536,Buffer.from('!'));sparse.save('sparse beyond 64 KiB');
const dense=rig(65536,'B');for(let at=0;at<dense.model.length;at+=1024)dense.edit(at,Buffer.alloc(1024,33));
dense.save('dense 64 KiB replacement');
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);
for(const[f,h]of Object.entries(runtimeHashes))assert.equal(sha(readFileSync(join(tecos,f))),h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);
assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/group-cost.mjs'))),modelSha256);
assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/cost.mjs'))),allocationSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/group-budget.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Actual fixed-size native journal allocation/extents/record writes across preparation, commitment, witness peak and retirement; no reservation permission, general failure bound, resize/undo/hardware/review qualification.',node:process.version,externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources,runnerSha256,modelSha256,allocationSha256,runtimeHashes,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Group budget: ${rows.length} native lifecycle cases passed; ${out}`);
