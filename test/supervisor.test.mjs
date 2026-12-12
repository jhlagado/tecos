import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { makeSvc, packSvc } from '../tools/lib/svc.mjs';
import { assembleProgram } from '../tools/lib/assemble.mjs';
import { ABI, boot, standardCard, volume, ROOT } from './lib/fixtures.mjs';
import { finishBarePrompt, publicContext } from './lib/public-caller.mjs';
import { watch } from './lib/census.mjs';

const supervisor = await makeSvc(resolve(ROOT, 'services/supv.asm'), { work: resolve(ROOT, 'build/supv') });
mkdirSync(resolve(ROOT, 'build/supv'), { recursive: true });
writeFileSync(resolve(ROOT, 'build/supv/SUPV.SVC'), supervisor.file);
const measurements = [];
const performance = {};
const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const put = (m, at, n) => { m.write(at, n & 255); m.write(at + 1, n >> 8); };
const region = (m, at, n) => Uint8Array.from({ length: n }, (_, i) => m.read(at + i));
const child = ({ flags = 1, fail = false, badList = false, refuses = false } = {}) => {
  const data = new Uint8Array(130).fill(0x35);
  data[0] = 0x44;
  data[3] = flags;
  data.fill(0, 8, 15);
  data.set(Buffer.from('CHILD   '), 17);
  data.set(fail ? [0x37, 0xc9] : [0xaf, 0x21, badList ? 1 : 0, 0, 0xc9], 25);
  data.set([refuses ? 0x37 : 0xb7, 0xc9], 30);
  return packSvc(data, { INIT: 0x119, REMOVE: 0x11e }, badList ? [3, 50] : [50]).file;
};

function bench(files = {}) {
  const card = standardCard(), a = volume(card, 'A');
  a.write('SUPV.SVC', supervisor.file);
  for (const [name, file] of Object.entries(files)) a.write(name, file);
  const m = boot(card);
  finishBarePrompt(m);
  const call = (pc, hl = 0, de = 0, bc = 0, sp = 0x7000) => {
    publicContext(m);
    put(m, sp, 0x60);
    Object.assign(m.cpu.cpu, { pc, sp, h: hl >> 8, l: hl & 255,
      d: de >> 8, e: de & 255, b: bc >> 8, c: bc & 255 });
    let low = sp;
    const cycles = m.cycles;
    m.runUntil(() => {
      const now = m.cpu.cpu.sp;
      if (now >= 0x6000 && now <= sp) low = Math.min(low, now);
      return m.pc === 0x60 || m.pc === m.sym('CCPENT');
    }, 100_000_000, 'supervisor caller return');
    assert.equal(m.pc, 0x60);
    assert.equal(m.cpu.cpu.sp, sp + 2);
    publicContext(m);
    measurements.push({ pc, selector: bc, callerStackBytes: sp + 2 - low, cycles: m.cycles - cycles });
    return { carry: m.cpu.cpu.flags.C, a: m.cpu.cpu.a,
      hl: m.cpu.cpu.h * 256 + m.cpu.cpu.l, de: m.cpu.cpu.d * 256 + m.cpu.cpu.e, b: m.cpu.cpu.b };
  };
  const fcb = name => {
    const at = 0x600;
    for (let i = 0; i < 36; i += 1) m.write(at + i, 0);
    const [stem, ext] = name.split('.');
    [...Buffer.from(stem.padEnd(8) + ext.padEnd(3))].forEach((b, i) => m.write(at + 1 + i, b));
    return at;
  };
  const native = (op, hl = 0, de = 0) => call(m.sym('TEC_SVC'), hl, de, op * 256 + ABI.TN_RES);
  assert.equal(native(ABI.RES_LOAD, 0x8100, fcb('SUPV.SVC')).carry, 0);
  const name = 0x680;
  [...Buffer.from('SUPV    ')].forEach((b, i) => m.write(name + i, b));
  const found = call(m.sym('TEC_SVC'), 0, name, 256 + ABI.TN_FIND);
  assert.equal(found.carry, 0);
  const table = found.hl, context = 0x500;
  put(m, context, 0x8100);
  const invoke = (offset, ctx = context, de = 0) => call(word(m, table + offset), ctx, de);
  return { m, call, native, fcb, invoke, table, context };
}

test('a real target resumes after two loads and reverse unload through the registered supervisor', async () => {
  const t = bench({ 'ONE.SVC': child(), 'TWO.SVC': child() }), { m } = t;
  const demo = await assembleProgram(resolve(ROOT, 'programs/SUPDEMO.ASM'));
  const root = word(m, 6);
  for (let at = 0x100; at < 0x8100; at += 1) m.write(at, at * 17 & 255);
  demo.bytes.forEach((b, i) => m.write(0x100 + i, b));
  const before = region(m, 0x100, 0x8000);
  const vectors = Uint8Array.from({ length: 48 }, (_, i) => i * 7 & 255);
  vectors.forEach((b, i) => m.write(8 + i, b));
  m.cpu.cpu.pc = 0x100;
  m.runUntil(() => m.pc === demo.symbols.WAITKEY || m.pc === demo.symbols.FAILED,
    100_000_000, 'live target continuation');
  assert.equal(m.pc, demo.symbols.WAITKEY);
  assert.equal(m.read(demo.symbols.PROGRESS), 4);
  assert.equal(word(m, 6), root);
  assert.deepEqual(region(m, 8, 48), vectors);
  const after = region(m, 0x100, 0x8000);
  const mutable = [[demo.symbols.TABLE, 2], [demo.symbols.PROGRESS, 1],
    [demo.symbols.CONTEXT, 55], [0x6fe0, 32]]; // Dedicated demo stack, measured separately.
  for (let i = 0; i < before.length; i += 1) {
    if (!mutable.some(([at, count]) => i + 0x100 >= at && i + 0x100 < at + count)) assert.equal(after[i], before[i], `target byte ${i + 0x100}`);
  }
  assert.match(m.text(), /Supervisor OK/);
});

test('root ownership, foreign heads and generation changes refuse without adopting another owner', () => {
  const t = bench({ 'ONE.SVC': child(), 'TWO.SVC': child() });
  const root = word(t.m, 6);
  assert.equal(t.invoke(0).carry, 0);
  assert.equal(t.invoke(4).carry, 1, 'root is never popped');
  assert.equal(t.invoke(2, t.context, t.fcb('ONE.SVC')).carry, 0);
  const own = word(t.m, 6), ctx = region(t.m, t.context, 7);
  assert.equal(t.native(ABI.RES_LOAD, 0x8100, t.fcb('TWO.SVC')).carry, 0);
  assert.equal(t.invoke(4).carry, 1);
  assert.deepEqual(region(t.m, t.context, 7), ctx);
  assert.equal(t.native(ABI.RES_UNLD, word(t.m, 6)).carry, 0);
  assert.equal(word(t.m, 6), own);
  assert.equal(t.invoke(4).carry, 1, 'changed generation prevents stale ownership');
  assert.equal(t.native(ABI.RES_UNLD, own).carry, 0);
  assert.equal(word(t.m, 6), root);
});

test('failed load, refusal, protected bounds and nonremovable children retain accurate ownership', () => {
  const t = bench({ 'FAIL.SVC': child({ fail: true }), 'STAY.SVC': child({ flags: 0 }) });
  const { m, context } = t, root = word(m, 6);
  assert.equal(t.invoke(0).carry, 0);
  assert.equal(t.invoke(2, context, t.fcb('FAIL.SVC')).carry, 1);
  assert.equal(word(m, context + 4), root);
  assert.equal(t.invoke(2, context, t.fcb('STAY.SVC')).carry, 0);
  const top = word(m, 6);
  assert.equal(t.invoke(4).carry, 1);
  assert.equal(word(m, 6), top);
  assert.equal(word(m, context + 4), top);
  put(m, 0x580, 0x580 + 54);
  const invalid = region(m, 0x580, 55);
  assert.equal(t.invoke(0, 0x580).carry, 1, 'context itself must be protected');
  assert.deepEqual(region(m, 0x580, 55), invalid);
});

test('native selector rejects unsupported operations, busy callbacks and enabled interrupts', () => {
  assert.deepEqual([ABI.TN_RES, ABI.RES_LOAD, ABI.RES_UNLD, ABI.RES_TOP, ABI.TN_COUNT], [29, 0, 1, 2, 30]);
  const t = bench(), top = word(t.m, 6);
  assert.equal(t.native(3).carry, 1);
  t.m.write(t.m.sym('SVCBSY'), 0x80);
  assert.equal(t.native(ABI.RES_TOP).carry, 1);
  t.m.write(t.m.sym('SVCBSY'), 0);
  t.m.cpu.cpu.iff1 = t.m.cpu.cpu.iff2 = true;
  assert.equal(t.native(ABI.RES_TOP).carry, 1);
  t.m.cpu.cpu.iff1 = t.m.cpu.cpu.iff2 = false;
  t.m.cpu.cpu.ix = 0x1234;
  t.m.cpu.cpu.iy = 0x5678;
  assert.equal(t.native(ABI.RES_TOP).hl, top);
  assert.equal(t.m.cpu.cpu.ix, 0x1234);
  assert.equal(t.m.cpu.cpu.iy, 0x5678);
});

test('unchanged remote tools alternate beneath the same live session',
  { skip: !existsSync(resolve(ROOT, 'build/direct-service-inputs/TEA.SVC')) }, () => {
    const files = Object.fromEntries(['TEA', 'TBUG'].map(name => [`${name}.SVC`, readFileSync(resolve(ROOT, 'build/direct-service-inputs', `${name}.SVC`))]));
    const t = bench(files), { m } = t, root = word(m, 6);
    assert.equal(t.invoke(0).carry, 0);
    const before = region(m, 0x1000, 0x5800);
    for (const name of ['TEA.SVC', 'TBUG.SVC']) {
      assert.equal(t.invoke(2, t.context, t.fcb(name)).carry, 0, name);
      assert.equal(t.invoke(4).carry, 0, `${name} removed`);
      assert.equal(word(m, 6), root);
      assert.deepEqual(region(m, 0x1000, 0x5800), before);
    }
  });


test('session exact fit accepts and a one-byte protected overlap refuses without a write', () => {
  const t = bench({ 'ONE.SVC': child() }), { m, context } = t;
  const root = word(m, 6), base = (root & 0xff00) - 256;
  put(m, context, base);
  m.write(base - 1, 0x5a);
  m.write(0x100, 0xa5);
  assert.equal(t.invoke(0).carry, 0);
  assert.equal(t.invoke(2, context, t.fcb('ONE.SVC')).carry, 0);
  assert.equal(word(m, 6), base);
  assert.equal(m.read(base - 1), 0x5a);
  assert.equal(m.read(0x100), 0xa5);
  assert.equal(t.invoke(4).carry, 0);
  put(m, context, base + 1);
  assert.equal(t.invoke(0).carry, 0);
  const protectedByte = m.read(base);
  assert.equal(t.invoke(2, context, t.fcb('ONE.SVC')).carry, 1);
  assert.equal(m.read(base), protectedByte);
  assert.equal(word(m, 6), root);
  assert.equal(t.native(ABI.RES_UNLD, root - 1).carry, 1);
  assert.equal(word(m, 6), root);
});

test('failed registry publication retained after REMOVE refusal remains owned and cannot be popped', () => {
  const t = bench({ 'KEEP.SVC': child({ badList: true, refuses: true }) });
  const root = word(t.m, 6);
  assert.equal(t.invoke(0).carry, 0);
  const result = t.invoke(2, t.context, t.fcb('KEEP.SVC'));
  assert.equal(result.carry, 1);
  assert.equal(result.de & 255, 2);
  assert.ok(word(t.m, 6) < root);
  assert.equal(word(t.m, t.context + 4), word(t.m, 6));
  assert.equal(t.invoke(4).carry, 1);
  assert.equal(word(t.m, t.context + 4), word(t.m, 6));
});

test('native and session costs are measured with the same child and cold file cache', () => {
  for (const session of [false, true]) {
    const t = bench({ 'ONE.SVC': child() });
    const fixedStacks = watch(t.m);
    if (session) assert.equal(t.invoke(0).carry, 0);
    const load = session ? t.invoke(2, t.context, t.fcb('ONE.SVC'))
      : t.native(ABI.RES_LOAD, 0x8100, t.fcb('ONE.SVC'));
    assert.equal(load.carry, 0);
    const loaded = { ...measurements.at(-1) };
    const pop = session ? t.invoke(4) : t.native(ABI.RES_UNLD, word(t.m, 6));
    assert.equal(pop.carry, 0);
    performance[session ? 'session' : 'native'] = {
      load: loaded, pop: { ...measurements.at(-1) }, fixedStacks: fixedStacks(),
    };
  }
  for (const [name, usage] of Object.entries(performance.session.fixedStacks)) {
    assert.ok(usage.deepest <= performance.native.fixedStacks[name].deepest, `${name}: no fixed-stack growth`);
  }
});

test('prototype prices and operation stack measurements are explicit', () => {
  assert.ok(supervisor.image <= 256, 'one-page supervisor image');
  writeFileSync(resolve(ROOT, 'build/supv/evidence.json'), JSON.stringify({
    imageBytes: supervisor.image, fileBytes: supervisor.file.length,
    pages: Math.ceil(supervisor.image / 256), pageSlack: 256 - supervisor.image,
    serviceWorkspaceBytes: 0, callerContextBytes: 55, performance, measurements,
  }, null, 2) + '\n');
});

test('the public bridge protects both return bytes at a page-aligned allocation boundary', () => {
  for (const offset of [-2, -1, 0]) {
    const t = bench({ 'ONE.SVC': child() }), { m } = t;
    const root = word(m, 6), base = (root & 0xff00) - 256;
    const sp = base + offset;
    const result = t.call(m.sym('TEC_SVC'), 0x100, t.fcb('ONE.SVC'), ABI.TN_RES, sp);
    assert.equal(result.carry, offset === -2 ? 0 : 1, `frame starts at base ${offset}`);
    assert.equal(word(m, sp), 0x60, 'both return bytes survive');
    assert.equal(word(m, 6), offset === -2 ? base : root);
  }
});

test('the disposable card boots, loads the COM from disk, resumes and returns by warm boot', async () => {
  await import('../tools/supervisor.mjs');
  const demo = await assembleProgram(resolve(ROOT, 'programs/SUPDEMO.ASM'));
  const m = boot(new Uint8Array(readFileSync(resolve(ROOT, 'build/supv/demo.img'))));
  m.type('SUPDEMO\r');
  m.runUntil(() => m.pc === demo.symbols.WAITKEY || m.pc === demo.symbols.FAILED,
    100_000_000, 'disk-loaded demonstration');
  assert.equal(m.pc, demo.symbols.WAITKEY);
  assert.equal(m.read(demo.symbols.PROGRESS), 4);
  assert.match(m.text(), /Supervisor OK/);
  m.type('x');
  m.runUntil(() => m.ready(), 100_000_000, 'ordinary prompt after demo warm boot');
  assert.match(m.text(), /A:SUPERVISOR>$/);
});
