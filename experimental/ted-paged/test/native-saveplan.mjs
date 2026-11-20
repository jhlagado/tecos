// W05: native read-only plans compared with an independent text oracle.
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
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'svprobe.asm', out: 'PGEDIT.COM' });
assert.equal(bin.code, 0, bin.console);
const names = Object.fromEntries(symbols(bin.dbg));
assert.equal(names.SVEND - names.SVSTATS, 39, 'planner reset covers its complete stats block');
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
  const snapshot = () => ({ length: get32(m, names.DOCLEN), count: get32(m, names.NODES),
    tail: get32(m, names.TAIL), active: get16(m, names.IXACTIVE), implicit: m.read(names.IXFIRST) });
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

function oracle(old, current) {
  const rows = [], sectors = new Set();
  let first = 0xffffffff, writes = 0, removed = 0;
  for (let at = 0; at < Math.max(old.length, current.length); at += 128) {
    const before = Buffer.alloc(128, 26), after = Buffer.alloc(128, 26);
    old.subarray(at, at + 128).copy(before); current.subarray(at, at + 128).copy(after);
    const limit = Math.min(128, Math.max(old.length, current.length) - at);
    let changed = false;
    for (let i = 0; i < limit; i++) if (before[i] !== after[i]) {
      changed = true; first = Math.min(first, at + i);
    }
    if (changed) {
      if (at < current.length) { writes++; sectors.add(Math.floor(at / 512)); }
      else removed++;
    }
    rows.push({ at, changed, before, after });
  }
  return { rows, first, writes, removed, sectors: sectors.size, dirty: rows.filter(r => r.changed).length };
}

function plan(f, expectedClass, name) {
  const expected = oracle(f.model, f.current), snapshot = f.snapshot();
  const beforeImage = Uint8Array.from(f.image), step = f.m.step.bind(f.m), calls = {};
  f.m.step = () => { if (f.m.pc === 5) calls[f.cpu.c] = (calls[f.cpu.c] ?? 0) + 1; return step(); };
  const start = f.m.cycles;
  f.call('SVRESET'); assert.equal(f.m.read(names.SVERR), 0);
  for (const row of expected.rows) {
    assert.equal(get32(f.m, names.SVCUR), row.at);
    f.call('SVNEXT'); assert.equal(f.m.read(names.SVERR), 0);
    assert.equal(f.m.read(names.SVDONE), 0);
    assert.equal(f.m.read(names.SVCHANGE), Number(row.changed));
    assert.deepEqual(bytes(f.m, names.SVNEW, 128), row.after);
    assert.deepEqual(bytes(f.m, names.SVOLD, 128), row.before);
  }
  f.call('SVNEXT'); assert.equal(f.m.read(names.SVDONE), 1);
  assert.equal(f.m.read(names.SVCLASS), expectedClass, name);
  for (const [field, value] of [['SVFIRST', expected.first], ['SVWRITES', expected.writes],
    ['SVREMOVE', expected.removed], ['SVSECTS', expected.sectors], ['SVDIRTY', expected.dirty],
    ['SVRECS', expected.rows.length]]) assert.equal(get32(f.m, names[field]), value, `${name}: ${field}`);
  const cycles = f.m.cycles - start;
  f.m.step = step;
  assert.equal(calls[34] ?? 0, 0); assert.equal(calls[21] ?? 0, 0);
  assert.equal(calls[22] ?? 0, 0); assert.equal(calls[19] ?? 0, 0); assert.equal(calls[23] ?? 0, 0);
  assert.deepEqual(f.snapshot(), snapshot);
  assert.deepEqual(f.image, beforeImage, 'dry run leaves the whole card byte-identical');
  cases.push({ case: name, class: expectedClass, sourceLogicalBytes: f.model.length,
    sourcePhysicalRecords: volume(f.image, 'A').read('SOURCE.TXT').length / 128,
    lastOutputRecordChanged: f.current.length > 0 && expected.rows.some(row =>
      row.at === Math.floor((f.current.length - 1) / 128) * 128 && row.changed),
    bytes: f.current.length, dirtyRecords: expected.dirty,
    dataRecordWrites: expected.writes, logical512ByteSectors: expected.sectors, removedRecords: expected.removed,
    firstDifferentByte: expected.first, cycles, secondsAt4MHz: cycles / 4_000_000, bdosCalls: calls });
}

function edited(length) { const f = rig(length); f.current = Buffer.from(f.model); return f; }
function insert(f, at, data) {
  assert.equal(f.insert(at, data).error, 0);
  f.current = Buffer.concat([f.current.subarray(0, at), data, f.current.subarray(at)]);
}
function remove(f, at, count) {
  assert.equal(f.remove(at, count).error, 0);
  f.current = Buffer.concat([f.current.subarray(0, at), f.current.subarray(at + count)]);
}
function replace(f, at, count, data) {
  set32(f.m, names.EDITPOS, at); set32(f.m, names.DELETE, count);
  f.m.write(names.PUTLEN, data.length & 255); f.m.write(names.PUTLEN + 1, data.length >> 8);
  data.forEach((b, i) => f.m.write(names.PUTBUF + i, b));
  assert.equal(f.call('EDREPL').error, 0);
  f.current = Buffer.concat([f.current.subarray(0, at), data, f.current.subarray(at + count)]);
}

plan(edited(65536), 0, 'unchanged exact 64 KiB plans no source writes');
const stable = edited(65536); replace(stable, 1023, 2, Buffer.from('xy')); replace(stable, 65535, 1, Buffer.from('z'));
plan(stable, 1, 'same-offset replacements across page/record boundaries');
const append = edited(65536); insert(append, 65536, Buffer.from('a'));
plan(append, 2, 'append grows beyond 64 KiB');
const grow = edited(65536); insert(grow, 1024, Buffer.from('insert'));
plan(grow, 3, 'middle insertion identifies affected suffix');
const shrink = edited(8193); remove(shrink, 0, 3);
plan(shrink, 4, 'deletion shifts suffix and requires smaller logical file');
const balanced = edited(8193); remove(balanced, 100, 77); insert(balanced, 5000, Buffer.alloc(77, 88));
plan(balanced, 5, 'balanced size hides shifted original spans');
const restored = edited(4097); insert(restored, 100, Buffer.from('temporary')); remove(restored, 100, 9);
plan(restored, 0, 'effective unchanged history plans no data writes');
const partial = edited(255); replace(partial, 254, 1, Buffer.from('!'));
plan(partial, 1, 'partial final record is exposed with SUB fill');
const early = edited(254); replace(early, 0, 1, Buffer.from('!'));
plan(early, 1, 'early replacement leaves final logical record unchanged; Save must still budget canonical padding');
const directImage = Uint8Array.from(partial.image);
partial.call('SVPLAN'); assert.equal(partial.m.read(names.SVERR), 0);
assert.equal(partial.m.read(names.SVDONE), 1);
assert.equal(get32(partial.m, names.SVWRITES), 1);
assert.deepEqual(partial.image, directImage);
const empty = edited(4097); remove(empty, 0, 4097); plan(empty, 4, 'delete all: no output records, all old records removed');
plan(edited(0), 0, 'empty unchanged file');
const newFile = edited(0); insert(newFile, 0, Buffer.from('new\r\n')); plan(newFile, 2, 'empty document becomes ordinary text');

const fault = edited(8192); replace(fault, 100, 1, Buffer.from('!'));
fault.call('SVRESET'); const before = fault.snapshot();
const step = fault.m.step.bind(fault.m); let pending = null, injected = false;
fault.m.write(names.IXVALID, 0); fault.m.write(names.FINGER, 0);
fault.m.step = () => {
  if (!pending && !injected && fault.m.pc === 5 && fault.cpu.c === 33)
    pending = { pc: get16(fault.m, fault.cpu.sp), sp: fault.cpu.sp + 2 };
  const result = step();
  if (pending && fault.m.pc === pending.pc && fault.cpu.sp === pending.sp) {
    fault.cpu.a = 255; fault.cpu.l = 255; fault.cpu.h = 1; pending = null; injected = true;
  }
  return result;
};
fault.call('SVNEXT'); assert.equal(fault.m.read(names.SVERR), 2); assert.ok(injected);
fault.m.step = step; assert.deepEqual(fault.snapshot(), before);
assert.equal(fault.m.read(names.SVREADY), 0);
plan(fault, 1, 'read failure invalidates incomplete plan; complete retry preserves document');

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/saveplan.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native read-only byte/record planning reference, not implemented Save or recovery',
  costModelLimits: 'Logical record/sector lower bounds only; allocation, fragmented physical mapping, source validation, recovery, close/flush traffic not included',
  binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), plannerExternalBufferBytes: 256,
  sources: Object.fromEntries(['svprobe.asm', 'saveplan.asm', 'index.asm', 'spans.asm', 'cache.asm', 'edit.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))),
  cases: cases.length, rows: cases }, null, 2) + '\n');
console.log(`W05: ${cases.length} native planning cases passed; ${out}`);
