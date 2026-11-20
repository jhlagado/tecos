// Native live retirement + persisted SD-sector cut model; no host FS repair.
import assert from 'node:assert/strict';
import { crc32 } from 'node:zlib';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const files = ['rprobe.asm', 'rcparse.asm', 'rcsource.asm', 'rcrepair.asm', 'jsprobe.asm', 'jio.asm', 'jprep.asm', 'jcheck.asm', 'japply.asm', 'jwcore.asm', 'jwcold.asm', 'ovprobe.asm', 'orig.asm', 'edit.asm', 'cache.asm', 'spans.asm', 'index.asm', 'idcore.asm', 'crc32.asm'];
const sourceHashes = Object.fromEntries(files.map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))]));
const runnerHash = sha(readFileSync(fileURLToPath(import.meta.url)));
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'rprobe.asm', out: 'RT.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));
const keeper = Buffer.from(Array.from({length: 256}, (_, i) => i));
function machine(image) {
  const m = boot(image), cpu = m.cpu.cpu, trace = [], faults = [];
  m.type('RT\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const base = m.step.bind(m); let pending;
  m.step = () => {
    if (m.pc === 5) {
      const fn = cpu.c, de = cpu.d * 256 + cpu.e;
      trace.push({ fn, de, record: wide(m, s.JRNUM) });
      const f = faults.find(f => !f.hit && f.fn === fn && (f.target === null || s[f.target] === de) && (f.phase === undefined || m.read(s.JPHASE) === f.phase));
      if (f) {
        f.hit = true; const ret = { pc: word(m, cpu.sp), sp: cpu.sp + 2 };
        if (f.mode === 'refuse') { cpu.pc = ret.pc; cpu.sp = ret.sp; cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; }
        else pending = ret;
      }
    }
    const result = base();
    if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
      cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; pending = null;
    }
    return result;
  };
  const call = name => {
    const start = m.cycles, at = trace.length;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8); cpu.pc = s[name];
    m.runUntil(() => m.pc === s.PARK, 3_000_000_000, name); assert.deepEqual(m.violations, []);
    return { error: m.read(name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : name.startsWith('OV') ? s.OVERR : s.JERR),
      result: m.read(s.JRESULT), action: m.read(s.RCACTION), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4_000_000,
      sourceRecordWriteAttempts: trace.slice(at).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length,
      journalRecordWriteAttempts: trace.slice(at).filter(t => t.fn === 34 && [s.JFCB0, s.JFCB1].includes(t.de)).length };
  };
  const bdos = (fn, param) => { m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8); call('OVCALL'); return m.read(s.OVRES); };
  const write = (name, record, bytes) => {
    const fcb = s.PUTBUF + 512;
    for (let j = 0; j < 36; j++) m.write(fcb + j, 0);
    const [base, ext = ''] = name.split('.'); Buffer.from(base.padEnd(8, ' ') + ext.padEnd(3, ' ')).forEach((b, i) => m.write(fcb + 1 + i, b));
    assert.ok(bdos(15, fcb) < 4); m.write(fcb + 33, record & 255); m.write(fcb + 34, record >> 8 & 255); m.write(fcb + 35, record >> 16);
    bytes.forEach((b, i) => m.write(s.PUTBUF + i, b)); assert.equal(bdos(26, s.PUTBUF), 0); assert.equal(bdos(34, fcb), 0);
    assert.ok(bdos(16, fcb) < 4); assert.equal(bdos(48, 0), 0);
  };
  return { m, cpu, image, trace, faults, call, write, bdos };
}
function recordLba(image, name, record) {
  const v = volume(image, 'A'), f = v.find(name), perBlock = v.blockBytes / 128;
  for (const e of f.entries) for (const [k, block] of e.slots) {
    const first = (e.extent - e.extent % v.extentsPerEntry) * 128 + k * perBlock;
    if (record >= first && record < first + perBlock) {
      const offset = v.data.byteOffset - image.byteOffset + block * v.blockBytes + (record - first) * 128;
      assert.equal(offset % 512, 0); return offset / 512;
    }
  }
  assert.fail(`no physical record ${name} ${record}`);
}

class Cut extends Error {}
const runtimePaths=['test/lib/fixtures.mjs','host/machine.mjs','tools/lib/cpmfs.mjs','node_modules/@jhlagado/debug80-runtime/dist/platforms/tec1g/sd-spi.js'];
const runtimeHashes=Object.fromEntries(runtimePaths.map(f=>[f,sha(readFileSync(join(tecos,f)))]));
function edits(r,list) {
  for(const [at,text]of list){const bytes=Buffer.from(text);put(r.m,s.EDITPOS,at);put(r.m,s.DELETE,bytes.length);
    r.m.write(s.PUTLEN,bytes.length&255);r.m.write(s.PUTLEN+1,bytes.length>>8);bytes.forEach((b,i)=>r.m.write(s.PUTBUF+i,b));
    assert.equal(r.call('EDREPL').error,0);bytes.copy(r.logical,at);
  }
  r.after=Buffer.from(r.before);r.logical.copy(r.after);
  if(r.logical.length%128)r.after.fill(26,r.logical.length,Math.ceil(r.logical.length/128)*128);
}
function setup(length=1025){
  const image=standardCard(),a=volume(image,'A'),logical=Buffer.from(Array.from({length},(_,i)=>65+i%26));
  logical[600]=0;logical[601]=233;logical[700]=13;logical[701]=10;
  a.write('RT.COM',bin.bytes);a.write('SOURCE.TXT',Buffer.concat([logical,Buffer.from([26])]));a.write('KEEP.BIN',keeper);
  const before=Buffer.from(a.read('SOURCE.TXT')),r={...machine(image),before,original:before,logical,seq:1};
  for(const name of ['EDINIT','IDCAP','OVINIT'])assert.equal(r.call(name).error,0,name);
  edits(r,[[0,Buffer.alloc(128,33)],[128,Buffer.alloc(128,63)],[384,Buffer.alloc(128,35)],[1023,'xy'],[length-1,'*']]);
  r.sourceMap=new Map();for(let record=0;record<before.length/128;record+=4)r.sourceMap.set(recordLba(image,'SOURCE.TXT',record),record);
  return r;
}
function prepared(r){
  const a=volume(r.image,'A'),j0=Buffer.from(a.read('EDIT.JA0')),j1=Buffer.from(a.read('EDIT.JA1'));
  assert.deepEqual(j0,j1);const h=j0.subarray(0,512),count=h.readUInt32LE(48);
  assert.equal(h.toString('ascii',0,4),'TJH1');assert.equal(crc32(h.subarray(0,508)),h.readUInt32LE(508));
  assert.equal(h.readUInt32LE(20),r.seq);assert.equal(h.readUInt32LE(40),crc32(r.before));assert.equal(h.readUInt32LE(44),crc32(r.after));
  assert.equal(crc32(j0.subarray(512,512+count*1536)),h.readUInt32LE(52));
  for(let i=0;i<count;i++){const p=j0.subarray(512+i*1536,512+(i+1)*1536),at=p.readUInt32LE(4)*128,n=p[8]*128;
    assert.deepEqual(p.subarray(512,512+n),r.before.subarray(at,at+n));assert.deepEqual(p.subarray(1024,1024+n),r.after.subarray(at,at+n));
  }
  return {headerSha256:sha(h),bodySha256:sha(j0.subarray(512,512+count*1536)),groups:count,beforeCrc:crc32(r.before),afterCrc:crc32(r.after)};
}
function intact(r,expected){assert.deepEqual(Buffer.from(volume(r.image,'A').read('SOURCE.TXT')),expected);assert.deepEqual(Buffer.from(volume(r.image,'A').read('KEEP.BIN')),keeper);assert.equal(volume(r.image,'A').find('SOURCE.TXT').records,r.before.length/128);}
function recover(r,expected,action=3){
  const samples=[];
  for(let i=0;i<2;i++){const c=machine(r.image);put(c.m,s.RCSEQ,r.seq);const result=c.call('RCRECOV');assert.equal(result.error,0,JSON.stringify(result));assert.equal(result.action,action);intact(r,expected);if(i===1)assert.equal(result.sourceRecordWriteAttempts,0);samples.push(result);}
  return samples;
}
function refuse(r,error){const card=Buffer.from(r.image),c=machine(r.image);put(c.m,s.RCSEQ,r.seq);const result=c.call('RCRECOV');assert.equal(result.error,error,JSON.stringify(result));assert.equal(result.sourceRecordWriteAttempts,0);assert.deepEqual(Buffer.from(r.image),card);assert.ok(volume(r.image,'A').find('EDIT.JA0'));assert.ok(volume(r.image,'A').find('EDIT.JA1'));return result;}
function watch(r,config={}){
  const shadow=Buffer.from(r.image),events=[];let verified;
  r.m.sd.onWrite=image=>{
    const cmd=r.m.sd.getLastCommand();assert.equal(cmd.cmd,24);const off=cmd.arg*512,phase=r.m.read(s.JPHASE);
    if(r.sourceMap.has(cmd.arg)&&(config.phase===undefined||config.phase===phase)){
      assert.equal(r.m.read(s.JREADY),1);if(!verified)verified=prepared(r);
      const old=Buffer.from(shadow.subarray(off,off+512)),next=Buffer.from(image.subarray(off,off+512));
      events.push({lba:cmd.arg,firstRecord:r.sourceMap.get(cmd.arg),phase,differingBytes:old.reduce((n,b,i)=>n+(b!==next[i]),0)});
      if(config.occurrence===events.length){
        const mixed=Buffer.from(next);for(let i=0;i<512;i++)if(config.mode==='alternate'&&i%2||config.mode==='prefix'&&i>=config.prefix)mixed[i]=old[i];
        if(config.mode==='damage')mixed[300]^=128;
        image.set(mixed,off);config.hit=true;config.classification=mixed.equals(old)?'old':mixed.equals(next)?'new':config.mode==='damage'?'unknown touched byte':'old/new mixture';config.prepared=verified;
        throw new Cut();
      }
    }
    shadow.set(image.subarray(off,off+512),off);
  };
  return events;
}
function cutSave(config,length=1025){const r=setup(length),events=watch(r,config);assert.throws(()=>r.call('JSAVE'),Cut);assert.ok(config.hit);assert.deepEqual(r.m.violations,[]);r.m.sd.onWrite=undefined;return {r,events};}
const baseline=setup(),observed=watch(baseline);const baseResult=baseline.call('JSAVE');assert.equal(baseResult.error,0);intact(baseline,baseline.after);assert.ok(observed.length>0);
rows.push({case:'complete native Save baseline with independent physical before/after journal decode and exact ordinary source',...baseResult,sourceSectorWrites:observed});
console.log(`Source-cut baseline: ${observed.length} actual data-sector writes`);
for(let occurrence=1;occurrence<=observed.length;occurrence++){
 const config={phase:2,occurrence,mode:'alternate'}, {r,events}=cutSave(config),recovery=recover(r,r.before);
 rows.push({case:'actual source-data-sector old/new cut before commitment restores every prior byte including neighbors; two fresh-ROM recoveries',...config,events,recovery});
}
for(const prefix of [0,1,63,127,128,255,511,512]){
 const config={phase:2,occurrence:1,mode:'prefix',prefix},{r,events}=cutSave(config);const recovery=recover(r,r.before);
 rows.push({case:'source-sector prefix subset preserves full physical count, padding, NUL/high byte/CRLF and unrelated file',...config,events,recovery});
}
const damagedConfig={phase:2,occurrence:1,mode:'damage'},damaged=cutSave(damagedConfig);
const damagedImage=Buffer.from(damaged.r.image);const damageResult=refuse(damaged.r,3);assert.deepEqual(Buffer.from(damaged.r.image),damagedImage);
rows.push({case:'unknown damaged neighbor byte is refused without overwriting source or discarding journals; arbitrary-byte repair is unqualified',...damagedConfig,...damageResult});
const outside=cutSave({phase:2,occurrence:1,mode:'prefix',prefix:512},2049).r,actor=machine(outside.image);
const outsideRecord=Buffer.from(volume(outside.image,'A').read('SOURCE.TXT').subarray(12*128,13*128));outsideRecord[0]^=1;actor.write('SOURCE.TXT',12,outsideRecord);
rows.push({case:'competing real-ROM edit in an unaffected source group blocks any recovery writes',...refuse(outside,3)});
for(const boundary of ['verify','terminal','second-copy']){
 const r=setup(),step=r.m.step.bind(r.m);let hit=false;
 r.m.step=()=>{if((boundary==='verify'&&r.m.pc===s.IDSCAN&&r.m.read(s.JPHASE)===2)||(boundary==='terminal'&&r.m.pc===s.JTERMIN&&r.m.read(s.JPHASE)===3)||(boundary==='second-copy'&&r.m.pc===s.JTERMONE&&r.m.read(s.JPHASE)===3&&r.m.read(s.JCOPY)===1)){hit=true;throw new Cut();}return step();};
 assert.throws(()=>r.call('JSAVE'),Cut);assert.ok(hit);const committed=boundary==='second-copy';const recovery=recover(r,committed?r.after:r.before,committed?2:3);
 rows.push({case:'reset at source verification/terminal publication boundary selects explicitly qualified prior or committed target',boundary,recovery});
}
for(const prefix of [31,512]){
 const r=setup();assert.equal(r.call('JSAVE').error,0);intact(r,r.after);r.before=Buffer.from(r.after);r.seq=2;
 edits(r,[[0,Buffer.alloc(128,64)],[512,'second']]);assert.notDeepEqual(r.before,r.original);
 const config={phase:2,occurrence:1,mode:'prefix',prefix},events=watch(r,config);assert.throws(()=>r.call('JSAVE'),Cut);assert.ok(config.hit);r.m.sd.onWrite=undefined;
 rows.push({case:'second Save source-sector cut rolls back to first saved version rather than immutable original',...config,events,recovery:recover(r,r.before)});
}
for(const prefix of [31,512]){
 const r=setup();r.faults.push({fn:34,target:'JSRCFCB',phase:2,mode:'after'});const config={phase:6,occurrence:1,mode:'prefix',prefix};watch(r,config);
 assert.throws(()=>r.call('JSAVE'),Cut);assert.ok(config.hit);r.m.sd.onWrite=undefined;rows.push({case:'reset during live rollback source write is recoverable and repeatable from disk',...config,recovery:recover(r,r.before)});
}
for(const prefix of [31,512]){
 const r=cutSave({phase:2,occurrence:1,mode:'prefix',prefix:512}).r,c=machine(r.image);put(c.m,s.RCSEQ,r.seq);const cold={...c,before:r.before,after:r.after,sourceMap:r.sourceMap,seq:r.seq};
 // Cold source repair has no live JREADY/JPHASE; the prepared parser itself
 // has checked both on-disk copies. Observe the actual source-sector write.
 const shadow=Buffer.from(r.image);let hit=false;
 c.m.sd.onWrite=image=>{const cmd=c.m.sd.getLastCommand(),off=cmd.arg*512;if(r.sourceMap.has(cmd.arg)){const next=Buffer.from(image.subarray(off,off+512));for(let i=prefix;i<512;i++)next[i]=shadow[off+i];image.set(next,off);hit=true;throw new Cut();}shadow.set(image.subarray(off,off+512),off);};
 assert.throws(()=>c.call('RCRECOV'),Cut);assert.ok(hit);c.m.sd.onWrite=undefined;rows.push({case:'a second reset during cold source repair is recovered twice without relying on live roots',prefix,recovery:recover(r,r.before)});
}
for(const abort of [false,true])for(const occurrence of [1,4]){
 const r=setup();if(abort)r.faults.push({fn:34,target:'JSRCFCB',phase:2,mode:'after'});const shadow=Buffer.from(r.image);let seen=0,hit=false;
 r.m.sd.onWrite=image=>{const cmd=r.m.sd.getLastCommand(),off=cmd.arg*512,phase=r.m.read(s.JPHASE);
  if(phase===(abort?6:3)&&word(r.m,s.JFILE)===s.JFCB0&&cmd.arg===recordLba(image,'EDIT.JA0',wide(r.m,s.JLASTREC))&&++seen===occurrence){
   const next=Buffer.from(image.subarray(off,off+512));for(let i=1;i<512;i+=2)next[i]=shadow[off+i];image.set(next,off);hit=true;throw new Cut();}
  shadow.set(image.subarray(off,off+512),off);
 };
 assert.throws(()=>r.call('JSAVE'),Cut);assert.ok(hit);r.m.sd.onWrite=undefined;intact(r,abort?r.before:r.after);
 rows.push({case:'invalid torn terminal with exact checked source snapshot is certified without source rewrites',abort,occurrence,recovery:recover(r,abort?r.before:r.after,abort?3:2)});
}
const ambiguous=cutSave({phase:2,occurrence:1,mode:'prefix',prefix:31}).r,writer=machine(ambiguous.image),junk=Buffer.alloc(128);junk[0]=84;
const last=volume(ambiguous.image,'A').read('EDIT.JA0').length/128-4;writer.write('EDIT.JA0',last,junk);
rows.push({case:'mixed source plus ambiguous invalid terminal remains frozen; no blind target choice',...refuse(ambiguous,6)});
const foreign=setup();assert.equal(foreign.call('JPREP').error,0);const h=Buffer.from(volume(foreign.image,'A').read('EDIT.JA0').subarray(0,512)),marker=Buffer.alloc(512);marker.write('TJC1');
marker.writeUInt32LE(9,4);h.copy(marker,8,24,28);h.copy(marker,12,508,512);h.copy(marker,16,52,56);h.copy(marker,20,44,48);h.copy(marker,24,28,32);marker.writeUInt32LE(crc32(marker.subarray(0,508)),508);
for(let i=0;i<4;i++)foreign.write('EDIT.JA0',wide(foreign.m,s.JLASTREC)+i,marker.subarray(i*128,(i+1)*128));
rows.push({case:'checksum-valid terminal with different transaction binding is refused rather than overwritten',...refuse(foreign,3)});
const bigConfig={phase:2,occurrence:6,mode:'alternate'},big=cutSave(bigConfig,65537);assert.equal(big.events.at(-1).firstRecord,512);rows.push({case:'source-sector cut beyond 64 KiB with partial final group restores all prior 65,537 logical bytes',...bigConfig,recovery:recover(big.r,big.r.before)});
const out=resolve(process.argv[2]??join(root,'build/ted-paged/source-cuts.json'));mkdirSync(dirname(out),{recursive:true});
for(const[f,h]of Object.entries(sourceHashes))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h,`source changed ${f}`);
for(const[f,h]of Object.entries(runtimeHashes))assert.equal(sha(readFileSync(join(tecos,f))),h,`runtime changed ${f}`);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerHash);
writeFileSync(out,JSON.stringify({scope:'Fixed-size source data-sector old/new byte-subset and selected CPU/terminal/recovery reset model; unknown bytes/mixed ambiguous receipts refuse. No arbitrary directory/controller/hardware power-loss or production session ownership claim.',node:process.version,externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources:sourceHashes,runnerSha256:runnerHash,runtimeHashes,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Source cuts: ${rows.length} native cases passed; ${out}`);
