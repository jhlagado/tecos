// W04: paged-index scaling, reuse, and publication-boundary failures.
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

function rig(length = 65536, existing = false, fullDisk = false, suppliedSource = null, workspaceDrive = 0) {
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
  for (const name of ['WORKFCB', 'IXFCB1', 'IXFCB2']) m.write(names[name], workspaceDrive);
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

const r = rig(65536, false, false, null, 2);
const timings = [], sample = (caseName, fn) => {
  const start = r.m.cycles; fn();
  timings.push({ case: caseName, cycles: r.m.cycles - start,
    secondsAt4MHz: (r.m.cycles - start) / 4_000_000, nodes: get32(r.m, names.NODES) });
};
for (let i = 0; i < 160; i++) {
  const pos = i * 300;
  sample(`fragmenting insert ${i}`, () => assert.equal(r.insert(pos, Buffer.from('X')).error, 0));
  r.model = Buffer.concat([r.model.subarray(0, pos), Buffer.from('X'), r.model.subarray(pos)]);
}
assert.ok(get32(r.m, names.NODES) > 255, 'descriptor count crosses a byte boundary');
cases.push({ case: '320 fragments exceed both old 64 limit and byte-sized count', nodes: get32(r.m, names.NODES), sha256: r.check(r.model) });

// Alternate delete/insert, keeping a fragmented accepted document and
// reusing inactive index space; no host file mutation after boot.
for (let i = 160; i < 2048; i++) {
  sample(`mixed edit ${i}`, () => {
    if (i % 2 === 0) {
      assert.equal(r.remove(300, 1).error, 0);
      r.model = Buffer.concat([r.model.subarray(0, 300), r.model.subarray(301)]);
    } else {
      assert.equal(r.insert(300, Buffer.from('Y')).error, 0);
      r.model = Buffer.concat([r.model.subarray(0, 300), Buffer.from('Y'), r.model.subarray(300)]);
    }
  });
  if ((i + 1) % 256 === 0) {
    assert.deepEqual(r.read(295), r.model.subarray(295, 423));
    console.log(`W04: ${i + 1}/2048 accepted edits; ${get32(r.m, names.NODES)} descriptors`);
  }
}
cases.push({ case: '2048 mixed edits with paged metadata and full independent byte comparison', sha256: r.check(r.model) });
const b = volume(r.image, 'B');
const indexSizes = ['EDIT.IXA', 'EDIT.IXB'].map(name => b.read(name).length);
assert.ok(indexSizes.every(n => n <= Math.ceil(321 / 14) * 128), 'inactive generations reuse allocated records');
cases.push({ case: 'two index files stay at their descriptor high-water mark rather than growing per generation', indexSizes });

const failureRows = [];
for (const [fn, target] of [[33, 'IXACTIVE'], [34, 'IXSPARE'], [34, 'WORKFCB'],
  [16, 'IXSPARE'], [16, 'WORKFCB'], [48, 'index'], [48, 'log']]) {
  const f = rig(8192);
  assert.equal(f.insert(100, Buffer.from('accepted')).error, 0);
  f.model = Buffer.concat([f.model.subarray(0, 100), Buffer.from('accepted'), f.model.subarray(100)]);
  // Force a real index miss for the read-failure case.
  f.m.write(names.IXVALID, 0);
  const before = f.snapshot(), step = f.m.step.bind(f.m);
  let pending = null, injected = false, flushes = 0;
  f.m.step = () => {
    if (!pending && !injected && f.m.pc === 5 && f.cpu.c === fn) {
      const de = f.cpu.d * 256 + f.cpu.e;
      const address = ['IXACTIVE', 'IXSPARE'].includes(target) ? get16(f.m, names[target]) : names[target];
      const hit = fn === 48 ? ++flushes === (target === 'index' ? 1 : 2) : de === address;
      if (hit) pending = { pc: get16(f.m, f.cpu.sp), sp: f.cpu.sp + 2 };
    }
    const result = step();
    if (pending && f.m.pc === pending.pc && f.cpu.sp === pending.sp) {
      f.cpu.a = 255; f.cpu.l = 255; f.cpu.h = 1; injected = true; pending = null;
    }
    return result;
  };
  assert.equal(f.insert(700, Buffer.from('uncommitted')).error, 2);
  assert.ok(injected); f.m.step = step;
  assert.deepEqual(f.snapshot(), before);
  f.check(f.model);
  assert.equal(f.insert(700, Buffer.from('retry')).error, 0);
  f.model = Buffer.concat([f.model.subarray(0, 700), Buffer.from('retry'), f.model.subarray(700)]);
  f.check(f.model);
  failureRows.push({ fn, target });
}
cases.push({ case: 'index and data read/write/close/flush returned-status failures preserve active generation; retry succeeds', checks: failureRows });

// File ownership must be checked before creating any scratch file.
for (const name of ['EDIT.IXA', 'EDIT.IXB']) {
  const image = standardCard(), a = volume(image, 'A');
  const foreign = Buffer.from('foreign file must survive');
  a.write('PGEDIT.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.from('text\x1a'));
  a.write(name, foreign); const expected = Buffer.from(a.read(name));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('PGEDIT\r'); m.runUntil(() => m.pc === names.PARK, 1_000_000_000);
  cpu.sp = names.STACK - 2; m.write(cpu.sp, names.PARK & 255); m.write(cpu.sp + 1, names.PARK >> 8);
  cpu.pc = names.EDINIT; m.runUntil(() => m.pc === names.PARK, 1_000_000_000);
  assert.equal(m.read(names.EDERR), 4);
  assert.deepEqual(Buffer.from(volume(image, 'A').read(name)), expected);
  assert.equal(volume(image, 'A').list().some(f => f.name === 'EDIT.$$$'), false);
}
cases.push({ case: 'foreign index names refused before creating the data workspace' });

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/index.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native bounded-RAM streaming index reference; no Save, persistent undo or restart recovery',
  binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), descriptorPageBytes: 256,
  externalBuffersBytes: 3328, stackReservationBytes: 256,
  totalCodeStateBuffersStackBytes: bin.bytes.length + 3328 + 256,
  sources: Object.fromEntries(['cache.asm', 'edit.asm', 'spans.asm', 'index.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))), romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))),
  cases: cases.length, rows: cases, readComparisons, timings }, null, 2) + '\n');
console.log(`W04: ${cases.length} native index groups passed; ${out}`);
