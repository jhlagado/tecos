// Same-binary/RAM selective live source writes; rollback keeps complete groups.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { crc32 } from 'node:zlib';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const files = ['jsprobe.asm','jio.asm','jprep.asm','jcheck.asm','japply.asm','jwcore.asm','ovprobe.asm','orig.asm','edit.asm','cache.asm','spans.asm','index.asm','idcore.asm','crc32.asm'];
const sourceHashes=Object.fromEntries(files.map(f=>[f,sha(readFileSync(join(root,'experimental/ted-paged/src',f)))]));
const runnerHash=sha(readFileSync(fileURLToPath(import.meta.url)));
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'jsprobe.asm', out: 'JS.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));
function rig(length = 8192, { foreign = false, full = false, directoryFull = false, sub = true } = {}) {
  const model = Buffer.from(Array.from({ length }, (_, i) => 65 + i % 26));
  const image = standardCard(), a = volume(image, 'A');
  a.write('JS.COM', bin.bytes); a.write('SOURCE.TXT', sub ? Buffer.concat([model, Buffer.from([26])]) : model);
  if (foreign) a.write('EDIT.JA1', Buffer.from('foreign journal'));
  if (full) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  const physical = Buffer.from(a.read('SOURCE.TXT'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('JS\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const trace = [], step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5) trace.push({ fn: cpu.c, de: cpu.d * 256 + cpu.e, phase: m.read(s.JPHASE), record: wide(m, s.JRNUM) });
    return step();
  };
  const call = name => {
    const start = m.cycles, traceStart = trace.length;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; m.runUntil(() => m.pc === s.PARK, 4_000_000_000, name);
    assert.deepEqual(m.violations, []);
    const field = name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : name.startsWith('OV') ? s.OVERR : s.JERR;
    return { error: m.read(field), result: m.read(s.JRESULT), phase: m.read(s.JPHASE), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4_000_000, sourceRecordWrites: trace.slice(traceStart).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length };
  };
  for (const name of ['EDINIT', 'IDCAP', 'OVINIT']) assert.equal(call(name).error, 0, name);
  const edit = (at, text) => {
    const data = Buffer.from(text); put(m, s.EDITPOS, at); put(m, s.DELETE, data.length);
    m.write(s.PUTLEN, data.length & 255); m.write(s.PUTLEN + 1, data.length >> 8);
    data.forEach((b, i) => m.write(s.PUTBUF + i, b));
    assert.equal(call('EDREPL').error, 0); data.copy(model, at);
  };
  const source = () => Buffer.from(volume(image, 'A').read('SOURCE.TXT'));
  const check = () => {
    m.write(s.VALID0, 0); m.write(s.VALID1, 0); m.write(s.OVCVALID, 0);
    for (let at = 0; at < model.length; at += 128) {
      put(m, s.EDITPOS, at); m.write(s.READLEN, 128); m.write(s.READLEN + 1, 0);
      assert.equal(call('EDREAD').error, 0);
      assert.deepEqual(ram(m, s.READBUF, word(m, s.RCOUNT)), model.subarray(at, at + 128));
    }
  };
  const fault = (fn, target, occurrence = 1, phase = null, corrupt = false) => {
    const base = m.step.bind(m); let pending, injected = false, seen = 0;
    m.step = () => {
      if (!pending && !injected && m.pc === 5 && cpu.c === fn &&
          (target === null || cpu.d * 256 + cpu.e === s[target]) &&
          (phase === null || m.read(s.JPHASE) === phase) && ++seen === occurrence)
        pending = { pc: word(m, cpu.sp), sp: cpu.sp + 2, dma: word(m, s.JBUF) };
      const result = base();
      if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
        if (corrupt) m.write(pending.dma + 4, m.read(pending.dma + 4) ^ 1);
        else { cpu.a = 255; cpu.l = 255; cpu.h = 1; cpu.b = 1; }
        pending = null; injected = true;
      }
      return result;
    };
    return () => { m.step = base; assert.ok(injected, `fault ${fn} ${target} ${occurrence} phase ${phase}`); };
  };
  const bdos = (fn, param) => {
    m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8);
    call('OVCALL'); return m.read(s.OVRES);
  };
  const fillDirectory = () => {
    // Allocate through ROM rather than changing the live card from the host.
    const fcb = s.PUTBUF;
    for (let i = 0; i < 256; i++) {
      for (let j = 0; j < 36; j++) m.write(fcb + j, 0);
      Buffer.from(`F${String(i).padStart(7, '0')}TMP`).forEach((b, j) => m.write(fcb + 1 + j, b));
      if (bdos(22, fcb) === 255) return;
      assert.ok(bdos(16, fcb) < 4);
    }
    assert.fail('directory did not fill');
  };
  return { m, image, model, physical, trace, call, edit, source, check, fault, bdos, fillDirectory };
}
function journals(r, before) {
  const expected = Buffer.from(before); r.model.copy(expected); expected.fill(26, r.model.length, Math.ceil(r.model.length / 128) * 128);
  const copies = ['EDIT.JA0', 'EDIT.JA1'].map(n => Buffer.from(volume(r.image, 'A').read(n)));
  assert.deepEqual(copies[0], copies[1]);
  const j = copies[0], header = j.subarray(0, 512), count = header.readUInt32LE(48);
  assert.equal(header.toString('ascii', 0, 4), 'TJH1');
  assert.equal(crc32(header.subarray(0, 508)), header.readUInt32LE(508));
  assert.equal(header.readUInt32LE(40), crc32(before)); assert.equal(header.readUInt32LE(44), crc32(expected));
  assert.equal(j.length, 1024 + count * 1536);
  assert.equal(crc32(j.subarray(512, 512 + count * 1536)), header.readUInt32LE(52));
  for (let i = 0; i < count; i++) {
    const p = j.subarray(512 + i * 1536, 512 + (i + 1) * 1536), at = p.readUInt32LE(4) * 128;
    assert.equal(crc32(p.subarray(0, 508)), p.readUInt32LE(508));
    assert.equal(crc32(p.subarray(512, 1024)), p.readUInt32LE(16));
    assert.equal(crc32(p.subarray(1024)), p.readUInt32LE(20));
    const n = p[8] * 128;
    assert.deepEqual(p.subarray(512, 512 + n), before.subarray(at, at + n));
    assert.deepEqual(p.subarray(1024, 1024 + n), expected.subarray(at, at + n));
  }
  return { groups: count, journalBytesEach: j.length, expected };
}

const pop=n=>{let k=0;for(;n;n>>=1)k+=n&1;return k;};
for(let mask=0;mask<16;mask++) {
  const samples=[];
  for(const skip of [0,1]) {
    const r=rig(512,{sub:false});r.m.write(s.JSKIP,skip);
    for(let record=0;record<4;record++)if(mask&(1<<record))r.edit(record*128+63,'!');
    const v=volume(r.image,'A'),block=v.find('SOURCE.TXT').entries[0].blocks[0];
    const lba=(v.data.byteOffset-r.image.byteOffset+block*v.blockBytes)/512;assert.equal(lba,Math.floor(lba));
    let physicalWrites=0;r.m.sd.onWrite=()=>{if(r.m.sd.getLastCommand().arg===lba)physicalWrites++;};
    const at=r.trace.length,result=r.call('JSAVE');r.m.sd.onWrite=undefined;
    assert.equal(result.error,0,JSON.stringify(result));assert.equal(result.result,mask?2:1);
    const expected=mask?(skip?Array.from({length:4},(_,n)=>n).filter(n=>mask&(1<<n)):[0,1,2,3]):[];
    const written=r.trace.slice(at).filter(t=>t.fn===34&&t.de===s.JSRCFCB&&t.phase===2).map(t=>t.record);
    assert.deepEqual(written,expected);assert.equal(result.sourceRecordWrites,expected.length);assert.equal(physicalWrites,expected.length);
    assert.deepEqual(r.source(),r.model);r.check();
    let journalSha256=null;if(mask){const j=journals(r,r.physical);assert.equal(j.groups,1);assert.equal(j.journalBytesEach,2560);journalSha256=sha(Buffer.from(volume(r.image,'A').read('EDIT.JA0')));}
    samples.push({skip,mask,...result,writtenRecords:written,physicalSourceSectorWrites:physicalWrites,sourceSha256:sha(r.source()),journalSha256});
  }
  assert.equal(samples[0].sourceSha256,samples[1].sourceSha256);assert.equal(samples[0].journalSha256,samples[1].journalSha256);
  rows.push({case:'all sixteen full-group dirty masks, exact source attempts/device writes and unchanged complete serialized recovery images',mask,dirtyRecords:pop(mask),samples});
}
for(const occurrence of [1,2]) {
  const r=rig(512,{sub:false});r.edit(63,'!');r.edit(447,'?');const at=r.trace.length;
  const stop=r.fault(34,'JSRCFCB',occurrence,2);const result=r.call('JSAVE');stop();
  assert.equal(result.error,2);assert.equal(result.result,3);assert.deepEqual(r.source(),r.physical);r.check();
  const rollback=r.trace.slice(at).filter(t=>t.fn===34&&t.de===s.JSRCFCB&&t.phase===6).map(t=>t.record);
  assert.deepEqual(rollback,[0,1,2,3]);assert.equal(result.sourceRecordWrites,occurrence+4);
  const retry=r.call('JSAVE');assert.equal(retry.error,0);assert.equal(retry.sourceRecordWrites,2);assert.deepEqual(r.source(),r.model);r.check();
  rows.push({case:'returned write error after first/last dirty record restores every group record, preserving accepted edits for retry',occurrence,...result,rollbackRecords:rollback,retry});
}
const damaged=rig(512,{sub:false});damaged.edit(63,'!');
const stop=damaged.fault(33,'JFCB0',1,2,true);const damagedResult=damaged.call('JSAVE');stop();
assert.notEqual(damagedResult.error,0);assert.equal(damagedResult.sourceRecordWrites,0);assert.deepEqual(damaged.source(),damaged.physical);damaged.check();
rows.push({case:'damaged replay packet is rejected before selective source writes',...damagedResult});
for(const length of [1025,65537]) {
  const samples=[];
  for(const skip of [0,1]) {
    const r=rig(length);r.m.write(s.JSKIP,skip);r.edit(length-1,'!');const result=r.call('JSAVE');assert.equal(result.error,0);
    assert.equal(result.sourceRecordWrites,1);const j=journals(r,r.physical);assert.equal(j.groups,1);assert.deepEqual(r.source(),j.expected);r.check();
    samples.push({skip,...result,sourceSha256:sha(r.source()),journalSha256:sha(Buffer.from(volume(r.image,'A').read('EDIT.JA0')))});
  }
  assert.equal(samples[0].sourceSha256,samples[1].sourceSha256);assert.equal(samples[0].journalSha256,samples[1].journalSha256);
  rows.push({case:'short final existing group including beyond 64 KiB never grows physical source',length,samples});
}
const out=resolve(process.argv[2]??join(root,'build/ted-paged/skip.json'));mkdirSync(dirname(out),{recursive:true});
for(const[f,h]of Object.entries(sourceHashes))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerHash);
writeFileSync(out,JSON.stringify({scope:'Same binary/total-RAM JSKIP comparison for live source writes; complete recovery packets retained; rollback/cold writes unoptimized. Selected API/data-sector/reset coverage is separate, not arbitrary directory/controller/hardware qualification.',node:process.version,externalHintBytes: 2048, externalCrcTableBytes:1024,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources:sourceHashes,runnerSha256:runnerHash,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Selective writes: ${rows.length} native cases passed; ${out}`);
