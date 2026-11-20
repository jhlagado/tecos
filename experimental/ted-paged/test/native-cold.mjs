// Cold validation and repair: fresh machine; no restored transaction RAM.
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
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'rprobe.asm', out: 'RC.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [], measurements = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
function machine(image) {
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('RC\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const trace = [], sectors = { read: 0, write: 0 }, sdread = m.sym('SDREAD'), sdwrite = m.sym('SDWRITE'), base = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5) trace.push({ fn: cpu.c, de: cpu.d * 256 + cpu.e });
    if (m.pc === sdread) sectors.read++; if (m.pc === sdwrite) sectors.write++;
    return base();
  };
  const call = name => {
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8); cpu.pc = s[name];
    const cycles = m.cycles, traceStart = trace.length, sectorStart = { ...sectors }; m.runUntil(() => m.pc === s.PARK, 3_000_000_000, name); assert.deepEqual(m.violations, []);
    return { error: m.read(name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : name.startsWith('OV') ? s.OVERR : s.JERR),
      action: m.read(s.RCACTION), cycles: m.cycles - cycles, secondsAt4MHz: (m.cycles - cycles) / 4_000_000,
      sourceRecordWrites: trace.slice(traceStart).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length,
      sectors: { read: sectors.read - sectorStart.read, write: sectors.write - sectorStart.write } };
  };
  const bdos = (fn, param) => { m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8); call('OVCALL'); return m.read(s.OVRES); };
  const write = (name, record, bytes) => {
    const fcb = s.PUTBUF + 512, dma = s.PUTBUF;
    for (let j = 0; j < 36; j++) m.write(fcb + j, 0);
    const [base, ext = ''] = name.split('.'); Buffer.from(base.padEnd(8, ' ') + ext.padEnd(3, ' ')).forEach((b, i) => m.write(fcb + 1 + i, b));
    assert.ok(bdos(15, fcb) < 4); m.write(fcb + 33, record & 255); m.write(fcb + 34, record >> 8 & 255); m.write(fcb + 35, record >> 16);
    bytes.forEach((b, i) => m.write(dma + i, b)); assert.equal(bdos(26, dma), 0); assert.equal(bdos(34, fcb), 0);
    assert.ok(bdos(16, fcb) < 4); assert.equal(bdos(48, 0), 0);
  };
  const fault = (fn, target) => {
    const base = m.step.bind(m); let pending, injected = false;
    m.step = () => {
      if (!pending && !injected && m.pc === 5 && cpu.c === fn && (target === null || cpu.d * 256 + cpu.e === s[target]))
        pending = { pc: word(m, cpu.sp), sp: cpu.sp + 2 };
      const result = base();
      if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
        cpu.a = 255; cpu.l = 255; cpu.h = 1; cpu.b = 1; pending = null; injected = true;
      }
      return result;
    };
    return () => { m.step = base; assert.ok(injected); };
  };
  return { m, cpu, call, bdos, write, trace, image, fault };
}
function prepared(length = 8193, saveFirst = false) {
  const image = standardCard(), a = volume(image, 'A');
  const source = Buffer.from(Array.from({ length }, (_, i) => 65 + i % 26));
  a.write('RC.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([source, Buffer.from([26])]));
  const r = machine(image);
  for (const name of ['EDINIT', 'IDCAP', 'OVINIT']) assert.equal(r.call(name).error, 0);
  for (const at of [0, 100, 129, 1023, 1024, length - 1]) {
    put(r.m, s.EDITPOS, at); put(r.m, s.DELETE, 1); r.m.write(s.PUTLEN, 1); r.m.write(s.PUTLEN + 1, 0); r.m.write(s.PUTBUF, 33);
    assert.equal(r.call('EDREPL').error, 0); source[at] = 33;
  }
  let priorSaved;
  if (saveFirst) {
    assert.equal(r.call('JSAVE').error, 0); priorSaved = Buffer.from(volume(image, 'A').read('SOURCE.TXT'));
    for (const at of [1, 130]) {
      put(r.m, s.EDITPOS, at); put(r.m, s.DELETE, 1); r.m.write(s.PUTLEN, 1); r.m.write(s.PUTLEN + 1, 0); r.m.write(s.PUTBUF, 63);
      assert.equal(r.call('EDREPL').error, 0); source[at] = 63;
    }
    assert.equal(r.call('JRETIRE').error, 0);
  }
  assert.equal(r.call('JPREP').error, 0);
  return { ...r, target: source, priorSaved };
}
function inspect(image, error = 0, action = 1, configure = () => {}) {
  const bytes = Buffer.from(image), r = machine(image);
  for (const label of ['JREADY', 'JOWN', 'RCROOT', 'RCGOOD', 'EDOPEN', 'OVREADY']) assert.equal(r.m.read(s[label]), 0, label);
  assert.equal(wide(r.m, s.IDBASE), 0); configure(r);
  for (let i = 0; i < 2; i++) {
    const result = r.call('RCINSPEC'); assert.equal(result.error, error, JSON.stringify(result));
    measurements.push({ mode: 'inspect', fixtureCase: rows.length, iteration: i, ...result });
    if (!error) assert.equal(result.action, action);
    assert.deepEqual(Buffer.from(image), bytes, 'cold inspection never modifies card');
    assert.equal(r.trace.filter(t => [19, 22, 23, 30, 34].includes(t.fn)).length, 0, 'no write/mutation BDOS functions');
  }
  return r;
}
const p = prepared(); const original = Buffer.from(p.image);
inspect(Buffer.from(original)); rows.push({ case: 'fresh-ROM prepared journal: pinned source/transaction, zero live baseline, repeat read-only undo decision' });
p.m.write(s.JAFMODE, 1); assert.equal(p.call('JREPLAY').error, 0); const after = Buffer.from(p.image);
inspect(Buffer.from(after)); rows.push({ case: 'all target source writes persisted without terminal marker remains uncommitted' });
p.m.write(s.JMKIND, 1); assert.equal(p.call('JTERMIN').error, 0); const committed = Buffer.from(p.image);
inspect(Buffer.from(committed), 0, 2); rows.push({ case: 'fresh-ROM bound commit receipt is recognized, inspection repeat is idempotent' });
const mixed = machine(Buffer.from(original));
const rec = Buffer.from(volume(mixed.image, 'A').read('SOURCE.TXT').subarray(0, 128)); rec[0] = 33;
mixed.write('SOURCE.TXT', 0, rec); inspect(Buffer.from(mixed.image));
rows.push({ case: 'partially applied touched record accepts exact per-byte old/new mixture without trusting current logical EOF' });
rec[1] = 1; mixed.write('SOURCE.TXT', 0, rec); inspect(Buffer.from(mixed.image), 3);
rows.push({ case: 'unknown touched byte refuses destructive interpretation' });
const outside = machine(Buffer.from(original));
const unaffected = Buffer.from(volume(outside.image, 'A').read('SOURCE.TXT').subarray(512, 640)); unaffected[0] = 35;
outside.write('SOURCE.TXT', 4, unaffected); inspect(Buffer.from(outside.image), 3);
rows.push({ case: 'changed unaffected group fails reconstructed whole-source before/after CRCs' });
for (const [name, record] of [['EDIT.JA0', 0], ['EDIT.JA1', 0], ['EDIT.JA0', 8], ['EDIT.JA1', 12]]) {
  const f = machine(Buffer.from(original)), bytes = Buffer.from(volume(f.image, 'A').read(name).subarray(record * 128, (record + 1) * 128)); bytes[4] ^= 1;
  f.write(name, record, bytes); inspect(Buffer.from(f.image), 6); rows.push({ case: 'damaged copy without surviving terminal evidence refuses to guess rollback', name, record });
}
const noMate = machine(Buffer.from(original));
Buffer.from('EDIT    JA0').forEach((b, i) => noMate.m.write(s.PUTBUF + i + 1, b)); noMate.m.write(s.PUTBUF, 0);
for (let i = 12; i < 36; i++) noMate.m.write(s.PUTBUF + i, 0);
assert.ok(noMate.bdos(19, s.PUTBUF) < 4); assert.equal(noMate.bdos(48, 0), 0); inspect(Buffer.from(noMate.image), 6);
rows.push({ case: 'absent mate without terminal evidence refuses to guess rollback' });
inspect(Buffer.from(original), 3, 1, r => put(r.m, s.RCNONCE, 123)); rows.push({ case: 'wrong caller transaction pin is refused' });
inspect(Buffer.from(original), 7, 1, r => r.bdos(32, 1)); rows.push({ case: 'wrong user cannot adopt the journal: missing copies are refused', expected: 'no valid journal' });
const big = prepared(65537); inspect(Buffer.from(big.image)); rows.push({ case: 'complete reconstructed CRC validation crosses 64 KiB with partial final group' });
function recoverTwice(image, expected, expectedAction, seq = 1) {
  let repaired = false;
  for (let i = 0; i < 2; i++) {
    const r = machine(image); put(r.m, s.RCSEQ, seq); const result = r.call('RCRECOV');
    assert.equal(result.error, 0, JSON.stringify(result)); assert.equal(result.action, expectedAction);
    measurements.push({ mode: 'recover', fixtureCase: rows.length, iteration: i, ...result });
    assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), expected);
    const writes = r.trace.filter(t => t.fn === 34 && t.de === s.JSRCFCB).length;
    if (i === 0) repaired = writes > 0; else assert.equal(writes, 0, 'second fresh-machine recovery writes no source records');
  }
  return repaired;
}
const physicalBefore = Buffer.from(volume(original, 'A').read('SOURCE.TXT'));
const physicalAfter = Buffer.from(volume(after, 'A').read('SOURCE.TXT'));
assert.equal(recoverTwice(Buffer.from(original), physicalBefore, 3), false);
rows.push({ case: 'prepared unchanged source gains verified abort receipt; second fresh-boot recovery has zero source writes' });
assert.equal(recoverTwice(Buffer.from(after), physicalBefore, 3), true);
rows.push({ case: 'uncommitted fully applied source restores every latest-before byte; two fresh-ROM recoveries' });
const partial = machine(Buffer.from(original));
const partialRecord = Buffer.from(physicalBefore.subarray(0, 128)); partialRecord[0] = 33;
partial.write('SOURCE.TXT', 0, partialRecord);
assert.equal(recoverTwice(Buffer.from(partial.image), physicalBefore, 3), true);
rows.push({ case: 'partial current source is restored from checked current before-images; recovery repeated from disk' });
assert.equal(recoverTwice(Buffer.from(committed), physicalAfter, 2), false);
rows.push({ case: 'committed complete source is preserved, repeated cold recovery performs no source writes' });
const interruptedCommit = machine(Buffer.from(committed));
interruptedCommit.write('SOURCE.TXT', 0, physicalBefore.subarray(0, 128));
assert.equal(recoverTwice(Buffer.from(interruptedCommit.image), physicalAfter, 2), true);
rows.push({ case: 'valid commit selects after-images for old/new data mixture, then repeated recovery is read-only' });
for (const name of ['EDIT.JA0', 'EDIT.JA1']) {
  const f = machine(Buffer.from(committed)), bytes = Buffer.from(volume(f.image, 'A').read(name).subarray(0, 128)); bytes[4] ^= 1;
  f.write(name, 0, bytes); inspect(Buffer.from(f.image), 0, 2);
  f.write('SOURCE.TXT', 0, physicalBefore.subarray(0, 128));
  assert.equal(recoverTwice(Buffer.from(f.image), physicalAfter, 2), true);
  rows.push({ case: 'one fully checked committed survivor repairs mixed source; damaged mate is retained untouched', name });
}
for (const [fn, target] of [[34, 'JSRCFCB'], [16, 'JSRCFCB'], [20, 'IDFCB'], [16, 'JFCB0']]) {
  const f = machine(Buffer.from(after)), stop = f.fault(fn, target), result = f.call('RCRECOV'); stop();
  assert.equal(result.error, 6, JSON.stringify(result));
  recoverTwice(Buffer.from(f.image), physicalBefore, 3);
  rows.push({ case: 'cold repair API error after effects preserves journals and permits fresh-ROM repair retry', fn, target });
}
const uncertainMarker = machine(Buffer.from(original));
const markerRecord = volume(uncertainMarker.image, 'A').read('EDIT.JA0').length / 128 - 4;
const junk = Buffer.alloc(128); junk[0] = 84;
uncertainMarker.write('EDIT.JA0', markerRecord, junk); inspect(Buffer.from(uncertainMarker.image), 0, 1);
assert.equal(recoverTwice(Buffer.from(uncertainMarker.image),physicalBefore,3),false);
rows.push({ case: 'invalid terminal with exact before snapshot certifies abort without source writes' });
// Build an individually valid contradictory abort receipt through native CRC.
p.m.write(s.JMKIND, 2); assert.equal(p.call('JBUILDM').error, 0);
const abortMarker = Buffer.from(Array.from({length:512}, (_, i) => p.m.read(s.JMARK + i)));
const contradictory = machine(Buffer.from(committed)), last = volume(committed, 'A').read('EDIT.JA1').length / 128 - 4;
for (let i = 0; i < 4; i++) contradictory.write('EDIT.JA1', last + i, abortMarker.subarray(i * 128, (i + 1) * 128));
inspect(Buffer.from(contradictory.image), 3); rows.push({ case: 'individually valid contradictory commit and abort receipts refuse recovery' });
const damagedContradiction = machine(Buffer.from(contradictory.image));
const damagedPayload = Buffer.from(volume(damagedContradiction.image, 'A').read('EDIT.JA0').subarray(1024, 1152)); damagedPayload[0] ^= 1;
damagedContradiction.write('EDIT.JA0', 8, damagedPayload); inspect(Buffer.from(damagedContradiction.image), 3);
rows.push({ case: 'contradictory bound receipts are detected even when one payload copy is damaged' });
const receiptOnly = machine(Buffer.from(original));
const committedLog = Buffer.from(volume(committed, 'A').read('EDIT.JA0')), endRecord = committedLog.length / 128 - 4;
for (let i = 0; i < 4; i++) receiptOnly.write('EDIT.JA0', endRecord + i, committedLog.subarray((endRecord + i) * 128, (endRecord + i + 1) * 128));
const damagedBefore = Buffer.from(committedLog.subarray(1024, 1152)); damagedBefore[0] ^= 1;
receiptOnly.write('EDIT.JA0', 8, damagedBefore); inspect(Buffer.from(receiptOnly.image), 0, 2);
assert.equal(recoverTwice(Buffer.from(receiptOnly.image), physicalAfter, 2), true);
rows.push({ case: 'valid bound receipt survives damaged payload by using matching fully checked mate body' });
const later = prepared(8193, true); later.m.write(s.JAFMODE, 1); assert.equal(later.call('JREPLAY').error, 0);
assert.equal(recoverTwice(Buffer.from(later.image), later.priorSaved, 3, 2), true);
rows.push({ case: 'second transaction cold rollback restores latest saved bytes rather than initial immutable original; explicit new sequence pin' });
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/cold.json')); mkdirSync(dirname(out), { recursive: true });

for (const [f, hash] of Object.entries(sourceHashes)) assert.equal(sha(readFileSync(join(root, 'experimental/ted-paged/src', f))), hash, `changed during run: ${f}`);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))), runnerHash, 'runner changed during run');
writeFileSync(out, JSON.stringify({ scope: 'Cold fixed-size validation/repair with explicit fixture transaction pins. No unsaved-session, arbitrary torn-sector/directory/controller power-loss or hardware guarantee; production ownership is open.', externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes),
  externalCoreBuffersBytes: 3328, externalJournalBuffersBytes: 2560, externalColdBuffersBytes: 1024, stackReservationBytes: 256,
  sources: sourceHashes, runnerSha256: runnerHash,
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), measurementScope: 'Single native functional-case samples excluding boot/program load; ROM lower caches are not normalized; no hardware/statistical latency claim.', cases: rows.length, rows, measurements }, null, 2) + '\n');
console.log(`Cold recovery: ${rows.length} native cases passed; ${out}`);
