// W06 original-view primitive. Competing writes use real ROM, never host FS.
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
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'ovprobe.asm', out: 'OV.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));

function rig(length = 65536, { full = false, foreign = false, work = 1 } = {}) {
  const model = Buffer.from(Array.from({ length }, (_, i) => 65 + i % 26));
  const image = standardCard(), a = volume(image, 'A');
  a.write('OV.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([model, Buffer.from([26])]));
  if (foreign) a.write('EDIT.OVB', Buffer.from('unowned original backing'));
  if (full) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('OV\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const calls = {}, recordReads = { source: 0, backup: 0 }, sectors = { read: 0, write: 0 };
  const sdread = m.sym('SDREAD'), sdwrite = m.sym('SDWRITE'), step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5) {
      calls[cpu.c] = (calls[cpu.c] ?? 0) + 1;
      const de = cpu.d * 256 + cpu.e;
      if (cpu.c === 33 && de === s.OVSFCB) recordReads.source++;
      if (cpu.c === 33 && de === s.OVDFCB) recordReads.backup++;
    }
    if (m.pc === sdread) sectors.read++;
    if (m.pc === sdwrite) sectors.write++;
    return step();
  };
  const call = name => {
    const source = Buffer.from(volume(image, 'A').read('SOURCE.TXT')), start = m.cycles;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; m.runUntil(() => m.pc === s.PARK, 3_000_000_000, name);
    assert.deepEqual(m.violations, []);
    if (name !== 'OVCALL') assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), source);
    const field = name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : s.OVERR;
    return { error: m.read(field), cycles: m.cycles - start };
  };
  assert.equal(call('EDINIT').error, 0); assert.equal(call('IDCAP').error, 0);
  m.write(s.OVWORK, work);
  assert.equal(call('OVINIT').error, foreign ? 4 : 0);
  const backup = record => { put(m, s.OVREC, record); return call('OVBACK'); };
  const cold = () => { m.write(s.VALID0, 0); m.write(s.VALID1, 0); m.write(s.OVCVALID, 0); };
  const read = (at, n = 128) => {
    put(m, s.EDITPOS, at); m.write(s.READLEN, n); m.write(s.READLEN + 1, 0);
    const result = call('EDREAD'); assert.equal(result.error, 0, `original read ${at}`);
    return ram(m, s.READBUF, word(m, s.RCOUNT));
  };
  const check = (expected = model) => {
    assert.equal(wide(m, s.DOCLEN), expected.length);
    const beforeReads = { ...recordReads }, beforeSectors = { ...sectors };
    cold(); const start = m.cycles, actual = Buffer.alloc(expected.length);
    for (let at = 0; at < actual.length; at += 128) read(at).copy(actual, at);
    assert.deepEqual(actual, expected);
    return { bytes: expected.length, cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4_000_000,
      sourceRecordReads: recordReads.source - beforeReads.source, backupRecordReads: recordReads.backup - beforeReads.backup,
      sectors: { read: sectors.read - beforeSectors.read, write: sectors.write - beforeSectors.write } };
  };
  const bdos = (fn, param) => {
    m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8);
    call('OVCALL'); return m.read(s.OVRES);
  };
  const overwrite = (record, value) => {
    m.write(s.FCB + 33, record & 255); m.write(s.FCB + 34, record >> 8 & 255); m.write(s.FCB + 35, record >> 16);
    assert.equal(bdos(26, s.PUTBUF), 0); assert.equal(bdos(33, s.FCB), 0);
    m.write(s.PUTBUF, value);
    assert.equal(bdos(34, s.FCB), 0); assert.ok(bdos(16, s.FCB) < 4); assert.equal(bdos(48, 0), 0);
  };
  const state = () => ({ count: wide(m, s.OVCNT), tail: wide(m, s.OVTAIL),
    filter: ram(m, s.OVBLOOM, 128), docLength: wide(m, s.DOCLEN), nodes: wide(m, s.NODES) });
  const fault = (fn, target, occurrence = 1, corrupt = false) => {
    const base = m.step.bind(m); let pending = null, injected = false, seen = 0;
    m.step = () => {
      if (!pending && !injected && m.pc === 5 && cpu.c === fn &&
        (target === null || cpu.d * 256 + cpu.e === s[target]) && ++seen === occurrence)
        pending = { pc: word(m, cpu.sp), sp: cpu.sp + 2, dma: word(m, s.OVIOPTR) };
      const result = base();
      if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
        if (corrupt) m.write(pending.dma + 4, m.read(pending.dma + 4) ^ 1);
        else { cpu.a = 255; cpu.l = 255; cpu.h = 1; cpu.b = 1; }
        pending = null; injected = true;
      }
      return result;
    };
    return () => { m.step = base; assert.ok(injected); };
  };
  return { m, cpu, image, model, calls, call, backup, cold, read, check, bdos, overwrite, state, fault };
}

const r = rig(), before = { ...r.calls };
const firstRead = r.check();
assert.equal(r.calls[34] ?? 0, before[34] ?? 0, 'original reads never write source or backing');
assert.equal(wide(r.m, s.OVCNT), 0);
rows.push({ case: 'unbacked whole 64 KiB source uses negative filter and remains ordinary text', ...firstRead });
let backupCycles = 0;
for (const record of [0, 7, 8, 127, 128, 255, 256, 511]) {
  const result = r.backup(record); assert.equal(result.error, 0); backupCycles += result.cycles;
  r.overwrite(record, 33);
}
assert.equal(wide(r.m, s.OVCNT), 8);
assert.equal(volume(r.image, 'A').read('EDIT.OVB').length, 8 * 512);
assert.notDeepEqual(Buffer.from(volume(r.image, 'A').read('SOURCE.TXT')).subarray(0, 65536), r.model);
rows.push({ case: 'eight guarded records survive real source overwrites and cold original-view reads', backupCycles,
  backupSecondsAt4MHz: backupCycles / 4_000_000, ...r.check() });
const accepted = r.state(), writes = r.calls[34];
assert.equal(r.backup(0).error, 0); assert.equal(r.calls[34], writes);
r.overwrite(0, 34); assert.deepEqual(r.state(), accepted); r.check();
rows.push({ case: 'repeated source overwrite retains first original before-image without another backup write' });
assert.equal(r.call('IDCAP').error, 0);
assert.notEqual(wide(r.m, s.IDBASE), wide(r.m, s.OVOWNER));
assert.equal(r.call('IDVERIFY').error, 0); r.check();
rows.push({ case: 'refreshing current-source identity leaves original owner and bytes intact' });
put(r.m, s.EDITPOS, 1023); r.m.write(s.PUTLEN, 3); r.m.write(s.PUTLEN + 1, 0);
Buffer.from('xyz').forEach((b, i) => r.m.write(s.PUTBUF + i, b));
assert.equal(r.call('EDINSERT').error, 0);
const edited = Buffer.concat([r.model.subarray(0, 1023), Buffer.from('xyz'), r.model.subarray(1023)]);
rows.push({ case: 'private span insertion combines with original view after source overwrite', ...r.check(edited) });
assert.equal(r.backup(2).error, 0); r.overwrite(2, 35);
rows.push({ case: 'out-of-order new original backup retains every original/private-edit byte', ...r.check(edited) });
console.log('Original view: sparse source overwrites, identity refresh and private editing passed');

const collision = rig(131073); assert.equal(collision.backup(0).error, 0); collision.overwrite(0, 33);
assert.deepEqual(collision.read(131072), collision.model.subarray(131072));
assert.equal(wide(collision.m, s.OVCNT), 1);
rows.push({ case: 'filter collision above 128 KiB scans checked headers then falls through to correct source' });
const hintCollision = rig(65537);
for (const rec of [0, 512]) { assert.equal(hintCollision.backup(rec).error, 0); hintCollision.overwrite(rec, 33); }
rows.push({ case: 'hint collision across 64 KiB falls back to full checked lookup, never to wrong source', ...hintCollision.check() });

const large = rig();
for (let rec = 0; rec < 129; rec++) { assert.equal(large.backup(rec).error, 0); large.overwrite(rec, 33); }
assert.equal(wide(large.m, s.OVTAIL), 516);
assert.equal(volume(large.image, 'A').read('EDIT.OVB').length, 66048);
// Apply the same real-ROM read/drain sequence before both measurements.
// In particular, reopening a previously modified extent may rewrite its
// directory entry even after a successful earlier close/flush.
function precondition(r) {
  assert.equal(r.bdos(26, s.READBUF), 0);
  for (const [fcb, last] of [[s.OVDFCB, (wide(r.m, s.OVCNT) - 1) * 4], [s.OVSFCB, wide(r.m, s.OVSIZE) - 1]]) {
    for (const rec of [0, last]) {
      r.m.write(fcb + 33, rec & 255); r.m.write(fcb + 34, rec >> 8 & 255); r.m.write(fcb + 35, rec >> 16);
      assert.equal(r.bdos(33, fcb), 0);
    }
  }
  assert.equal(r.bdos(48, 0), 0);
}
large.m.write(s.OVFAST, 0);
precondition(large);
const linear = large.check();
large.m.write(s.OVFAST, 1);
precondition(large);
const hinted = large.check();
assert.ok(hinted.backupRecordReads < linear.backupRecordReads / 8);
assert.ok(hinted.cycles < linear.cycles);
rows.push({ case: 'backup packets cross 64 KiB with complete comparison in both equal-RAM modes', linear, hinted,
  ratio: linear.cycles / hinted.cycles, comparison: 'same native binary and RAM; same source/log first/last-record read and flush preconditioning; only hint flag changes; PG1/payload caches cleared, lower ROM caches not reset' });
console.log('Original view: 129 backups cross 64 KiB and every original byte matches');

for (const [fn, target, occurrence] of [[33, 'OVSFCB', 1], [34, 'OVDFCB', 1], [34, 'OVDFCB', 4],
  [16, 'OVDFCB', 1], [48, null, 1], [33, 'OVDFCB', 1], [33, 'OVDFCB', 2], [33, 'OVDFCB', 4]]) {
  const f = rig(8192); assert.equal(f.backup(0).error, 0); f.overwrite(0, 33);
  const state = f.state(), stop = f.fault(fn, target, occurrence);
  assert.equal(f.backup(2).error, 2); stop(); assert.deepEqual(f.state(), state); f.check();
  assert.equal(f.backup(2).error, 0); f.overwrite(2, 33); f.check();
  rows.push({ case: 'failed private append preserves accepted original view; retry succeeds', fn, target, occurrence });
}
for (const occurrence of [1, 2]) {
  const f = rig(8192), state = f.state(), stop = f.fault(33, 'OVDFCB', occurrence, true);
  assert.equal(f.backup(2).error, 2); stop(); assert.deepEqual(f.state(), state); f.check();
  rows.push({ case: 'corrupt returned backup header/payload fails readback before publication', occurrence });
}
for (const occurrence of [1, 2]) {
  const f = rig(8192); assert.equal(f.backup(0).error, 0); f.overwrite(0, 33); f.cold();
  const stop = f.fault(33, 'OVDFCB', occurrence, true);
  put(f.m, s.EDITPOS, 0); f.m.write(s.READLEN, 1); f.m.write(s.READLEN + 1, 0);
  assert.equal(f.call('EDREAD').error, 2); stop(); f.check();
  rows.push({ case: 'corrupt returned header/payload refuses wrong fallback to changed source; retry succeeds', occurrence });
}
const full = rig(8192, { full: true }), fullState = full.state();
assert.equal(full.backup(0).error, 2); assert.deepEqual(full.state(), fullState); full.check();
rows.push({ case: 'actual full-card backup failure retains accepted state and readable source' });
const foreign = rig(128, { foreign: true });
assert.match(Buffer.from(volume(foreign.image, 'A').read('EDIT.OVB')).toString(), /^unowned original backing/);
assert.equal(word(foreign.m, s.PGHOOK), 0);
rows.push({ case: 'foreign backup file refused and no source hook installed' });
const work = rig(8192, { work: 2 }); assert.equal(work.backup(0).error, 0); work.overwrite(0, 33); work.check();
assert.equal(volume(work.image, 'B').read('EDIT.OVB').length, 512);
rows.push({ case: 'explicit B backup with source A preserves ordinary source and original view' });
const context = rig(8192); assert.equal(context.backup(0).error, 0); context.overwrite(0, 33);
assert.equal(context.bdos(32, 1), 0);
const ioBefore = context.calls[33] ?? 0;
assert.equal(context.backup(1).error, 3); assert.equal(context.calls[33] ?? 0, ioBefore);
assert.equal(context.bdos(32, 0), 0); context.check();
context.m.write(s.OVWORK, 2); assert.equal(context.backup(1).error, 3);
context.m.write(s.OVWORK, 1); context.check();
rows.push({ case: 'changed user/work drive rejected without reading wrong backing; original view survives restoration' });
assert.equal(context.call('EDCLOSE').error, 0); assert.equal(context.backup(0).error, 5);
context.call('PGOPEN'); assert.equal(context.m.read(s.ERROR), 0); assert.equal(word(context.m, s.PGHOOK), 0);
rows.push({ case: 'closed editor rejects backup; new source open clears the old provider hook' });

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/original.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native immutable original-record view only; no source Save, current-before-image journal, restart recovery or hardware qualification',
  externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), externalCoreBuffersBytes: 3328, stackReservationBytes: 256,
  sources: Object.fromEntries(['ovprobe.asm', 'orig.asm', 'edit.asm', 'cache.asm', 'spans.asm', 'index.asm', 'idcore.asm', 'crc32.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))),
  cases: rows.length, rows }, null, 2) + '\n');
console.log(`Original view: ${rows.length} native cases passed; ${out}`);
