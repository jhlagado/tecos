// Native live retirement + persisted SD-sector cut model; no host FS repair.
import assert from 'node:assert/strict';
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
  return { m, cpu, image, trace, faults, call, write };
}
function producer({ degraded = true, abort = false } = {}) {
  const image = standardCard(), a = volume(image, 'A'), model = Buffer.from(Array.from({length:1025}, (_, i) => 65 + i % 26));
  a.write('RT.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([model, Buffer.from([26])])); a.write('KEEP.BIN', keeper);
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
  return { ...r, source, marker0, markRecord, abort };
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
function recoverTwice(r) {
  for (let i = 0; i < 2; i++) {
    const c = machine(r.image), result = c.call('RCRECOV'); assert.equal(result.error, 0, JSON.stringify(result)); assert.equal(result.action, r.abort ? 3 : 2);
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
const healthy = producer({degraded:false}), healthyResult = healthy.call('JRETIRE'); assert.equal(healthyResult.error, 0);
assert.equal(healthyResult.journalRecordWriteAttempts, 0); assert.equal(healthyResult.sourceRecordWriteAttempts, 0); checkSource(healthy);
rows.push({ case:'healthy terminal pair is validated and retired without rewriting either marker or source', ...healthyResult });
const normal = producer(), physicalWrites = sectorWatch(normal), normalResult = normal.call('JRETIRE');
assert.equal(normalResult.error, 0); assert.equal(normalResult.journalRecordWriteAttempts, 4); assert.equal(normalResult.sourceRecordWriteAttempts, 0); checkSource(normal);
assert.ok(physicalWrites.length > 0); assert.equal(normal.m.read(s.JOWN), 0);
rows.push({ case:'degraded committed pair repairs only mate 1 then validates and retires; receipt 0 physically unchanged', ...normalResult, markerSectorWrites:physicalWrites });
console.log(`Retirement baseline: ${physicalWrites.length} mate-sector writes`);
for (const abort of [false, true]) {
  const configs = Array.from({length:physicalWrites.length}, (_,i) => ({occurrence:i+1,mode:'alternate'}));
  configs.push(...[0,1,19,255,511,512].map(prefix => ({occurrence:1,mode:'prefix',prefix})), {occurrence:1,mode:'damage'});
  for (const config of configs) {
    const r = producer({abort}), writes = sectorWatch(r, config);
    assert.throws(() => r.call('JRETIRE'), Cut); assert.ok(config.hit); checkSource(r);
    assert.deepEqual(Buffer.from(volume(r.image,'A').read('EDIT.JA0').subarray(r.markRecord*128,r.markRecord*128+512)),r.marker0);
    r.m.sd.onWrite = undefined; recoverTwice(r);
    rows.push({ case:'actual SD-sector callback cut during live mate repair preserves trusted receipt and source; two fresh-ROM recoveries', abort, ...config, observedWrites:writes });
  }
}
for (const [name,record] of [['EDIT.JA0',0],['EDIT.JA1',0],['EDIT.JA0',8],['EDIT.JA1',8]]) {
  const r = producer(), bytes = Buffer.from(volume(r.image,'A').read(name).subarray(record*128,(record+1)*128)); bytes[4] ^= 1; r.write(name,record,bytes);
  const foreign = Buffer.from(volume(r.image,'A').read(name)), result = r.call('JRETIRE'); assert.equal(result.error,7);
  assert.equal(result.journalRecordWriteAttempts,0); assert.deepEqual(Buffer.from(volume(r.image,'A').read(name)),foreign); checkSource(r);
  rows.push({case:'damaged/foreign header or body refused before any receipt mutation or deletion',name,record,...result});
}
for (const fn of [16,48,19]) {
  const r=producer(); r.faults.push({fn,target:fn===48?null:fn===19?'JFCB0':'JFCB1',mode:'after'});
  const result=r.call('JRETIRE'); assert.notEqual(result.error,0); assert.ok(r.faults.at(-1).hit); checkSource(r); recoverTwice(r);
  rows.push({case:'retirement close/flush/delete error after real effects retains recoverable terminal proof',fn,...result});
}
const contradiction=producer(); contradiction.m.write(s.JMKIND,2); assert.equal(contradiction.call('JBUILDM').error,0);
const opposite=ram(contradiction.m,s.JMARK,512);
for(let i=0;i<4;i++) contradiction.write('EDIT.JA1',contradiction.markRecord+i,opposite.subarray(i*128,(i+1)*128));
const contradictoryBytes=Buffer.from(volume(contradiction.image,'A').read('EDIT.JA1')), contradictoryResult=contradiction.call('JRETIRE');
assert.equal(contradictoryResult.error,3); assert.equal(contradictoryResult.journalRecordWriteAttempts,0); checkSource(contradiction);
assert.deepEqual(Buffer.from(volume(contradiction.image,'A').read('EDIT.JA1')),contradictoryBytes);
rows.push({case:'valid contradictory mate terminal is refused before receipt writes or deletion',...contradictoryResult});
const damagedReceipt=producer(), receiptRecord=Buffer.from(damagedReceipt.marker0.subarray(0,128)); receiptRecord[0]^=1;
damagedReceipt.write('EDIT.JA0',damagedReceipt.markRecord,receiptRecord); const damagedResult=damagedReceipt.call('JRETIRE');
assert.equal(damagedResult.error,7); assert.equal(damagedResult.journalRecordWriteAttempts,0); checkSource(damagedReceipt);
rows.push({case:'missing valid trusted receipt prevents mate repair',...damagedResult});
for(const context of ['user','drive']) {
  const r=producer();
  if(context==='user') { r.m.write(s.OVFN,32); r.m.write(s.OVPARAM,1); r.m.write(s.OVPARAM+1,0); r.call('OVCALL'); }
  else r.m.write(s.JFCB1,2);
  const result=r.call('JRETIRE'); assert.equal(result.error,3); assert.equal(result.journalRecordWriteAttempts,0); checkSource(r);
  rows.push({case:'changed user or bound work drive refuses retirement before foreign I/O',context,...result});
}
const removed=producer(); removed.faults.push({fn:19,target:'JFCB1',mode:'after'}); const removedResult=removed.call('JRETIRE');
assert.notEqual(removedResult.error,0); checkSource(removed);
assert.equal(volume(removed.image,'A').find('EDIT.JA0'),undefined); assert.equal(volume(removed.image,'A').find('EDIT.JA1'),undefined);
const noReceipt=machine(removed.image), missingResult=noReceipt.call('RCINSPEC'); assert.equal(missingResult.error,0);assert.equal(missingResult.action,2);assert.equal(noReceipt.m.read(s.RCWIT),1); checkSource(removed);
rows.push({case:'second delete completed before error retains exact-source completion proof in durable witnesses',...removedResult});
const out=resolve(process.argv[2]??join(root,'build/ted-paged/retire.json')); mkdirSync(dirname(out),{recursive:true});
for(const[f,h]of Object.entries(sourceHashes)) assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h,`source changed: ${f}`);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerHash);
writeFileSync(out,JSON.stringify({scope:'Live retirement and selected persisted allocated marker-data-sector old/new/damage + reset model. Producer uses explicit pre-effect API refusal for degraded mate, and post-effect source error for abort. No arbitrary directory/controller/hardware power-loss guarantee.',externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources:sourceHashes,runnerSha256:runnerHash,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Retirement: ${rows.length} native cases passed; ${out}`);
