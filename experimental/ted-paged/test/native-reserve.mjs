// W05: compare design-time allocation bounds with real ROM reservations.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
import { saveCost, capacity } from '../cost.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const modelSha256 = sha(readFileSync(join(root, 'experimental/ted-paged/cost.mjs')));
const runnerSha256 = sha(readFileSync(fileURLToPath(import.meta.url)));
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'resv.asm', out: 'RESV.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [], failures = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const geometry = v => ({ blockRecords: 1 << v.g.dpb.bsh, extentRecords: 128 * (v.g.dpb.exm + 1) });

function rig({ drive = 'A', full = false, foreign = false, fullDirectory = false } = {}) {
  const image = standardCard(), a = volume(image, 'A');
  a.write('RESV.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([Buffer.alloc(65536, 65), Buffer.from([26])]));
  if (foreign) a.write('RSV3.$$$', Buffer.from('foreign allocation must survive'));
  if (full) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  if (fullDirectory) {
    for (let i = 0; a.scan().length < a.entries; i++) a.write(`E${String(i).padStart(7, '0')}.TMP`, Buffer.alloc(0));
  }
  const source = Buffer.from(a.read('SOURCE.TXT'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('RESV\r'); m.runUntil(() => m.pc === s.PARK, 100_000_000);
  m.write(s.RWDRV, drive.charCodeAt(0) - 64);
  const call = name => {
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; const start = m.cycles;
    m.runUntil(() => m.pc === s.PARK, 10_000_000_000, name);
    assert.deepEqual(m.violations, []);
    assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), source);
    return { error: m.read(s.RERR), cycles: m.cycles - start };
  };
  const beforeInfo = Uint8Array.from(image);
  assert.equal(call('RINFO').error, 0);
  assert.deepEqual(image, beforeInfo);
  const w = volume(image, drive), g = geometry(w);
  assert.equal(wide(m, s.RPHYS), source.length / 128);
  assert.equal(1 << m.read(s.RBSH), g.blockRecords);
  assert.equal(128 * (m.read(s.REXM) + 1), g.extentRecords);
  assert.equal(word(m, s.RDRM) + 1, w.entries);
  assert.equal(wide(m, s.RDFREE), w.freeBytes() / 128);
  m.write(s.FN, 25); m.write(s.PARAM, 0); m.write(s.PARAM + 1, 0);
  call('INVOKE'); assert.equal(m.read(s.RESULT), 0, 'query restores logical default A');
  const configure = lengths => {
    assert.ok(lengths.length <= 8); m.write(s.RFILES, lengths.length);
    lengths.forEach((n, i) => put(m, s.RLENS + 4 * i, n));
  };
  return { image, m, cpu, call, configure, drive, g };
}

for (const [drive, layout, dirty] of [
  ...['A', 'B'].flatMap(d => ['split', 'append'].flatMap(l => [[d, l, 1], [d, l, 3]])),
  ['B', 'append', 512],
]) {
  const r = rig({ drive });
  const p = { class: 1, sourceLogicalBytes: 65536, bytes: 65536, dirtyRecords: dirty,
    dataRecordWrites: dirty, firstDifferentByte: 0 };
  const cost = saveCost(p, { source: geometry(volume(r.image, 'A')), work: r.g,
    sourceDrive: 'A', workDrive: drive, physicalRecords: wide(r.m, s.RPHYS), layout }).candidates[0];
  const freeBefore = wide(r.m, s.RDFREE);
  assert.equal(capacity(cost, { A: volume(r.image, 'A').freeBytes() / 128, B: volume(r.image, 'B').freeBytes() / 128 }), true);
  r.configure(cost.workFiles.map(f => f.records));
  const base = r.m.step.bind(r.m), calls = {}, sectors = { read: 0, write: 0 };
  const read = r.m.sym('SDREAD'), write = r.m.sym('SDWRITE');
  r.m.step = () => {
    if (r.m.pc === 5) calls[r.cpu.c] = (calls[r.cpu.c] ?? 0) + 1;
    if (r.m.pc === read) sectors.read++;
    if (r.m.pc === write) sectors.write++;
    return base();
  };
  const result = r.call('RRESERVE'); r.m.step = base;
  assert.equal(result.error, 0); assert.equal(r.m.read(s.RVALID), 1);
  const w = volume(r.image, drive);
  for (const [i, f] of cost.workFiles.entries()) {
    const actual = Buffer.from(w.read(`RSV${i}.$$$`));
    assert.equal(actual.length, f.records * 128); assert.ok(actual.every(b => b === 0));
    assert.equal(w.find(`RSV${i}.$$$`).entries.length, f.directoryEntries);
  }
  const consumed = freeBefore - w.freeBytes() / 128;
  assert.equal(consumed, cost.additionalAllocatedRecordsByDrive[drive]);
  assert.deepEqual(w.verify(), []);
  assert.equal(calls[26], 1, 'reservation uses fixed DMA');
  rows.push({ drive, layout, dirtyRecords: dirty, reservedLogicalRecords: cost.workFiles.reduce((a, f) => a + f.records, 0),
    allocatedRecords: consumed, directoryEntries: cost.requiredNewWorkDirectoryEntries, cycles: result.cycles,
    secondsAt4MHz: result.cycles / 4_000_000, bdosCalls: calls, sectors });
  console.log(`Reservation: ${drive} ${layout} ${dirty} dirty: ${consumed * 128} allocated bytes`);
}

for (const type of ['foreign', 'full', 'fullDirectory']) {
  const r = rig({ [type]: true }); r.configure([8, 8, 8, 8]);
  const before = Uint8Array.from(r.image);
  assert.equal(r.call('RRESERVE').error, type === 'foreign' ? 4 : 2);
  assert.equal(r.m.read(s.RVALID), 0);
  if (type === 'foreign') assert.deepEqual(r.image, before);
  failures.push({ case: type, sourcePreserved: true });
}
for (const fn of [15, 22, 34, 16, 48, 33]) {
  const r = rig(); r.configure([4, 4, 4, 4]);
  const before = Uint8Array.from(r.image), base = r.m.step.bind(r.m);
  let pending = null, injected = false;
  r.m.step = () => {
    if (!injected && !pending && r.m.pc === 5 && r.cpu.c === fn)
      pending = { pc: word(r.m, r.cpu.sp), sp: r.cpu.sp + 2 };
    const result = base();
    if (pending && r.m.pc === pending.pc && r.cpu.sp === pending.sp) {
      r.cpu.a = 255; r.cpu.l = 255; r.cpu.h = 1; r.cpu.b = 1; pending = null; injected = true;
    }
    return result;
  };
  assert.equal(r.call('RRESERVE').error, 2); assert.ok(injected); r.m.step = base;
  assert.equal(r.m.read(s.RVALID), 0);
  if (fn === 15) assert.deepEqual(r.image, before, 'directory error is not an absent name');
  failures.push({ case: 'returned-status reservation failure', fn, sourcePreserved: true });
}
const invalid = rig(); invalid.configure([131073]);
const invalidBefore = Uint8Array.from(invalid.image);
assert.equal(invalid.call('RRESERVE').error, 1); assert.deepEqual(invalid.image, invalidBefore);
failures.push({ case: 'oversize reservation refused before filesystem mutation' });
for (const mismatch of ['drive', 'user']) {
  const r = rig(); r.configure([1]);
  if (mismatch === 'drive') r.m.write(s.RWDRV, 2);
  else {
    r.m.write(s.FN, 32); r.m.write(s.PARAM, 1); r.m.write(s.PARAM + 1, 0);
    r.call('INVOKE'); assert.equal(r.m.read(s.RESULT), 0);
  }
  const before = Uint8Array.from(r.image);
  assert.equal(r.call('RRESERVE').error, 1); assert.deepEqual(r.image, before);
  failures.push({ case: `capacity context ${mismatch} mismatch refused before filesystem mutation` });
}

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/reservation.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native allocation/zero-fill reservation only; not journal validity, Save, recovery or hardware qualification',
  model: 'packet-layout-v1', binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes),
  sources: Object.fromEntries(['resv.asm', 'bdprobe.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  runnerSha256, modelSha256,
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length + failures.length, rows, failures }, null, 2) + '\n');
console.log(`Reservation: ${rows.length} allocation/timing and ${failures.length} failure cases passed; ${out}`);
