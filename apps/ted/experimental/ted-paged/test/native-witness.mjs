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
function producer({ degraded = true, abort = false, reserve = null, length = 1025 } = {}) {
  const image = standardCard(), a = volume(image, 'A'), model = Buffer.from(Array.from({length}, (_, i) => 65 + i % 26));
  a.write('RT.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([model, Buffer.from([26])])); a.write('KEEP.BIN', keeper);
  const initialFree=a.freeBytes();
  if(reserve!==null)a.write('FILL.BIN',new Uint8Array(a.freeBytes()-reserve));
  const before = Buffer.from(a.read('SOURCE.TXT')), r = machine(image);
  for (const name of ['EDINIT', 'IDCAP', 'OVINIT']) assert.equal(r.call(name).error, 0, name);
  put(r.m, s.EDITPOS, 0); put(r.m, s.DELETE, 1); r.m.write(s.PUTLEN, 1); r.m.write(s.PUTLEN + 1, 0); r.m.write(s.PUTBUF, 33);
  assert.equal(r.call('EDREPL').error, 0);
  if (abort) r.faults.push({ fn:34, target:'JSRCFCB', phase:2, mode:'after' });
  if (degraded) r.faults.push({ fn:34, target:'JFCB1', phase:abort ? 6 : 3, mode:'refuse' });
  const result = r.call('JSAVE'); assert.equal(result.error, abort ? 2 : 0, JSON.stringify(result));
  assert.equal(result.result, abort ? 3 : 2); assert.equal(r.m.read(s.JOWN), 1); assert.equal(r.m.read(s.JTERM), abort ? 2 : 1);
  for (const f of r.faults) assert.ok(f.hit);
  const source = Buffer.from(volume(image, 'A').read('SOURCE.TXT'));
  if (abort) assert.deepEqual(source, before); else assert.equal(source[0], 33);
  const markRecord = wide(r.m, s.JLASTREC), marker0 = Buffer.from(volume(image, 'A').read('EDIT.JA0').subarray(markRecord * 128, markRecord * 128 + 512));
  assert.equal(marker0.toString('ascii', 0, 4), abort ? 'TJA1' : 'TJC1');
  if (degraded) assert.deepEqual(Buffer.from(volume(image, 'A').read('EDIT.JA1').subarray(markRecord * 128, markRecord * 128 + 512)), Buffer.alloc(512));
  return { ...r, source, sourceBefore:before, marker0, markRecord, abort, initialFree };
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
function checkSource(r) {
  assert.deepEqual(Buffer.from(volume(r.image, 'A').read('SOURCE.TXT')), r.source);
  assert.deepEqual(Buffer.from(volume(r.image, 'A').read('KEEP.BIN')), keeper);
}
function recoverTwice(r, seq=1) {
  for (let i = 0; i < 2; i++) {
    const c = machine(r.image); put(c.m,s.RCSEQ,seq); const result = c.call('RCRECOV'); assert.equal(result.error, 0, JSON.stringify(result)); assert.equal(result.action, r.abort ? 3 : 2);
    assert.equal(result.sourceRecordWriteAttempts, 0); checkSource(r);
  }
}
class Cut extends Error {}
function sectorWatch(r, cut = null) {
  const target = recordLba(r.image, 'EDIT.JA1', r.markRecord), trusted = recordLba(r.image, 'EDIT.JA0', r.markRecord);
  assert.notEqual(target, trusted);
  const shadow = Buffer.from(r.image), receipt = Buffer.from(r.image.subarray(trusted * 512, trusted * 512 + 512)), writes = [];
  r.m.sd.onWrite = image => {
    const command = r.m.sd.getLastCommand(); assert.equal(command.cmd, 24);
    const lba = command.arg, off = lba * 512;
    assert.deepEqual(Buffer.from(image.subarray(trusted * 512, trusted * 512 + 512)), receipt, 'sole trusted receipt must never be rewritten during mate repair');
    if (lba === target) {
      const old = Buffer.from(shadow.subarray(off, off + 512)), next = Buffer.from(image.subarray(off, off + 512));
      writes.push({ lba, differingBytes: old.reduce((n,b,i) => n + (b !== next[i]), 0) });
      if (cut && writes.length === cut.occurrence) {
        const mixed = Buffer.from(next);
        for (let i = 0; i < 512; i++) if (cut.mode === 'old' || cut.mode === 'prefix' && i >= cut.prefix || cut.mode === 'alternate' && i % 2) mixed[i] = old[i];
        if (cut.mode === 'damage') mixed[508] ^= 128;
        image.set(mixed, off); cut.hit = true; cut.persistedSha256 = sha(mixed); cut.oldSha256 = sha(old); cut.newSha256 = sha(next);
        cut.classification = mixed.equals(old) ? 'old' : mixed.equals(next) ? 'new' : cut.mode === 'damage' ? 'deliberately damaged marker' : 'old/new mixture';
        assert.deepEqual(Buffer.from(image.subarray(trusted * 512, trusted * 512 + 512)), receipt);
        throw new Cut();
      }
    }
    shadow.set(image.subarray(off, off + 512), off);
  };
  return writes;
}
function witness(r, header, seq=1) {
  const copies=['EDIT.WT0','EDIT.WT1'].map(n=>Buffer.from(volume(r.image,'A').read(n)));
  assert.deepEqual(copies[0],copies[1]); const w=copies[0];
  assert.equal(w.length,128); assert.equal(w.toString('ascii',0,4),'WIT1'); assert.equal(w.readUInt32LE(20),seq);
  assert.equal(crc32(w.subarray(0,124)),w.readUInt32LE(124));
  const original=Buffer.alloc(512);w.copy(original);original.writeUInt32LE(0,124);original.write('TJH1',0); original[5]=1;
  original.writeUInt32LE(0,72); original.writeUInt32LE(w.readUInt32LE(72),508);
  assert.equal(crc32(original.subarray(0,508)),original.readUInt32LE(508)); assert.deepEqual(original,header);
  assert.equal(w.readUInt32LE(w[5]===1?44:40),crc32(r.source));
  return w;
}
function header(r) {return Buffer.from(volume(r.image,'A').read('EDIT.JA0').subarray(0,512));}
function later(r) {
  const expected=Buffer.from(r.source); expected[2]=63;
  put(r.m,s.EDITPOS,2);put(r.m,s.DELETE,1);r.m.write(s.PUTLEN,1);r.m.write(s.PUTLEN+1,0);r.m.write(s.PUTBUF,63);
  assert.equal(r.call('EDREPL').error,0);assert.equal(r.call('JSAVE').error,0);
  assert.deepEqual(Buffer.from(volume(r.image,'A').read('SOURCE.TXT')),expected);r.source=expected;
}
function inspect(r,error=0,seq=1) {
  const bytes=Buffer.from(r.image), c=machine(r.image);put(c.m,s.RCSEQ,seq);
  const result=c.call('RCINSPEC');assert.equal(result.error,error,JSON.stringify(result));assert.equal(result.sourceRecordWriteAttempts,0);
  assert.deepEqual(Buffer.from(r.image),bytes);return {c,result};
}
for(const abort of [false,true]) {
  const r=producer({degraded:false,abort}), h=header(r), result=r.call('JRETIRE');assert.equal(result.error,0,JSON.stringify(result));checkSource(r);
  assert.equal(volume(r.image,'A').find('EDIT.JA0'),undefined);assert.equal(volume(r.image,'A').find('EDIT.JA1'),undefined);
  witness(r,h); const out=inspect(r);assert.equal(out.result.action,abort?3:2);assert.equal(out.c.m.read(s.RCWIT),1);recoverTwice(r);
  rows.push({case:'both deleted journals retain independently decoded current source completion/abort proof; repeat fresh-ROM recovery',abort,...result});
}
console.log('Witness commit and abort baseline passed');
for(const target of ['JFCB0','JFCB1']) {
  const r=producer({degraded:false});r.faults.push({fn:19,target,mode:'after'});const result=r.call('JRETIRE');assert.notEqual(result.error,0);assert.ok(r.faults.at(-1).hit);
  checkSource(r);recoverTwice(r);rows.push({case:'deletion completed before reported error remains cold-recoverable',target,...result});
}
for(const name of ['EDIT.WT0','EDIT.WT1']) {
  const r=producer({degraded:false});assert.equal(r.call('JRETIRE').error,0);
  const bytes=Buffer.from(volume(r.image,'A').read(name).subarray(0,128));bytes[8]^=1;r.write(name,0,bytes);inspect(r);recoverTwice(r);
  rows.push({case:'one checksum-damaged completion copy still permits exact-source verification after both journal deletions',name});
}
for(const [fn,target] of [[22,'JWFCB0'],[22,'JWFCB1'],[34,'JWFCB0'],[34,'JWFCB1'],[16,'JWFCB0'],[16,'JWFCB1']]) {
  const r=producer({degraded:false});r.faults.push({fn,target,mode:'after'});const result=r.call('JRETIRE');assert.notEqual(result.error,0);assert.ok(r.faults.at(-1).hit);
  assert.ok(volume(r.image,'A').find('EDIT.JA0'));assert.ok(volume(r.image,'A').find('EDIT.JA1'));checkSource(r);recoverTwice(r);
  rows.push({case:'witness allocation/write/close failure after effects retains both complete journals',fn,target,...result});
}
const reuse=producer({degraded:false});assert.equal(reuse.call('JRETIRE').error,0);later(reuse);
const h2=header(reuse);reuse.faults.push({fn:16,target:'JWFCB0',mode:'after'});let result=reuse.call('JRETIRE');assert.notEqual(result.error,0);assert.ok(reuse.faults.at(-1).hit);recoverTwice(reuse,2);
result=reuse.call('JRETIRE');assert.equal(result.error,0,JSON.stringify(result));witness(reuse,h2,2);recoverTwice(reuse,2);
rows.push({case:'later source version accepts only immediate predecessor, preserves completed new copy on retry, and survives both deletions',...result});
const foreign=producer({degraded:false});
// Create a foreign file through native ROM, never through host filesystem.
const fcb=s.PUTBUF+512;for(let i=0;i<36;i++)foreign.m.write(fcb+i,0);
Buffer.from('EDIT    WT1').forEach((b,i)=>foreign.m.write(fcb+1+i,b));
foreign.m.write(s.OVFN,22);foreign.m.write(s.OVPARAM,fcb&255);foreign.m.write(s.OVPARAM+1,fcb>>8);assert.equal(foreign.call('OVCALL').error,0);
foreign.write('EDIT.WT1',0,Buffer.alloc(128,88));const before=Buffer.from(volume(foreign.image,'A').read('EDIT.WT1'));
result=foreign.call('JRETIRE');assert.notEqual(result.error,0);assert.equal(volume(foreign.image,'A').find('EDIT.WT0'),undefined);
assert.deepEqual(Buffer.from(volume(foreign.image,'A').read('EDIT.WT1')),before);assert.ok(volume(foreign.image,'A').find('EDIT.JA0'));checkSource(foreign);
rows.push({case:'foreign witness refused before creating mate or deleting journals',...result});
const external=producer({degraded:false});assert.equal(external.call('JRETIRE').error,0);
const ext=Buffer.from(external.source.subarray(0,128));ext[1]=35;external.write('SOURCE.TXT',0,ext);const changed=Buffer.from(external.image);inspect(external,3);assert.deepEqual(Buffer.from(external.image),changed);
rows.push({case:'completion witness never overwrites externally changed source; exact fresh physical CRC required'});
function rootWatch(r,cut=null) {
  const shadow=Buffer.from(r.image), events=[];
  r.m.sd.onWrite=image=>{
    const cmd=r.m.sd.getLastCommand();assert.equal(cmd.cmd,24);const off=cmd.arg*512;
    const file=word(r.m,s.JFILE),copy=file===s.JWFCB0?0:file===s.JWFCB1?1:-1;
    if(copy>=0&&Buffer.from(image.subarray(off,off+4)).toString('ascii')==='WIT1') {
      const old=Buffer.from(shadow.subarray(off,off+512)),next=Buffer.from(image.subarray(off,off+512));
      events.push({copy,lba:cmd.arg,differingBytes:old.reduce((n,b,i)=>n+(b!==next[i]),0)});
      if(cut&&copy===cut.copy) {
        assert.ok(volume(image,'A').find('EDIT.JA0'));assert.ok(volume(image,'A').find('EDIT.JA1'));
        const mixed=Buffer.from(next);
        for(let i=0;i<512;i++)if(cut.mode==='alternate'&&i%2||cut.mode==='prefix'&&i>=cut.prefix)mixed[i]=old[i];
        if(cut.mode==='damage')mixed[124]^=128;
        image.set(mixed,off);cut.hit=true;cut.lba=cmd.arg;
        cut.classification=mixed.equals(old)?'old':mixed.equals(next)?'new':cut.mode==='damage'?'damaged':'old/new mixture';
        throw new Cut();
      }
    }
    shadow.set(image.subarray(off,off+512),off);
  };
  return events;
}
const baseline=producer({degraded:false}), allocated=baseline.initialFree-volume(baseline.image,'A').freeBytes(), rootEvents=rootWatch(baseline);
assert.equal(baseline.call('JRETIRE').error,0);assert.equal(rootEvents.length,2);assert.deepEqual(rootEvents.map(x=>x.copy),[0,1]);
rows.push({case:'compact witnesses require one actual 512-byte data-sector write per 128-byte copy',rootEvents,allocatedBeforeWitness:allocated});
for(const copy of [0,1])for(const config of [{mode:'alternate'},...[0,1,73,125,512].map(prefix=>({mode:'prefix',prefix})),{mode:'damage'}]) {
  const r=producer({degraded:false}),cut={copy,...config};rootWatch(r,cut);
  assert.throws(()=>r.call('JRETIRE'),Cut);assert.ok(cut.hit);r.m.sd.onWrite=undefined;checkSource(r);recoverTwice(r);
  rows.push({case:'actual witness-sector write cut never deletes either journal; two fresh-ROM source recoveries',...cut});
}
const dirCut=producer({degraded:false});let cut=false;
dirCut.m.sd.onWrite=image=>{
  if(!volume(image,'A').find('EDIT.JA0')&&!volume(image,'A').find('EDIT.JA1')) {cut=true;throw new Cut();}
};
assert.throws(()=>dirCut.call('JRETIRE'),Cut);assert.ok(cut);dirCut.m.sd.onWrite=undefined;checkSource(dirCut);recoverTwice(dirCut);
rows.push({case:'whole completed directory-sector write removing last journal, before SD response, recovers from witnesses twice; no directory tearing claimed'});
const missing=producer({degraded:false});assert.equal(missing.call('JRETIRE').error,0);assert.ok(missing.bdos(19,s.JWFCB0)<4);assert.equal(missing.bdos(48,0),0);inspect(missing);recoverTwice(missing);
rows.push({case:'one absent witness copy still confirms exact completed source'});
const stale=producer({degraded:false});assert.equal(stale.call('JRETIRE').error,0);inspect(stale,3,2);
rows.push({case:'caller cannot adopt a completion record from another transaction sequence'});
const versions=producer({degraded:false});assert.equal(versions.call('JRETIRE').error,0);const oldRecord=Buffer.from(volume(versions.image,'A').read('EDIT.WT1'));
later(versions);assert.equal(versions.call('JRETIRE').error,0);versions.write('EDIT.WT1',0,oldRecord);inspect(versions,3,2);
rows.push({case:'two valid but different sequence records after journal deletion refuse ambiguous completion'});
const full=producer({degraded:false,reserve:allocated});assert.equal(volume(full.image,'A').freeBytes(),0);const fullResult=full.call('JRETIRE');assert.notEqual(fullResult.error,0);
assert.ok(volume(full.image,'A').find('EDIT.JA0'));assert.ok(volume(full.image,'A').find('EDIT.JA1'));checkSource(full);recoverTwice(full);
rows.push({case:'actual full data area blocks witness publication but retains both journals and correct source',...fullResult});
const directory=producer({degraded:false});
for(let i=0;i<512;i++) {
 const f=s.PUTBUF+512;for(let j=0;j<36;j++)directory.m.write(f+j,0);
 Buffer.from('F'+String(i).padStart(7,'0')+'TMP').forEach((b,j)=>directory.m.write(f+1+j,b));
 if(directory.bdos(22,f)===255)break;assert.ok(directory.bdos(16,f)<4);assert.notEqual(i,511);
}
const dirResult=directory.call('JRETIRE');assert.notEqual(dirResult.error,0);assert.ok(volume(directory.image,'A').find('EDIT.JA0'));assert.ok(volume(directory.image,'A').find('EDIT.JA1'));checkSource(directory);recoverTwice(directory);
rows.push({case:'actual full directory refuses witness creation without deleting journals',...dirResult});
const large=producer({degraded:false,length:65537}), largeHeader=header(large), largeResult=large.call('JRETIRE');
assert.equal(largeResult.error,0,JSON.stringify(largeResult));witness(large,largeHeader);checkSource(large);
const largeCold=inspect(large);assert.equal(largeCold.result.action,2);assert.equal(largeCold.c.m.read(s.RCWIT),1);recoverTwice(large);
rows.push({case:'65,537-byte completed source crosses 64 KiB and confirms exact physical padding from witnesses after both journal deletions',retire:largeResult,cold:largeCold.result});
const out=resolve(process.argv[2]??join(root,'build/ted-paged/witness.json'));mkdirSync(dirname(out),{recursive:true});
for(const[f,h]of Object.entries(sourceHashes))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h,`source changed ${f}`);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerHash);
writeFileSync(out,JSON.stringify({scope:'Fixed-size source completion witness publication and read-only cold verification; diagnostic explicit pins, not production session ownership or directory/controller/hardware qualification.',externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources:sourceHashes,runnerSha256:runnerHash,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Witness: ${rows.length} native cases passed; ${out}`);
