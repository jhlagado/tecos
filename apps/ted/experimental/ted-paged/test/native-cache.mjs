// PG1: executable Z80 document-cache tests on the real TEC-OS ROM and SD model.
// No BDOS filesystem trap; the host prepares files and calls exported API entries.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync, mkdirSync, rmSync, copyFileSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { tmpdir } from 'node:os';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/pg1.json'));
const rows = [];
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const source = Uint8Array.from({ length: 65536 }, (_, i) => i % 42 === 40 ? 13 : i % 42 === 41 ? 10 : 65 + i % 26);
const get32 = (m, at) => (m.read(at) + m.read(at + 1) * 256 + m.read(at + 2) * 65536 + m.read(at + 3) * 16777216) >>> 0;
const set32 = (m, at, value) => { for (let i = 0; i < 4; i++) m.write(at + i, (value >>> (i * 8)) & 255); };

async function binary(bits) {
  const dir = mkdtempSync(join(tmpdir(), 'ted-pg1-'));
  try {
    copyFileSync(join(root, 'experimental/ted-paged/src/cache.asm'), join(dir, 'cache.asm'));
    writeFileSync(join(dir, 'probe.asm'), `PAGEBITS EQU ${bits}\n%INCLUDE "cache.asm"\n`);
    const r = await assemble({ dir, root: 'probe.asm', out: 'PGPROBE.COM' });
    assert.equal(r.code, 0, r.console);
    return { bytes: r.bytes, names: Object.fromEntries(symbols(r.dbg)) };
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

function rig(binary, bytes) {
  const image = standardCard();
  const a = volume(image, 'A');
  a.write('PGPROBE.COM', binary.bytes);
  if (bytes !== null) a.write('SOURCE.TXT', bytes, { text: true });
  const m = boot(image), cpu = m.cpu.cpu, names = binary.names;
  let physicalReads = 0;
  const step = m.step.bind(m);
  m.step = () => { if (m.pc === m.sym('SDREAD')) physicalReads++; return step(); };
  m.type('PGPROBE\r');
  m.runUntil(() => m.pc === names.PARK, 500_000_000, 'PG1 open/park');
  assert.equal(m.read(names.ERROR), bytes === null ? 2 : 0);
  if (bytes !== null) assert.equal(get32(m, names.LENGTH), bytes.indexOf(26) < 0 ? bytes.length : bytes.indexOf(26));
  const call = (entry, budget = 40_000_000) => {
    const start = m.cycles, beforeReads = physicalReads;
    cpu.sp = names.STACK - 2;
    m.write(cpu.sp, names.PARK & 255);
    m.write(cpu.sp + 1, names.PARK >> 8);
    cpu.pc = names[entry];
    m.runUntil(() => m.pc === names.PARK, budget, `PG1 ${entry}`);
    return { value: cpu.a, error: m.read(names.ERROR), cycles: m.cycles - start, physicalReads: physicalReads - beforeReads };
  };
  const read = offset => { set32(m, names.OFFSET, offset); return call('PGGET'); };
  const stats = () => Object.fromEntries(['HITS', 'MISSES', 'READS'].map(k => [k.toLowerCase(), get32(m, names[k])]));
  return { m, names, read, call, stats };
}

for (const bits of [10, 11]) {
  const bin = await binary(bits), pageBytes = 1 << bits;
  const r = rig(bin, source), { m, names, read, stats } = r;
  const cold = read(10);
  assert.equal(cold.error, 0); assert.equal(cold.value, source[10]);
  assert.equal(stats().reads, pageBytes / 128);
  const warm = read(11);
  assert.equal(warm.error, 0); assert.equal(warm.value, source[11]);
  assert.equal(warm.physicalReads, 0);
  const first = stats();
  assert.equal(read(pageBytes + 1).value, source[pageBytes + 1]);
  assert.equal(read(0).value, source[0]);
  assert.deepEqual(stats(), { hits: first.hits + 1, misses: first.misses + 1, reads: first.reads + pageBytes / 128 });
  // Both sides of a boundary remain resident; reverse scrolling does not thrash.
  const before = stats();
  for (let i = 0; i < 80; i++) assert.equal(read(pageBytes - 1 + i % 2).error, 0);
  assert.equal(stats().misses, before.misses);
  // Force replacement and cross FCB extents, 32 KiB and 16-bit offset boundaries.
  const points = [pageBytes * 2, pageBytes + 7, 127, 128, 16383, 16384, 32767, 32768, 65534, 65535];
  for (const pos of points) {
    const got = read(pos);
    assert.equal(got.error, 0, `read ${pos}`);
    assert.equal(got.value, source[pos], `byte ${pos}`);
  }
  assert.equal(read(65536).error, 1, 'exclusive EOF does not wrap to zero');
  assert.equal(read(1 << 24).error, 3, 'explicit prototype offset range');
  const complete = new Uint8Array(source.length);
  for (let pos = 0; pos < complete.length; pos++) {
    const got = read(pos);
    assert.equal(got.error, 0);
    complete[pos] = got.value;
  }
  assert.deepEqual(complete, source, 'all 65,536 cache-read bytes match the independent source');
  assert.ok(stats().hits > 65535, '32-bit hit count does not wrap at 65,535');
  assert.deepEqual(m.violations, []);
  rows.push({ case: '64KiB boundaries, LRU and reverse movement', pageBytes, binaryBytes: bin.bytes.length,
    sha256: sha(bin.bytes), cacheBytes: 2 * pageBytes, cold, warm, stats: stats(), violations: m.violations });

  // Inject a returned failure after a real random-read BDOS execution. No data
  // bytes or instruction semantics are substituted; this tests publication of
  // valid cache tags on failure, not physical SD fault handling.
  read(0); // leave one known good neighbor resident
  let remaining = 2, pending = null, injected = false;
  const originalStep = m.step.bind(m);
  m.step = () => {
    const cpu = m.cpu.cpu;
    if (!pending && !injected && m.pc === 5 && cpu.c === 33 && --remaining === 0)
      pending = m.read(cpu.sp) | m.read(cpu.sp + 1) << 8;
    const result = originalStep();
    if (pending !== null && m.pc === pending) {
      cpu.a = 255; cpu.l = 255; cpu.h = 0;
      pending = null; injected = true;
    }
    return result;
  };
  const failed = read(pageBytes * 7);
  assert.ok(injected, 'fault injection took effect');
  assert.equal(failed.error, 2);
  assert.equal(m.read(names.VALID0) + m.read(names.VALID1), 1, 'partial page not published');
  const retry = read(pageBytes * 7);
  assert.equal(retry.error, 0); assert.equal(retry.value, source[pageBytes * 7]);
  assert.deepEqual(m.violations, []);
  rows.push({ case: 'failed page fill stays invalid; retry succeeds', pageBytes, failed, retry, violations: m.violations });

  r.call('PGCLOSE');
  assert.equal(read(0).error, 4, 'closed document refuses cache access');
  r.call('PGOPEN', 500_000_000);
  assert.equal(read(65535).value, source[65535], 'reopen rebuilds length/cache state');
  rows.push({ case: 'close/reopen', pageBytes, length: get32(m, names.LENGTH) });

  for (const [name, text] of [['empty', new Uint8Array()], ['partial final page', source.slice(0, pageBytes + 31)],
    ['SUB terminates text', Uint8Array.from([65, 13, 10, 26, 66])]]) {
    const small = rig(bin, text), end = get32(small.m, small.names.LENGTH);
    if (end) assert.equal(small.read(end - 1).value, text[end - 1]);
    assert.equal(small.read(end).error, 1);
    assert.deepEqual(small.m.violations, []);
    rows.push({ case: name, pageBytes, length: end });
  }
  const missing = rig(bin, null);
  assert.equal(missing.read(0).error, 4, 'missing source does not become an open empty document');
  rows.push({ case: 'missing file refuses reads', pageBytes });
}
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ kind: 'TED paged PG1 native read-cache tests', scope: 'Read-only prototype, not editor/edit/save qualification',
  sourceSha256: sha(readFileSync(join(root, 'experimental/ted-paged/src/cache.asm'))),
  runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), tasSha256: sha(readFileSync(join(root, 'dist/TAS.COM'))),
  cases: rows.length, rows }, null, 2) + '\n');
console.log(`PG1: ${rows.length} native cases passed; report ${out}`);
