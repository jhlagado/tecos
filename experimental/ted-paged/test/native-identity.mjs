// W06: fresh CRC32 vs zlib, or a table oracle on supported older Node versions.
import assert from 'node:assert/strict';
import * as zlib from 'node:zlib';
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
const table = Uint32Array.from({ length: 256 }, (_, n) => {
  for (let bit = 0; bit < 8; bit++) n = n & 1 ? 0xedb88320 ^ n >>> 1 : n >>> 1;
  return n >>> 0;
});
const tableCRC = bytes => {
  let n = 0xffffffff;
  for (const b of bytes) n = table[(n ^ b) & 255] ^ n >>> 8;
  return (n ^ 0xffffffff) >>> 0;
};
const crc32 = zlib.crc32 ?? tableCRC;
assert.equal(crc32(Buffer.from('123456789')), 0xcbf43926);
assert.equal(tableCRC(Buffer.from('123456789')), 0xcbf43926);
assert.equal(crc32(Buffer.alloc(0)), 0);
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'ident.asm', out: 'IDENT.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));

function rig(source, drive = 1) {
  const image = standardCard(), a = volume(image, 'A');
  a.write('IDENT.COM', bin.bytes); a.write('SOURCE.TXT', source);
  volume(image, 'B').write('SOURCE.TXT', Buffer.from('B source\x1a'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('IDENT\r'); m.runUntil(() => m.pc === s.PARK, 100_000_000);
  m.write(s.IDDRIVE, drive);
  const calls = {}, base = m.step.bind(m);
  m.step = () => { if (m.pc === 5) calls[cpu.c] = (calls[cpu.c] ?? 0) + 1; return base(); };
  const call = name => {
    const before = Uint8Array.from(image), start = m.cycles;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; m.runUntil(() => m.pc === s.PARK, 2_000_000_000, name);
    assert.deepEqual(m.violations, []);
    if (name !== 'INVOKE') assert.deepEqual(image, before, 'identity scan is read-only on the whole card');
    return { error: m.read(s.IDERR), cycles: m.cycles - start };
  };
  const bdos = (fn, param) => {
    m.write(s.FN, fn); m.write(s.PARAM, param & 255); m.write(s.PARAM + 1, param >> 8);
    call('INVOKE'); return m.read(s.RESULT);
  };
  return { image, m, cpu, calls, call, bdos };
}

for (const [name, source, logical, drive] of [
  ['zero physical records', Buffer.alloc(0), 0, 1],
  ['empty SUB record', Buffer.from([26, 255, 65]), 0, 1],
  ['exact 64 KiB physical EOF', Buffer.alloc(65536, 65), 65536, 1],
  ['64 KiB text plus physical SUB/padding', Buffer.concat([Buffer.alloc(65536, 65), Buffer.from([26, 0, 255])]), 65536, 1],
  ['SUB at 128-byte boundary', Buffer.concat([Buffer.alloc(128, 66), Buffer.from([26])]), 128, 1],
  ['opaque and mixed newline bytes', Buffer.from([0, 128, 255, 9, 13, 10, 10, 13, 26, 99]), 8, 1],
  ['explicit B binding with default A', Buffer.from('A source\x1a'), 8, 2],
]) {
  const r = rig(source, drive), actual = Buffer.from(volume(r.image, drive === 1 ? 'A' : 'B').read('SOURCE.TXT'));
  const cap = r.call('IDCAP'); assert.equal(cap.error, 0); assert.equal(r.m.read(s.IDREADY), 1);
  assert.equal(wide(r.m, s.IDCRC), crc32(actual));
  assert.equal(wide(r.m, s.IDREC), actual.length / 128); assert.equal(wide(r.m, s.IDLEN), logical);
  assert.equal(r.m.read(s.IDOK), 1);
  const baseline = ram(r.m, s.IDBASE, 25), verify = r.call('IDVERIFY');
  assert.equal(verify.error, 0); assert.equal(r.m.read(s.IDOK), 1);
  assert.deepEqual(ram(r.m, s.IDBASE, 25), baseline);
  assert.equal(r.calls[20], 2 * (actual.length / 128 + 1));
  rows.push({ case: name, physicalRecords: actual.length / 128, logicalBytes: logical, crc32: crc32(actual),
    captureCycles: cap.cycles, verifyCycles: verify.cycles, verifySecondsAt4MHz: verify.cycles / 4_000_000 });
}

const changed = rig(Buffer.from('original source\x1a'));
assert.equal(changed.call('IDCAP').error, 0);
const baseline = ram(changed.m, s.IDBASE, 25);
// A competing writer uses real BDOS through the native wrapper, not a host
// filesystem edit. Change physical padding as well as logical source bytes.
assert.equal(changed.bdos(26, s.IDBUF), 0);
for (let i = 12; i < 36; i++) changed.m.write(s.IDFCB + i, 0);
assert.ok(changed.bdos(15, s.IDFCB) < 4);
assert.equal(changed.bdos(33, s.IDFCB), 0);
changed.m.write(s.IDBUF + 1, 88); changed.m.write(s.IDBUF + 127, 99);
assert.equal(changed.bdos(34, s.IDFCB), 0); assert.ok(changed.bdos(16, s.IDFCB) < 4);
assert.equal(changed.bdos(48, 0), 0);
assert.equal(changed.call('IDVERIFY').error, 3); assert.equal(changed.m.read(s.IDOK), 0);
assert.deepEqual(ram(changed.m, s.IDBASE, 25), baseline);
rows.push({ case: 'external real-BDOS modification detected without replacing old baseline' });

for (const change of ['padding', 'physical extension']) {
  const r = rig(Buffer.from('text\x1a')); assert.equal(r.call('IDCAP').error, 0);
  const old = ram(r.m, s.IDBASE, 25);
  assert.equal(r.bdos(26, s.IDBUF), 0);
  for (let i = 12; i < 36; i++) r.m.write(s.IDFCB + i, 0);
  assert.ok(r.bdos(15, s.IDFCB) < 4); assert.equal(r.bdos(33, s.IDFCB), 0);
  r.m.write(s.IDBUF + 127, 99);
  if (change === 'physical extension') r.m.write(s.IDFCB + 33, 1);
  assert.equal(r.bdos(34, s.IDFCB), 0); assert.ok(r.bdos(16, s.IDFCB) < 4);
  assert.equal(r.bdos(48, 0), 0);
  assert.equal(r.call('IDVERIFY').error, 3);
  assert.equal(wide(r.m, s.IDLEN), 4, 'logical text remains unchanged');
  assert.equal(wide(r.m, s.IDREC), change === 'padding' ? 1 : 2);
  assert.deepEqual(ram(r.m, s.IDBASE, 25), old);
  rows.push({ case: `${change} change detected even with unchanged logical text` });
}

for (const context of ['name', 'drive', 'user']) {
  const r = rig(Buffer.from('text\x1a')); assert.equal(r.call('IDCAP').error, 0);
  if (context === 'name') r.m.write(s.IDNAME, 88);
  if (context === 'drive') r.m.write(s.IDDRIVE, 2);
  if (context === 'user') assert.equal(r.bdos(32, 1), 0);
  const opens = r.calls[15]; assert.equal(r.call('IDVERIFY').error, 3);
  assert.equal(r.calls[15], opens, 'context conflict refused before source open');
  rows.push({ case: `${context} mismatch rejected before source I/O` });
}

for (const fn of [15, 20, 16]) {
  const r = rig(Buffer.from('text\x1a')); assert.equal(r.call('IDCAP').error, 0);
  const old = ram(r.m, s.IDBASE, 25), base = r.m.step.bind(r.m);
  let pending = null, injected = false;
  r.m.step = () => {
    if (!pending && !injected && r.m.pc === 5 && r.cpu.c === fn)
      pending = { pc: word(r.m, r.cpu.sp), sp: r.cpu.sp + 2 };
    const result = base();
    if (pending && r.m.pc === pending.pc && r.cpu.sp === pending.sp) {
      r.cpu.a = 255; r.cpu.l = 255; r.cpu.h = 1; r.cpu.b = 1; injected = true; pending = null;
    }
    return result;
  };
  assert.equal(r.call('IDCAP').error, 2); assert.ok(injected); r.m.step = base;
  assert.deepEqual(ram(r.m, s.IDBASE, 25), old);
  assert.equal(r.call('IDVERIFY').error, 0);
  rows.push({ case: 'open/read/close returned error leaves baseline intact; retry succeeds', fn });
}
const unopened = rig(Buffer.from('text\x1a')); assert.equal(unopened.call('IDVERIFY').error, 5);
unopened.m.write(s.IDNAME, 63); assert.equal(unopened.call('IDCAP').error, 1);
rows.push({ case: 'missing baseline and wildcard name refused' });

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/identity.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native fresh physical-source identity primitive, not Save, original-view preservation, recovery or hardware qualification',
  oracle: zlib.crc32 ? 'Node zlib CRC32, with canonical check vector' : 'independent table CRC32, with canonical check vector',
  externalCrcTableBytes: 1024, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  sources: Object.fromEntries(['ident.asm', 'idcore.asm', 'crc32.asm', 'bdprobe.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows }, null, 2) + '\n');
console.log(`Identity: ${rows.length} native cases passed; ${out}`);
