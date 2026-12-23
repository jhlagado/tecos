// W03: byte-array oracle over the native RAM window and private spill engine.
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
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'winprobe.asm', out: 'WIN.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg));
const u16 = (m, p) => m.read(p) | m.read(p + 1) << 8;
const u32 = (m, p) => (u16(m, p) + u16(m, p + 2) * 65536) >>> 0;
const put32 = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));
const cases = [];

function rig(length = 65536, fullDisk = false) {
  const model = Buffer.from(Array.from({ length }, (_, i) => 65 + i % 26));
  const image = standardCard(), a = volume(image, 'A');
  a.write('WIN.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([model, Buffer.from([26])]));
  if (fullDisk) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  const original = Buffer.from(a.read('SOURCE.TXT'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('WIN\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000, 'window source open');
  const calls = {}, step = m.step.bind(m);
  m.step = () => { if (m.pc === 5) calls[cpu.c] = (calls[cpu.c] ?? 0) + 1; return step(); };
  const call = name => {
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; const start = m.cycles;
    m.runUntil(() => m.pc === s.PARK, 1_000_000_000, name);
    assert.deepEqual(m.violations, []);
    assert.deepEqual(Buffer.from(volume(image, 'A').read('SOURCE.TXT')), original);
    return { error: m.read(s.WERR), cycles: m.cycles - start };
  };
  assert.equal(call('WOPEN').error, 0);
  const move = n => { put32(m, s.WREQ, n); return call('WMOVE'); };
  const insert = byte => { m.write(s.WCHAR, byte); return call('WINS'); };
  const read = (at, n = 128) => {
    put32(m, s.WDPOS, at); m.write(s.WREADLEN, n); m.write(s.WREADLEN + 1, 0);
    const result = call('WREAD'); assert.equal(result.error, 0, `read ${at}`);
    return ram(m, s.WOUT, u16(m, s.WCOUNT));
  };
  const check = expected => {
    call('WGETLEN'); assert.equal(u32(m, s.WDOC), expected.length);
    const actual = Buffer.alloc(expected.length);
    for (let at = 0; at < actual.length; at += 128) read(at).copy(actual, at);
    assert.deepEqual(actual, expected); assert.equal(read(expected.length).length, 0);
  };
  const snapshot = () => ({ base: u32(m, s.WBASE), len: u32(m, s.WLEN), old: u32(m, s.WOLD),
    cursor: u32(m, s.WCPOS), off: u16(m, s.WOFF), dirty: m.read(s.WDIRTY), unsaved: m.read(s.WUNSAVE),
    data: ram(m, s.WBUF, 1024), rawLength: u32(m, s.DOCLEN), tail: u32(m, s.TAIL),
    nodes: u32(m, s.NODES), activeIndex: u16(m, s.IXACTIVE), implicitIndex: m.read(s.IXFIRST) });
  const fault = fn => {
    const old = m.step.bind(m); let pending = null, injected = false;
    m.step = () => {
      if (!pending && !injected && m.pc === 5 && cpu.c === fn)
        pending = { pc: u16(m, cpu.sp), sp: cpu.sp + 2 };
      const result = old();
      if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
        cpu.a = 255; cpu.l = 255; cpu.h = 1; injected = true; pending = null;
      }
      return result;
    };
    return () => { m.step = old; assert.ok(injected); };
  };
  return { m, cpu, image, model, calls, call, move, insert, read, check, snapshot, fault };
}

const r = rig(); let model = r.model;
assert.equal(r.move(511).error, 0);
const beforeTyping = { ...r.calls }; let typingCycles = 0;
for (let i = 0; i < 100; i++) typingCycles += r.insert(97 + i % 26).cycles;
const typed = Buffer.from(Array.from({ length: 100 }, (_, i) => 97 + i % 26));
model = Buffer.concat([model.subarray(0, 511), typed, model.subarray(511)]);
assert.deepEqual(r.calls, beforeTyping, '100 ordinary keystrokes perform no BDOS calls');
r.check(model);
assert.equal(r.m.read(s.WDIRTY), 1); assert.equal(r.m.read(s.WUNSAVE), 1);
cases.push({ case: '100-character burst remains in RAM and full unified document matches', typingCycles,
  secondsAt4MHz: typingCycles / 4_000_000, bdosCallsDuringTyping: 0 });
assert.equal(r.move(600).error, 0);
const beforeSpill = { ...r.calls };
assert.equal(r.move(4096).error, 0);
assert.equal(r.m.read(s.WDIRTY), 0); assert.equal(r.m.read(s.WUNSAVE), 1);
r.check(model);
cases.push({ case: 'dirty boundary movement spills one accepted replacement privately',
  recordWrites: (r.calls[34] ?? 0) - (beforeSpill[34] ?? 0), sourceWrites: 0 });

const roll = rig(4096); assert.equal(roll.move(10).error, 0);
for (let i = 0; i < 700; i++) assert.equal(roll.insert(88).error, 0);
roll.model = Buffer.concat([roll.model.subarray(0, 10), Buffer.alloc(700, 88), roll.model.subarray(10)]);
roll.check(roll.model);
cases.push({ case: 'window capacity rollover spills and reloads without losing accepted typing' });

for (const fn of [34, 16, 48]) {
  const f = rig(8192); assert.equal(f.move(100).error, 0);
  for (const byte of Buffer.from('accepted text')) assert.equal(f.insert(byte).error, 0);
  f.model = Buffer.concat([f.model.subarray(0, 100), Buffer.from('accepted text'), f.model.subarray(100)]);
  const snap = f.snapshot(), stop = f.fault(fn);
  assert.equal(f.move(4096).error, 2); stop();
  assert.deepEqual(f.snapshot(), snap, 'failed spill preserves buffer, cursor, dirty state and accepted backing map');
  f.check(f.model); assert.equal(f.move(4096).error, 0); f.check(f.model);
  cases.push({ case: 'spill failure preserves accepted state and retries', fn });
}
const load = rig(8192), old = load.snapshot(), stop = load.fault(33);
assert.equal(load.move(4096).error, 2); stop();
assert.deepEqual(load.snapshot(), old); assert.equal(load.move(4096).error, 0); load.check(load.model);
cases.push({ case: 'failed source-page load keeps prior resident window and cursor; retry succeeds' });

const full = rig(8192, true); assert.equal(full.move(100).error, 0);
for (const byte of Buffer.from('accepted')) assert.equal(full.insert(byte).error, 0);
full.model = Buffer.concat([full.model.subarray(0, 100), Buffer.from('accepted'), full.model.subarray(100)]);
const fullSnapshot = full.snapshot();
assert.equal(full.move(4096).error, 2);
assert.deepEqual(full.snapshot(), fullSnapshot, 'actual disk-full spill retains accepted RAM state');
full.check(full.model);
cases.push({ case: 'actual full-card spill rejection preserves accepted text, cursor and source' });

const del = rig(4096); assert.equal(del.move(512).error, 0); assert.equal(del.call('WDEL').error, 0);
del.model = Buffer.concat([del.model.subarray(0, 512), del.model.subarray(513)]);
assert.equal(del.move(512).error, 0); assert.equal(del.call('WBACK').error, 0);
del.model = Buffer.concat([del.model.subarray(0, 511), del.model.subarray(512)]);
del.check(del.model);
assert.equal(del.move(del.model.length).error, 0); assert.equal(del.insert(90).error, 0);
del.model = Buffer.concat([del.model, Buffer.from('Z')]); del.check(del.model);
assert.equal(del.call('WBACK').error, 0); del.model = del.model.subarray(0, -1); del.check(del.model);
cases.push({ case: 'Delete/Backspace across window edges and insertion/removal at EOF' });

const unchanged = del.snapshot(); assert.equal(del.insert(26).error, 6); assert.deepEqual(del.snapshot(), unchanged);
assert.equal(del.move(0xffffffff).error, 1); assert.deepEqual(del.snapshot(), unchanged);
cases.push({ case: 'invalid text/position rejected without altering accepted cursor or data' });
assert.equal(del.call('WCLOSE').error, 0);
assert.equal(del.insert(65).error, 5);
cases.push({ case: 'closed window refuses edits' });

const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/window.json'));
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify({ scope: 'Native private buffered edits; no Save, persistent index or hardware/review qualification',
  binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  sources: Object.fromEntries(['window.asm', 'winprobe.asm', 'spans.asm', 'index.asm', 'edit.asm', 'cache.asm'].map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: cases.length, rows: cases }, null, 2) + '\n');
console.log(`W03: ${cases.length} native window cases passed; ${out}`);
