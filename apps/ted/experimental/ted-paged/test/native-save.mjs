// Live journaled fixed-size Save. Every file operation uses the native ROM.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { crc32 } from 'node:zlib';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'jsprobe.asm', out: 'JS.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));
function rig(length = 8192, { foreign = false, full = false, directoryFull = false, sub = true } = {}) {
  const model = Buffer.from(Array.from({ length }, (_, i) => 65 + i % 26));
  const image = standardCard(), a = volume(image, 'A');
  a.write('JS.COM', bin.bytes); a.write('SOURCE.TXT', sub ? Buffer.concat([model, Buffer.from([26])]) : model);
  if (foreign) a.write('EDIT.JA1', Buffer.from('foreign journal'));
  if (full) a.write('FILL.BIN', new Uint8Array(a.freeBytes()));
  const physical = Buffer.from(a.read('SOURCE.TXT'));
  const m = boot(image), cpu = m.cpu.cpu;
  m.type('JS\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const trace = [], step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 5) trace.push({ fn: cpu.c, de: cpu.d * 256 + cpu.e, phase: m.read(s.JPHASE), record: wide(m, s.JRNUM) });
    return step();
  };
  const call = name => {
    const start = m.cycles, traceStart = trace.length;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8);
    cpu.pc = s[name]; m.runUntil(() => m.pc === s.PARK, 4_000_000_000, name);
    assert.deepEqual(m.violations, []);
    const field = name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : name.startsWith('OV') ? s.OVERR : s.JERR;
    return { error: m.read(field), result: m.read(s.JRESULT), phase: m.read(s.JPHASE), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4_000_000, sourceRecordWrites: trace.slice(traceStart).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length };
  };
  for (const name of ['EDINIT', 'IDCAP', 'OVINIT']) assert.equal(call(name).error, 0, name);
  const edit = (at, text) => {
    const data = Buffer.from(text); put(m, s.EDITPOS, at); put(m, s.DELETE, data.length);
    m.write(s.PUTLEN, data.length & 255); m.write(s.PUTLEN + 1, data.length >> 8);
    data.forEach((b, i) => m.write(s.PUTBUF + i, b));
    assert.equal(call('EDREPL').error, 0); data.copy(model, at);
  };
  const source = () => Buffer.from(volume(image, 'A').read('SOURCE.TXT'));
  const check = () => {
    m.write(s.VALID0, 0); m.write(s.VALID1, 0); m.write(s.OVCVALID, 0);
    for (let at = 0; at < model.length; at += 128) {
      put(m, s.EDITPOS, at); m.write(s.READLEN, 128); m.write(s.READLEN + 1, 0);
      assert.equal(call('EDREAD').error, 0);
      assert.deepEqual(ram(m, s.READBUF, word(m, s.RCOUNT)), model.subarray(at, at + 128));
    }
  };
  const fault = (fn, target, occurrence = 1, phase = null, corrupt = false) => {
    const base = m.step.bind(m); let pending, injected = false, seen = 0;
    m.step = () => {
      if (!pending && !injected && m.pc === 5 && cpu.c === fn &&
          (target === null || cpu.d * 256 + cpu.e === s[target]) &&
          (phase === null || m.read(s.JPHASE) === phase) && ++seen === occurrence)
        pending = { pc: word(m, cpu.sp), sp: cpu.sp + 2, dma: word(m, s.JBUF) };
      const result = base();
      if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
        if (corrupt) m.write(pending.dma + 4, m.read(pending.dma + 4) ^ 1);
        else { cpu.a = 255; cpu.l = 255; cpu.h = 1; cpu.b = 1; }
        pending = null; injected = true;
      }
      return result;
    };
    return () => { m.step = base; assert.ok(injected, `fault ${fn} ${target} ${occurrence} phase ${phase}`); };
  };
  const bdos = (fn, param) => {
    m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8);
    call('OVCALL'); return m.read(s.OVRES);
  };
  const fillDirectory = () => {
    // Allocate through ROM rather than changing the live card from the host.
    const fcb = s.PUTBUF;
    for (let i = 0; i < 256; i++) {
      for (let j = 0; j < 36; j++) m.write(fcb + j, 0);
      Buffer.from(`F${String(i).padStart(7, '0')}TMP`).forEach((b, j) => m.write(fcb + 1 + j, b));
      if (bdos(22, fcb) === 255) return;
      assert.ok(bdos(16, fcb) < 4);
    }
    assert.fail('directory did not fill');
  };
  return { m, image, model, physical, trace, call, edit, source, check, fault, bdos, fillDirectory };
}
function journals(r, before) {
  const expected = Buffer.from(before); r.model.copy(expected); expected.fill(26, r.model.length, Math.ceil(r.model.length / 128) * 128);
  const copies = ['EDIT.JA0', 'EDIT.JA1'].map(n => Buffer.from(volume(r.image, 'A').read(n)));
  assert.deepEqual(copies[0], copies[1]);
  const j = copies[0], header = j.subarray(0, 512), count = header.readUInt32LE(48);
  assert.equal(header.toString('ascii', 0, 4), 'TJH1');
  assert.equal(crc32(header.subarray(0, 508)), header.readUInt32LE(508));
  assert.equal(header.readUInt32LE(40), crc32(before)); assert.equal(header.readUInt32LE(44), crc32(expected));
  assert.equal(j.length, 1024 + count * 1536);
  assert.equal(crc32(j.subarray(512, 512 + count * 1536)), header.readUInt32LE(52));
  for (let i = 0; i < count; i++) {
    const p = j.subarray(512 + i * 1536, 512 + (i + 1) * 1536), at = p.readUInt32LE(4) * 128;
    assert.equal(crc32(p.subarray(0, 508)), p.readUInt32LE(508));
    assert.equal(crc32(p.subarray(512, 1024)), p.readUInt32LE(16));
    assert.equal(crc32(p.subarray(1024)), p.readUInt32LE(20));
    const n = p[8] * 128;
    assert.deepEqual(p.subarray(512, 512 + n), before.subarray(at, at + n));
    assert.deepEqual(p.subarray(1024, 1024 + n), expected.subarray(at, at + n));
  }
  return { groups: count, journalBytesEach: j.length, expected };
}
const prep = rig(65536); prep.edit(0, '!'); prep.edit(1023, 'xyz'); prep.edit(65535, '?');
let result = prep.call('JPREP'); assert.equal(result.error, 0, JSON.stringify(result));
assert.equal(prep.m.read(s.JREADY), 1); assert.deepEqual(prep.source(), prep.physical);
const planned = journals(prep, prep.physical);
rows.push({ case: 'two prepared journals independently decoded against current physical before and target bytes; source unchanged', ...result, groups: planned.groups, journalBytesEach: planned.journalBytesEach });
console.log('Journal preparation passed');
const r = rig(65536); r.edit(0, '!'); r.edit(1023, 'xyz'); r.edit(65535, '?');
result = r.call('JSAVE'); assert.equal(result.error, 0, JSON.stringify(result)); assert.equal(result.result, 2);
let saved = journals(r, r.physical).expected; assert.deepEqual(r.source(), saved); r.check();
assert.equal(wide(r.m, s.IDBASE), crc32(saved));
rows.push({ case: 'first sparse 64 KiB Save preserves every target byte, advances identity and retains original span view', ...result });
let start = r.trace.length; result = r.call('JSAVE'); assert.equal(result.error, 0, JSON.stringify(result)); assert.equal(result.result, 1);
assert.equal(r.trace.slice(start).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length, 0); assert.deepEqual(r.source(), saved);
rows.push({ case: 'unchanged second Save performs zero source-data writes', ...result });
r.edit(1023, 'ABC'); result = r.call('JSAVE'); assert.equal(result.error, 0, JSON.stringify(result));
const second = journals(r, saved).expected; assert.deepEqual(r.source(), second); r.check();
rows.push({ case: 'later Save before-images are latest saved bytes rather than session original', ...result }); saved = second;
for (const [fn, target, occurrence] of [[34, 'JSRCFCB', 1], [34, 'JSRCFCB', 2], [16, 'JSRCFCB', 1], [48, null, 1]]) {
  const f = rig(); f.edit(0, '!'); assert.equal(f.call('JSAVE').error, 0);
  const prior = f.source(); f.edit(0, '?'); f.edit(2048, '#');
  const stop = f.fault(fn, target, occurrence, 2); result = f.call('JSAVE'); stop();
  assert.equal(result.error, 2, JSON.stringify(result)); assert.equal(result.result, 3); assert.deepEqual(f.source(), prior); f.check();
  assert.equal(f.call('JSAVE').error, 0); assert.deepEqual(f.source().subarray(0, f.model.length), f.model); f.check();
  rows.push({ case: 'native API error after effects restores latest saved source; accepted edits remain retryable', fn, target, occurrence, ...result });
}
for (const [copy, expectedError] of [['JFCB0', 6], ['JFCB1', 0]]) {
  const f = rig(); f.edit(0, '!'); const stop = f.fault(16, copy, 1, 3); result = f.call('JSAVE'); stop();
  assert.equal(result.error, expectedError, JSON.stringify(result));
  assert.deepEqual(f.source().subarray(0, f.model.length), f.model); f.check();
  if (copy === 'JFCB0') { assert.equal(result.result, 4); assert.equal(f.call('JSAVE').error, 6); }
  else { assert.equal(result.result, 2); assert.equal(f.m.read(s.JDEGRADE), 1); assert.equal(f.call('JSAVE').error, 0); }
  rows.push({ case: 'terminal uncertainty freezes instead of rollback; one verified durable commit permits degraded success', copy, ...result });
}
const foreign = rig(8192, { foreign: true }); foreign.edit(0, '!');
assert.equal(foreign.call('JSAVE').error, 4); assert.deepEqual(foreign.source(), foreign.physical);
assert.match(Buffer.from(volume(foreign.image, 'A').read('EDIT.JA1')).toString(), /^foreign journal/);
rows.push({ case: 'foreign journal refused without source mutation or foreign overwrite' });
for (const length of [1, 127, 129, 1025]) {
  const f = rig(length); assert.equal(f.call('JSAVE').result, 1); assert.deepEqual(f.source(), f.physical);
  f.edit(0, '!'); result = f.call('JSAVE'); assert.equal(result.error, 0, JSON.stringify(result));
  const expected = journals(f, f.physical).expected; assert.deepEqual(f.source(), expected); f.check();
  assert.equal(f.source().length, f.physical.length, 'never extend a partial physical group');
  rows.push({ case: 'partial logical EOF canonicalized only on changed Save; short final physical group never extended', length, ...result });
}
const noSub = rig(512, { sub: false }); noSub.edit(511, '!'); result = noSub.call('JSAVE');
assert.equal(result.error, 0); assert.deepEqual(noSub.source(), noSub.model); noSub.check();
rows.push({ case: 'aligned no-SUB physical EOF remains ordinary text without adding terminator', ...result });
for (const occurrence of [1, 5, 9, 13]) {
  const f = rig(1025); f.edit(0, '!'); const stop = f.fault(33, 'JFCB0', occurrence, null, true);
  result = f.call('JSAVE'); stop(); assert.equal(result.error, 7, JSON.stringify(result));
  assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(f.source(), f.physical); f.check();
  rows.push({ case: 'corrupt returned prepared header/group/before/after record prevents source mutation', occurrence, ...result });
}
for (const [fn, target, occurrence] of [[22, 'JFCB0', 1], [22, 'JFCB1', 1], [34, 'JFCB0', 1], [34, 'JFCB1', 5], [16, 'JFCB0', 1], [48, null, 1]]) {
  const f = rig(1025); f.edit(0, '!'); const stop = f.fault(fn, target, occurrence);
  result = f.call('JSAVE'); stop(); assert.equal(result.error, 2, JSON.stringify(result));
  assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(f.source(), f.physical); f.check();
  rows.push({ case: 'preparation API failure after effects never authorizes source mutation', fn, target, occurrence, ...result });
}
const full = rig(1025, { full: true });
// Full data area also prevents accepting insertion data; unchanged Save is valid.
assert.equal(full.call('JSAVE').result, 1); assert.deepEqual(full.source(), full.physical);
rows.push({ case: 'unchanged Save needs no additional card allocation even on full data area' });
const directory = rig(1025); directory.edit(0, '!'); directory.fillDirectory(); result = directory.call('JSAVE');
assert.equal(result.error, 2); assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(directory.source(), directory.physical); directory.check();
rows.push({ case: 'actual full directory rejects journal creation and preserves accepted edits', ...result });
const ro = rig(1025); ro.edit(0, '!'); ro.m.write(s.FCB + 9, ro.m.read(s.FCB + 9) | 128);
assert.equal(ro.bdos(30, s.FCB), 0); assert.equal(ro.bdos(48, 0), 0); result = ro.call('JSAVE');
assert.equal(result.error, 8); assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(ro.source(), ro.physical); ro.check();
rows.push({ case: 'read-only source refused before any source data write', ...result });
const changed = rig(1025); changed.edit(0, '!');
changed.m.write(s.FCB + 33, 0); changed.m.write(s.FCB + 34, 0); changed.m.write(s.FCB + 35, 0);
assert.equal(changed.bdos(26, s.PUTBUF), 0); assert.equal(changed.bdos(33, s.FCB), 0); changed.m.write(s.PUTBUF, 35);
assert.equal(changed.bdos(34, s.FCB), 0); assert.ok(changed.bdos(16, s.FCB) < 4); assert.equal(changed.bdos(48, 0), 0);
const external = changed.source(); result = changed.call('JSAVE'); assert.equal(result.error, 3); assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(changed.source(), external);
rows.push({ case: 'competing real-ROM source write is detected by fresh identity check', ...result });
const growth = rig(1025); put(growth.m, s.EDITPOS, 0); growth.m.write(s.PUTLEN, 1); growth.m.write(s.PUTLEN + 1, 0); growth.m.write(s.PUTBUF, 33);
assert.equal(growth.call('EDINSERT').error, 0); result = growth.call('JSAVE'); assert.equal(result.error, 1); assert.equal(result.sourceRecordWrites, 0); assert.deepEqual(growth.source(), growth.physical);
rows.push({ case: 'size-changing document explicitly refused by first fixed-size Save scope', ...result });
const out = resolve(process.argv[2] ?? join(root, 'build/ted-paged/save.json')); mkdirSync(dirname(out), { recursive: true });
const files = ['jsprobe.asm', 'jio.asm', 'jprep.asm', 'jcheck.asm', 'japply.asm', 'jwcore.asm', 'ovprobe.asm', 'orig.asm', 'edit.asm', 'cache.asm', 'spans.asm', 'index.asm', 'idcore.asm', 'crc32.asm'];
writeFileSync(out, JSON.stringify({ scope: 'Live fixed-size journaled Save only; API errors after effects are not power-loss tests. No cold restart, resizing, undo, hardware or independent review qualification.', externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes: bin.bytes.length, binarySha256: sha(bin.bytes),
  externalCoreBuffersBytes: 3328, externalJournalBuffersBytes: 2560, stackReservationBytes: 256,
  sources: Object.fromEntries(files.map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))])), runnerSha256: sha(readFileSync(fileURLToPath(import.meta.url))),
  romSha256: sha(readFileSync(join(tecos, 'build/tecos/tecos.rom'))), cases: rows.length, rows }, null, 2) + '\n');
console.log(`Live Save: ${rows.length} native cases passed; ${out}`);
