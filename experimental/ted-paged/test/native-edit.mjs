// Native PG2 prototype: the host is a byte-array oracle and prepares cards;
// the Z80 engine performs mapping, edits and all filesystem I/O itself.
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
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'edit.asm', out: 'PGEDIT.COM' });
assert.equal(bin.code, 0, bin.console);
const names = Object.fromEntries(symbols(bin.dbg));
const get16 = (m, at) => m.read(at) | m.read(at + 1) << 8;
const get32 = (m, at) => (m.read(at) + m.read(at + 1) * 256 + m.read(at + 2) * 65536 + m.read(at + 3) * 16777216) >>> 0;
const set32 = (m, at, value) => { for (let i = 0; i < 4; i++) m.write(at + i, value >>> (i * 8) & 255); };
const bytes = (m, at, length) => Buffer.from(Array.from({ length }, (_, i) => m.read(at + i)));
const cases = [];
const readComparisons = [];
const openMeasurements = [];

function rig(length = 65536, existing = false, fullDisk = false, suppliedSource = null) {
  const source = suppliedSource === null
    ? Buffer.from(Array.from({ length }, (_, i) => i % 2048 === 2047 ? 13 : i % 2048 === 0 && i ? 10 : 65 + i % 26))
    : Buffer.from(suppliedSource);
  length = source.length;
  const image = standardCard(), a = volume(image, 'A');
  a.write('PGEDIT.COM', bin.bytes);
  a.write('SOURCE.TXT', Buffer.concat([source, Buffer.from([26])]));
  if (existing) a.write('EDIT.$$$', Buffer.from('keep existing workspace'));
  if (fullDisk) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  const sourceFile = Buffer.from(a.read('SOURCE.TXT'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('PGEDIT\r');
  m.runUntil(() => m.pc === names.START, 1_000_000_000, 'PG2 COM load');
  const openStart = m.cycles;
  m.runUntil(() => m.pc === names.PARK, 1_000_000_000, 'PG2 source scan');
  openMeasurements.push({ bytes: length, cycles: m.cycles - openStart,
    secondsAt4MHz: (m.cycles - openStart) / 4_000_000,
    scope: 'PG1 source length scan through SUB, excluding COM load and workspace creation' });
  assert.equal(get32(m, names.LENGTH), source.length);
  const call = entry => {
    cpu.sp = names.STACK - 2;
    m.write(cpu.sp, names.PARK & 255); m.write(cpu.sp + 1, names.PARK >> 8);
    cpu.pc = names[entry];
    const start = m.cycles;
    m.runUntil(() => m.pc === names.PARK, 1_000_000_000, `PG2 ${entry}`);
    assert.deepEqual(m.violations, []);
    assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), sourceFile);
    return { error: m.read(names.EDERR), cycles: m.cycles - start };
  };
  const initial = call('EDINIT');
  assert.equal(initial.error, existing ? 4 : 0);
  const snapshot = () => ({ length: get32(m, names.DOCLEN), count: m.read(names.NODES),
    tail: get32(m, names.TAIL), live: bytes(m, names.LIVE, 64 * 9) });
  const insert = (pos, data) => {
    set32(m, names.EDITPOS, pos);
    m.write(names.PUTLEN, data.length & 255); m.write(names.PUTLEN + 1, data.length >> 8);
    data.forEach((b, i) => m.write(names.PUTBUF + i, b));
    return call('EDINSERT');
  };
  const remove = (pos, count) => { set32(m, names.EDITPOS, pos); set32(m, names.DELETE, count); return call('EDDELETE'); };
  const read = (pos, count = 128) => {
    set32(m, names.EDITPOS, pos);
    m.write(names.READLEN, count & 255); m.write(names.READLEN + 1, count >> 8);
    const result = call('EDREAD');
    assert.equal(result.error, 0, `read ${pos}`);
    return bytes(m, names.READBUF, get16(m, names.RCOUNT));
  };
  const check = model => {
    const start = m.cycles;
    assert.equal(get32(m, names.DOCLEN), model.length);
    const actual = Buffer.alloc(model.length);
    for (let at = 0; at < model.length; at += 128) read(at).copy(actual, at);
    assert.deepEqual(actual, model);
    assert.equal(read(model.length).length, 0);
    readComparisons.push({ bytes: model.length, cycles: m.cycles - start,
      secondsAt4MHz: (m.cycles - start) / 4_000_000,
      scope: 'full validation read through the public 128-byte API, including span lookup and page misses' });
    return sha(actual);
  };
  return { m, cpu, image, call, insert, remove, read, check, snapshot, model: source, initial };
}

const r = rig();
let model = r.model;
for (const [pos, data] of [[1023, Buffer.from('\r\nINSERT')], [65535, Buffer.from('cross64K')], [0, Buffer.from('front')]]) {
  const result = r.insert(pos, data); assert.equal(result.error, 0);
  model = Buffer.concat([model.subarray(0, pos), data, model.subarray(pos)]);
  assert.deepEqual(r.read(Math.max(0, pos - 2), 32), model.subarray(Math.max(0, pos - 2), Math.max(0, pos - 2) + 32));
  cases.push({ case: 'insert at record/page/64K boundary or start', pos, bytes: data.length, ...result });
}
assert.ok(model.length > 65536);
const grownHash = r.check(model);
cases.push({ case: 'complete grown document byte comparison', bytes: model.length, sha256: grownHash });
for (const [pos, count] of [[1000, 3073], [model.length - 3073 - 5, 5], [0, 5]]) {
  const result = r.remove(pos, count); assert.equal(result.error, 0);
  model = Buffer.concat([model.subarray(0, pos), model.subarray(pos + count)]);
  cases.push({ case: 'delete across pages or at document ends', pos, count, ...result });
}
cases.push({ case: 'complete document after multi-page deletion', bytes: model.length, sha256: r.check(model) });

let seed = 0x12345678;
const random = max => { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed % max; };
for (let i = 0; i < 16; i++) {
  const pos = random(model.length + 1);
  if (i % 2) {
    const count = Math.min(random(2500), model.length - pos);
    assert.equal(r.remove(pos, count).error, 0);
    model = Buffer.concat([model.subarray(0, pos), model.subarray(pos + count)]);
  } else {
    const data = Buffer.alloc(1 + random(128), 33 + random(80));
    assert.equal(r.insert(pos, data).error, 0);
    model = Buffer.concat([model.subarray(0, pos), data, model.subarray(pos)]);
  }
  const at = Math.max(0, Math.min(pos - 2, model.length));
  assert.deepEqual(r.read(at), model.subarray(at, at + 128));
}
cases.push({ case: '16 seeded mixed edits with full independent comparison', bytes: model.length, sha256: r.check(model) });

for (const action of [() => r.insert(model.length + 1, Buffer.from('bad')), () => r.remove(0, model.length + 1),
  () => r.insert(0, Buffer.alloc(1025)), () => r.remove(0xffffffff, 1)]) {
  const before = r.snapshot(); assert.equal(action().error, 1); assert.deepEqual(r.snapshot(), before);
}
cases.push({ case: 'out-of-range edits preserve active map, length and log tail' });
assert.equal(r.remove(0, 0).error, 0);
assert.equal(r.insert(model.length, Buffer.from('end')).error, 0);
model = Buffer.concat([model, Buffer.from('end')]);
assert.deepEqual(r.read(model.length - 3), Buffer.from('end'));
assert.equal(r.remove(0, model.length).error, 0);
assert.equal(r.check(Buffer.alloc(0)), sha(Buffer.alloc(0)));
assert.equal(r.insert(0, Buffer.from('new document')).error, 0);
assert.equal(r.check(Buffer.from('new document')), sha(Buffer.from('new document')));
assert.equal(r.call('EDCLOSE').error, 0);
set32(r.m, names.EDITPOS, 0);
assert.equal(r.call('EDREAD').error, 5);
cases.push({ case: 'zero edits, EOF insertion, delete all, insert into empty and close' });

for (const fn of [34, 16, 48]) {
  const f = rig(4096), before = f.snapshot();
  const step = f.m.step.bind(f.m); let pending = null, injected = false;
  f.m.step = () => {
    if (!injected && pending === null && f.m.pc === 5 && f.cpu.c === fn)
      pending = { ret: get16(f.m, f.cpu.sp), sp: f.cpu.sp + 2 };
    const result = step();
    if (pending && f.m.pc === pending.ret && f.cpu.sp === pending.sp) {
      f.cpu.a = 255; f.cpu.l = 255; f.cpu.h = 1; pending = null; injected = true;
    }
    return result;
  };
  assert.equal(f.insert(100, Buffer.from('must not appear')).error, 2);
  assert.ok(injected); f.m.step = step;
  assert.deepEqual(f.snapshot(), before);
  f.check(f.model);
  assert.equal(f.insert(100, Buffer.from('retry')).error, 0);
  f.model = Buffer.concat([f.model.subarray(0, 100), Buffer.from('retry'), f.model.subarray(100)]);
  f.check(f.model);
  cases.push({ case: 'returned write/close/flush failure leaves edit uncommitted; retry works', fn });
}

const full = rig(4096);
let rejected = false;
for (let i = 0; i < 64; i++) {
  const before = full.snapshot(), image = Uint8Array.from(full.image);
  const result = full.insert(i * 30, Buffer.from('X'));
  if (result.error) {
    assert.equal(result.error, 3); assert.deepEqual(full.snapshot(), before);
    assert.deepEqual(full.image, image, 'capacity rejection happens before disk I/O');
    rejected = true; break;
  }
  full.model = Buffer.concat([full.model.subarray(0, i * 30), Buffer.from('X'), full.model.subarray(i * 30)]);
}
assert.ok(rejected);
full.check(full.model);
cases.push({ case: 'bounded descriptor capacity rejects before I/O without changing live document' });
const existing = rig(0, true);
assert.match(Buffer.from(volume(existing.image, 'A').read('EDIT.$$$')).toString('latin1'), /^keep existing workspace/);
cases.push({ case: 'pre-existing workspace refused and preserved' });

const merge = rig(4096);
assert.equal(merge.insert(1024, Buffer.from('split')).error, 0);
assert.equal(merge.remove(1024, 5).error, 0);
assert.equal(merge.m.read(names.NODES), 1, 'adjacent original spans coalesce');
merge.check(merge.model);
cases.push({ case: 'delete inserted span rejoins contiguous original spans' });

const disk = rig(4096, false, true), diskBefore = disk.snapshot();
assert.equal(disk.insert(2047, Buffer.from('full disk')).error, 2);
assert.deepEqual(disk.snapshot(), diskBefore);
disk.check(disk.model);
cases.push({ case: 'actual disk-full insertion preserves accepted map and document' });

const readFault = rig(4096);
assert.equal(readFault.insert(1023, Buffer.from('log read')).error, 0);
const accepted = readFault.snapshot(), readStep = readFault.m.step.bind(readFault.m);
let readPending = null, readInjected = false;
readFault.m.step = () => {
  if (!readInjected && readPending === null && readFault.m.pc === 5 && readFault.cpu.c === 33)
    readPending = { ret: get16(readFault.m, readFault.cpu.sp), sp: readFault.cpu.sp + 2 };
  const result = readStep();
  if (readPending && readFault.m.pc === readPending.ret && readFault.cpu.sp === readPending.sp) {
    readFault.cpu.a = 255; readFault.cpu.l = 255; readFault.cpu.h = 1;
    readPending = null; readInjected = true;
  }
  return result;
};
set32(readFault.m, names.EDITPOS, 1023);
readFault.m.write(names.READLEN, 8); readFault.m.write(names.READLEN + 1, 0);
assert.equal(readFault.call('EDREAD').error, 2);
assert.ok(readInjected); readFault.m.step = readStep;
assert.deepEqual(readFault.snapshot(), accepted);
assert.deepEqual(readFault.read(1023, 8), Buffer.from('log read'));
cases.push({ case: 'working-record read failure preserves document; retry reloads invalid cache' });

const append = rig(0);
for (let i = 0; i < 65; i++) {
  const data = Buffer.alloc(1024, 33 + i);
  assert.equal(append.insert(append.model.length, data).error, 0);
  append.model = Buffer.concat([append.model, data]);
}
assert.equal(append.m.read(names.NODES), 1, 'contiguous log appends merge without growing the map');
assert.equal(get32(append.m, names.TAIL), 66560, 'append offsets cross 64 KiB without wrap');
append.check(append.model);
cases.push({ case: '65 maximum-size appends cross 64 KiB in the edit store, coalesce and compare every byte' });

for (const [name, text] of [
  ['CRLF and final newline', Buffer.from('one\r\ntwo\r\n')],
  ['LF with no final newline', Buffer.from('one\ntwo')],
  ['bare CR preserved', Buffer.from('one\rtwo\r')],
  ['mixed newlines preserved', Buffer.from('one\r\ntwo\nthree\rfour')],
  ['long line has no record width limit', Buffer.alloc(8193, 65)],
  ['tabs and opaque 8-bit/control bytes preserved', Buffer.from([9, 65, 0, 128, 255, 13, 10])],
]) {
  const textRig = rig(0, false, false, text);
  assert.equal(textRig.check(text), sha(text));
  cases.push({ case: `text contract: ${name}` });
}
const sub = rig(128), subBefore = sub.snapshot(), subImage = Uint8Array.from(sub.image);
assert.equal(sub.insert(1, Buffer.from([65, 26, 66])).error, 6);
assert.deepEqual(sub.snapshot(), subBefore);
assert.deepEqual(sub.image, subImage, 'reserved text EOF rejected before any file operation');
sub.check(sub.model);
cases.push({ case: 'text contract: inserted SUB is rejected before I/O and leaves accepted document intact' });

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/pg2.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ kind: 'PG2 native span-edit prototype', scope: 'No UI, Save, undo, power-loss recovery or adoption claim',
  sources: Object.fromEntries(['edit.asm', 'spans.asm', 'cache.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes),
  tasSha256: sha(readFileSync(join(root, 'dist/TAS.COM'))), romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))),
  descriptorBytes: 2 * 64 * 9, originalCacheBytes: 2048, insertBufferBytes: 1024, readBuffersBytes: 256,
  stackReservationBytes: 256, addressSpanEnd: names.LOGBUF + 128, cases: cases.length, openMeasurements, readComparisons, rows: cases }, null, 2) + '\n');
console.log(`PG2: ${cases.length} native edit cases passed; ${out}`);
