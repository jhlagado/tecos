// Native file-service baseline. Host prepares cards and verifies transfers;
// all reads/writes/closes/flushes execute real ROM code, not filesystem traps.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { performance } from 'node:perf_hooks';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/io.json'));
const smoke = process.env.IO_SMOKE === '1';
const sha = b => createHash('sha256').update(b).digest('hex');
const sourcePath = join(root, 'experimental/ted-paged/src/ioprobe.asm');
const bin = await assemble({ dir: dirname(sourcePath), root: 'ioprobe.asm', out: 'IOPROBE.COM' });
assert.equal(bin.code, 0, bin.console);
const names = Object.fromEntries(symbols(bin.dbg));
const get16 = (m, p) => m.read(p) | m.read(p + 1) << 8;
const pattern = length => Uint8Array.from({ length }, (_, i) => {
  // Mixed line lengths, plus CR/LF at a 2 KiB boundary; no implicit text EOF.
  if (i % 2048 === 2047) return 13;
  if (i % 2048 === 0 && i) return 10;
  return i % 71 === 69 ? 13 : i % 71 === 70 ? 10 : 32 + (i * 17 + (i >>> 8)) % 95;
});

function rig(length, { fragmented = false, existing = false, missing = false, full = false } = {}) {
  const image = standardCard(), a = volume(image, 'A');
  a.write('IOPROBE.COM', bin.bytes);
  if (fragmented) {
    for (let i = 0; i < 32; i++) a.write(`F${i}.BIN`, new Uint8Array(16384));
    for (let i = 0; i < 32; i += 2) a.erase(`F${i}.BIN`);
  }
  if (!missing) a.write('SOURCE.TXT', pattern(length));
  if (existing) a.write('WORK.TMP', Buffer.from('preserve this existing output'));
  if (full) {
    const blocks = a.g.dpb.dsm + 1 - a.usedBlocks().size;
    a.write('FILL.BIN', new Uint8Array(blocks * a.blockBytes));
  }
  const source = missing ? null : Buffer.from(a.read('SOURCE.TXT'));
  const oldTarget = existing ? Buffer.from(a.read('WORK.TMP')) : null;
  const blocks = missing ? [] : a.find('SOURCE.TXT').entries.flatMap(e => e.blocks);
  const runs = blocks.reduce((n, b, i) => n + (!i || blocks[i - 1] + 1 !== b ? 1 : 0), 0);
  const freeBytes = (a.g.dpb.dsm + 1 - a.usedBlocks().size) * a.blockBytes;
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('IOPROBE\r');
  m.runUntil(() => m.pc === names.PARK, 100_000_000, 'I/O probe load');
  return { m, cpu, image, source, oldTarget, sourceRuns: runs, freeBytes, length };
}

function execute(r, mode, batch, { fault = null } = {}) {
  const { m, cpu, source } = r;
  const service = {}, phase = {}, sectors = { read: 0, write: 0 };
  let pending = null, record = 0, injected = false, calls = 0;
  const baseStep = m.step.bind(m);
  const sdread = m.sym('SDREAD'), sdwrite = m.sym('SDWRITE');
  m.write(names.MODE, mode); m.write(names.BATCH, batch);
  // Host observation adds no native cycles or target instructions. Its wall
  // time is reported separately and is not a board performance prediction.
  m.step = () => {
    if (m.pc === sdread) sectors.read++;
    if (m.pc === sdwrite) sectors.write++;
    if (m.pc === 5) {
      assert.equal(pending, null, 'probe has only one external BDOS call active');
      pending = { fn: cpu.c, de: cpu.d << 8 | cpu.e, ret: get16(m, cpu.sp), sp: cpu.sp + 2,
        start: m.cycles, phase: m.read(names.PHASE), dma: get16(m, names.BUFAT) };
      calls++;
    }
    const value = baseStep();
    if (pending && m.pc === pending.ret && cpu.sp === pending.sp) {
      const p = pending; pending = null;
      const duration = m.cycles - p.start;
      const row = service[p.fn] ??= { calls: 0, cycles: 0 };
      row.calls++; row.cycles += duration;
      phase[p.phase] = (phase[p.phase] ?? 0) + duration;
      // Verify every successful source transfer, not just a checksum.
      if (p.fn === 20 && cpu.a === 0) {
        const actual = Buffer.from(Array.from({ length: 128 }, (_, i) => m.read(p.dma + i)));
        assert.deepEqual(actual, source.subarray(record * 128, ++record * 128));
      }
      if (fault && !injected && fault(p, record)) {
        // Failure status after real ROM execution. Not a physical SD fault.
        cpu.a = 255; cpu.l = 255; cpu.h = 1; injected = true;
      }
    }
    return value;
  };
  const start = m.cycles, wall = performance.now();
  cpu.sp = names.STACK - 2;
  m.write(cpu.sp, names.PARK & 255); m.write(cpu.sp + 1, names.PARK >> 8);
  cpu.pc = names.RUN;
  try { m.runUntil(() => m.pc === names.PARK, 6_000_000_000, 'native I/O completion'); }
  finally { m.step = baseStep; }
  assert.equal(pending, null);
  assert.deepEqual(m.violations, []);
  if (source) assert.deepEqual(Buffer.from(volume(r.image, 'A').read('SOURCE.TXT')), source);
  const result = { mode: mode ? 'copy' : 'read', batchBytes: batch * 128, reservedBufferBytes: 2048,
    logicalBytes: r.length, recordBytes: source?.length ?? 0, verifiedReadBytes: record * 128,
    error: m.read(names.ERROR), cleanupError: m.read(names.CLEANERR), injected,
    cycles: m.cycles - start, hostWallMs: performance.now() - wall, service, servicePhaseCycles: phase,
    sectors, bdosCalls: calls, sourceRuns: r.sourceRuns, initialFreeBytes: r.freeBytes };
  result.secondsAt4MHz = result.cycles / 4_000_000;
  result.nativeOutsideBdosCycles = result.cycles - Object.values(service).reduce((n, s) => n + s.cycles, 0);
  return result;
}

function success(r, mode, batch) {
  const result = execute(r, mode, batch);
  assert.equal(result.error, 0, JSON.stringify(result));
  assert.equal(result.cleanupError, 0);
  assert.equal(result.verifiedReadBytes, r.source.length);
  if (mode) assert.deepEqual(Buffer.from(volume(r.image, 'A').read('WORK.TMP')), r.source);
  assert.deepEqual(volume(r.image, 'A').verify(), []);
  result.sourceSha256 = sha(r.source);
  if (mode) result.outputSha256 = sha(volume(r.image, 'A').read('WORK.TMP'));
  return result;
}

const checks = [];
// Known failure returns exercise cleanup after real filesystem work. Actual
// disk-full is also tested separately, without substituting an error return.
for (const [name, fault, expected] of [
  ['read', p => p.fn === 20, 3], ['write', p => p.fn === 21, 4],
  ['close', p => p.fn === 16, 5], ['flush', p => p.fn === 48, 6],
]) {
  const r = rig(4096), result = execute(r, 1, 4, { fault });
  assert.equal(result.error, expected); assert.ok(result.injected);
  assert.equal(result.cleanupError, 0);
  assert.equal(volume(r.image, 'A').find('WORK.TMP'), undefined);
  checks.push({ case: `${name} returned failure preserves source and removes owned scratch`, ...result });
}
for (const [name, options, expected] of [
  ['existing output', { existing: true }, 8], ['missing source', { missing: true }, 1],
  ['actual full disk', { full: true }, 4],
]) {
  const r = rig(4096, options), result = execute(r, 1, 4);
  assert.equal(result.error, expected, JSON.stringify(result));
  assert.equal(result.cleanupError, 0);
  if (r.oldTarget) assert.deepEqual(Buffer.from(volume(r.image, 'A').read('WORK.TMP')), r.oldTarget);
  else assert.equal(volume(r.image, 'A').find('WORK.TMP'), undefined);
  checks.push({ case: name, ...result });
}
for (const length of [0, 65537]) {
  const r = rig(length), result = success(r, 1, 16);
  checks.push({ case: 'empty or partial final batch and record padding', ...result });
}

const rows = [];
for (const size of smoke ? [65536] : [65536, 131072, 262144]) {
  for (const batch of smoke ? [1, 16] : [1, 4, 16]) {
    for (const mode of [0, 1]) for (const warm of [false, true]) {
      for (let sample = 0; sample < (smoke ? 1 : 3); sample++) {
        const r = rig(size);
        if (warm) success(r, 0, batch); // Streaming warm pass; not a full-file RAM cache.
        const result = success(r, mode, batch);
        rows.push({ sample, cache: warm ? 'after complete read pass' : 'source cold after COM load', ...result });
        console.log(`${size} bytes ${result.mode} batch ${batch * 128} ${warm ? 'warm' : 'cold'}: ${result.secondsAt4MHz.toFixed(3)} s, sectors ${result.sectors.read}/${result.sectors.write}`);
      }
    }
  }
}
if (!smoke) for (const batch of [1, 4, 16]) {
  const r = rig(262144, { fragmented: true });
  assert.ok(r.sourceRuns > 1);
  rows.push({ sample: 0, cache: 'fragmented source cold', ...success(r, 1, batch) });
}
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ kind: 'PG I/O native baseline', smoke, clockHz: 4_000_000,
  scope: 'Sequential read/copy only; no replacement, editing, power-loss or physical-board guarantee',
  sourceSha256: sha(readFileSync(sourcePath)), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  tasSha256: sha(readFileSync(join(root, 'dist/TAS.COM'))),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), binaryBytes: bin.bytes.length,
  binarySha256: sha(bin.bytes), bufferBytes: 2048, stateAndCodeBytes: bin.bytes.length,
  stackReservationBytes: 256, addressSpanEnd: names.BUFEND, checks, rows }, null, 2) + '\n');
console.log(`I/O: ${checks.length} correctness/failure checks, ${rows.length} timings; ${out}`);
