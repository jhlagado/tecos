// W02: actual ROM file API behavior, including unsafe/unsupported operations.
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
const src = join(root, 'experimental/ted-paged/src/bdprobe.asm');
const bin = await assemble({ dir: dirname(src), root: 'bdprobe.asm', out: 'BDPROBE.COM' });
assert.equal(bin.code, 0, bin.console);
const sym = Object.fromEntries(symbols(bin.dbg)), FCB = 0x4000, BUF = 0x4200;
const get16 = (m, p) => m.read(p) | m.read(p + 1) << 8;
const get24 = (m, p) => get16(m, p) + m.read(p + 2) * 65536;
const checks = [];
function rig(files = { 'CAPS.TXT': Buffer.alloc(4096, 65) }) {
  const image = standardCard(), a = volume(image, 'A');
  a.write('BDPROBE.COM', bin.bytes);
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  volume(image, 'B').write('CAPS.TXT', Buffer.alloc(128, 66));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('BDPROBE\r'); m.runUntil(() => m.pc === sym.PARK, 100_000_000, 'service probe load');
  const fcb = (name = 'CAPS.TXT', drive = 1) => {
    for (let i = 0; i < 36; i++) m.write(FCB + i, 0);
    const [stem, type = ''] = name.split('.');
    m.write(FCB, drive);
    Buffer.from(stem.padEnd(8) + type.padEnd(3)).forEach((v, i) => m.write(FCB + 1 + i, v));
  };
  const call = (fn, param = FCB) => {
    m.write(sym.FN, fn); m.write(sym.PARAM, param & 255); m.write(sym.PARAM + 1, param >> 8);
    cpu.sp = sym.STACK - 2;
    m.write(cpu.sp, sym.PARK & 255); m.write(cpu.sp + 1, sym.PARK >> 8);
    cpu.pc = sym.INVOKE;
    const start = m.cycles;
    m.runUntil(() => m.pc === sym.PARK, 500_000_000, `BDOS ${fn}`);
    assert.deepEqual(m.violations, []);
    return { a: m.read(sym.RESULT), hl: get16(m, sym.WORDRES), bc: get16(m, sym.BCRES), cycles: m.cycles - start };
  };
  fcb(); call(45, 255); call(26, BUF);
  return { m, image, fcb, call };
}

const r = rig();
assert.ok(r.call(15).a < 4);
r.m.write(FCB + 33, 7);
assert.equal(r.call(33).a, 0);
assert.deepEqual(Buffer.from(Array.from({ length: 128 }, (_, i) => r.m.read(BUF + i))), Buffer.alloc(128, 65));
for (let i = 0; i < 128; i++) r.m.write(BUF + i, 90);
assert.equal(r.call(34).a, 0); assert.ok(r.call(16).a < 4); assert.equal(r.call(48, 0).a, 0);
const changed = Buffer.alloc(4096, 65); changed.fill(90, 7 * 128, 8 * 128);
assert.deepEqual(Buffer.from(volume(r.image, 'A').read('CAPS.TXT')), changed);
checks.push({ case: 'random record read/write preserves neighboring bytes; checked close and flush commit' });

const grow = rig({ 'CAPS.TXT': Buffer.alloc(65536, 65) });
assert.ok(grow.call(15).a < 4);
grow.m.write(FCB + 33, 0); grow.m.write(FCB + 34, 2); // record 512
for (let i = 0; i < 128; i++) grow.m.write(BUF + i, 71);
assert.equal(grow.call(34).a, 0); assert.ok(grow.call(16).a < 4); assert.equal(grow.call(48, 0).a, 0);
const grown = Buffer.concat([Buffer.alloc(65536, 65), Buffer.alloc(128, 71)]);
assert.deepEqual(Buffer.from(volume(grow.image, 'A').read('CAPS.TXT')), grown);
grow.fcb(); assert.equal(grow.call(35).a, 255); assert.equal(get24(grow.m, FCB + 33), 513);
checks.push({ case: 'random write grows across 64 KiB; size reports 513 records', records: 513, sizeCompletionA: 255 });

const multi = rig();
assert.equal(multi.call(44, 1).a, 0); assert.equal(multi.call(44, 4).a, 255);
assert.ok(multi.call(15).a < 4);
const before = Buffer.from(volume(multi.image, 'A').read('CAPS.TXT'));
assert.equal(multi.call(99).a, 255); assert.equal(multi.call(48, 0).a, 0);
assert.deepEqual(Buffer.from(volume(multi.image, 'A').read('CAPS.TXT')), before);
checks.push({ case: 'bulk count >1 and truncate 99 are unsupported and non-destructive', multi4: 255, truncate99: 255 });

const shrink = rig({ 'CAPS.TXT': Buffer.alloc(65536, 65) });
assert.ok(shrink.call(15).a < 4);
shrink.m.write(FCB + 14, shrink.m.read(FCB + 14) & 127); shrink.m.write(FCB + 15, 1);
assert.ok(shrink.call(16).a < 4); assert.equal(shrink.call(48, 0).a, 0);
assert.equal(volume(shrink.image, 'A').read('CAPS.TXT').length, 65536, 'closing an earlier FCB extent cannot truncate later extents');
checks.push({ case: 'FCB close is not a safe whole-file truncate operation', bytesAfter: 65536 });

const rename = rig();
const setRename = (r, target) => {
  const [stem, type = ''] = target.split('.');
  r.m.write(FCB + 16, 1);
  Buffer.from(stem.padEnd(8) + type.padEnd(3)).forEach((v, i) => r.m.write(FCB + 17 + i, v));
};
setRename(rename, 'RENAMED.TXT'); assert.ok(rename.call(23).a < 4); assert.equal(rename.call(48, 0).a, 0);
assert.equal(volume(rename.image, 'A').find('CAPS.TXT'), undefined);
assert.deepEqual(Buffer.from(volume(rename.image, 'A').read('RENAMED.TXT')), Buffer.alloc(4096, 65));
checks.push({ case: 'rename to a verified absent destination preserves data' });

// Deliberate disposable collision: inspect whether the OS guards it; never
// use this as the editor's replacement algorithm.
const collision = rig({ 'CAPS.TXT': Buffer.alloc(128, 65), 'DEST.TXT': Buffer.alloc(128, 68) });
setRename(collision, 'DEST.TXT'); const collisionResult = collision.call(23); collision.call(48, 0);
const entries = volume(collision.image, 'A').scan().filter(e => e.name === 'DEST.TXT');
assert.equal(collisionResult.a, 0);
assert.equal(entries.length, 2, 'current ROM does not reject rename collision');
checks.push({ case: 'rename does not guard an existing destination; caller must preflight and own names', returnA: collisionResult.a, matchingEntries: entries.length });

const bind = rig(); bind.call(14, 1); bind.call(26, BUF); bind.fcb('CAPS.TXT', 1);
assert.ok(bind.call(15).a < 4); assert.equal(bind.call(20).a, 0);
assert.equal(bind.m.read(BUF), 65); assert.equal(bind.call(25, 0).a, 1);
checks.push({ case: 'explicit A file binding leaves logical default B unchanged' });

const space = rig();
space.call(26, BUF);
for (const [drive, letter, blockRecords] of [[0, 'A', 16], [1, 'B', 32]]) {
  const expectedRecords = volume(space.image, letter).freeBytes() / 128;
  assert.equal(space.call(46, drive).a, 0);
  assert.equal(get24(space.m, BUF), expectedRecords);
  assert.equal(space.call(25, 0).a, 0, 'explicit free-space query preserves logical default A');
  assert.equal(space.call(14, drive).a, 0);
  const dpb = space.call(31, 0).hl;
  assert.equal(1 << space.m.read(dpb + 2), blockRecords);
  assert.equal(space.call(14, 0).a, 0);
  checks.push({ case: 'free-record count and selected default DPB match actual allocation geometry',
    drive: letter, expectedRecords, blockRecords, blockBytes: blockRecords * 128 });
}

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/services.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native capabilities on recorded ROM, not atomic replacement or physical-power qualification',
  sourceSha256: sha(readFileSync(src)), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), binarySha256: sha(bin.bytes), cases: checks.length, rows: checks }, null, 2) + '\n');
console.log(`W02 services: ${checks.length} native cases passed; ${out}`);
