import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { boot, standardCard, volume, ROOT } from './lib/fixtures.mjs';
import { finishBarePrompt, publicContext } from './lib/public-caller.mjs';
import { watch } from './lib/census.mjs';
import { DirectServiceLoader, recordReader } from '../tools/lib/direct-service-loader.mjs';
import { packSvc } from '../tools/lib/svc.mjs';
import { check, pinned } from './lib/inputs.mjs';

const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const put = (m, at, n) => { m.write(at, n & 255); m.write(at + 1, n >> 8); };
const bytes = (m, start, end) => Uint8Array.from({ length: end - start }, (_, i) => m.read(start + i));
const pad = file => {
  const out = new Uint8Array(Math.ceil(file.length / 128) * 128).fill(0x1a);
  out.set(file);
  return out;
};
const fixture = ({ image = 389, extra = 19, deps = [], fixups = [10, 260], fail = false } = {}) => {
  const body = new Uint8Array(image).fill(0x35);
  body[0] = 0x44;
  body[3] = 1;
  body[8] = extra & 255;
  body[9] = extra >> 8;
  body.fill(0, 12, 15);
  body.set(Buffer.from('DIRECT  '), 17);
  body.set(fail ? [0x37, 0xc9] : [0xaf, 0x21, 0, 0, 0xc9], 25); // INIT: fail, or no records.
  body.set([0xb7, 0xc9], 30); // REMOVE: carry clear.
  return packSvc(body, { INIT: 0x119, REMOVE: 0x11e }, fixups, { deps }).file;
};

function bench(files, options) {
  const card = standardCard();
  const a = volume(card, 'A');
  for (const [name, file] of Object.entries(files)) a.write(name, file);
  const m = boot(card, options);
  finishBarePrompt(m);
  const call = (name, hl = 0, sp = m.sym('CSTKTOP') - 2) => {
    publicContext(m);
    put(m, sp, 0x60);
    Object.assign(m.cpu.cpu, { pc: m.sym(name), sp, h: hl >> 8, l: hl & 255 });
    const start = m.cycles;
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('CCPENT'), 100_000_000, `${name} return`);
    assert.equal(m.pc, 0x60, 'ordinary return to actual saved PC');
    assert.equal(m.cpu.cpu.sp, sp + 2, 'balanced caller frame');
    publicContext(m);
    return { carry: m.cpu.cpu.flags.C, rc: m.read(m.sym('SVCRC')), cycles: m.cycles - start };
  };
  const load = (name, limit = 0x8100, sp) => {
    const fcb = m.sym('CMDFCB');
    for (let i = 0; i < 36; i += 1) m.write(fcb + i, 0);
    const [stem, ext] = name.split('.');
    [...Buffer.from(stem.padEnd(8) + ext.padEnd(3))].forEach((b, i) => m.write(fcb + 1 + i, b));
    return call('svcLive', limit, sp);
  };
  return { m, call, load };
}

function watchCallbacks(m) {
  const step = m.step.bind(m), callbacks = [];
  let pending, active;
  m.step = () => {
    const cpu = m.cpu.cpu;
    if (m.pc === m.sym('SVCCALL')) {
      const field = cpu.h * 256 + cpu.l;
      pending = { field: cpu.l, target: (field & 0xff00) + word(m, field) };
    }
    if (pending && m.pc === pending.target) {
      active = { ...pending, entrySp: cpu.sp, lowSp: cpu.sp, back: word(m, cpu.sp) };
      pending = undefined;
    }
    if (active) {
      // Count the physical caller stack, separately from a ROM stack switch.
      if (m.classicBankIn && cpu.sp >= m.sym('CSTKBAS') && cpu.sp <= active.entrySp) {
        active.lowSp = Math.min(active.lowSp, cpu.sp);
      }
      if (m.pc === active.back) {
        assert.equal(cpu.sp, active.entrySp + 2, 'callback consumes exactly its saved return');
        callbacks.push([active.field, active.entrySp - active.lowSp]);
        active = undefined;
      }
    }
    return step();
  };
  return callbacks;
}

test('direct load preserves caller IY on success, malformed input and absent files', () => {
  const damaged = fixture();
  damaged[0] = 0;
  const t = bench({ 'GOOD.SVC': fixture(), 'BAD.SVC': damaged });
  for (const [name, carry] of [['GOOD.SVC', 0], ['BAD.SVC', 1], ['ABSENT.SVC', 1]]) {
    t.m.cpu.cpu.iy = 0x5a37;
    assert.equal(t.load(name).carry, carry, name);
    assert.equal(t.m.cpu.cpu.iy, 0x5a37, `${name}: the staged entry's index scope is retained`);
  }
});

test('executed record transfers retain 0100h, metadata tails, extra RAM and older owners through LIFO', () => {
  const first = fixture(), second = fixture({ image: 513, extra: 0 });
  const t = bench({ 'ONE.SVC': first, 'TWO.SVC': second });
  const { m } = t, ceiling = word(m, 6);
  for (let at = 0x100; at < 0x8100; at += 1) m.write(at, at * 17 & 255);
  const protectedBytes = bytes(m, 0x100, 0x8100);
  const original = bytes(m, 0, 65536);
  const modelMemory = original.slice();
  const model = new DirectServiceLoader({ memory: modelMemory, ceiling, protectedEnd: 0x8100, bentry: m.sym('BENTRY') });
  const expected = model.load(recordReader(pad(first)));
  assert.equal(t.load('ONE.SVC').carry, 0);
  const base = word(m, 6);
  assert.equal(base, expected.base);
  assert.deepEqual(bytes(m, base, base + expected.image), modelMemory.subarray(base, base + expected.image));
  assert.deepEqual(bytes(m, base + expected.image, expected.upper), original.subarray(base + expected.image, expected.upper));
  const resident = bytes(m, base, ceiling);
  assert.equal(t.load('TWO.SVC').carry, 0);
  assert.deepEqual(bytes(m, base, ceiling), resident);
  assert.equal(t.call('SVCUNL').carry, 0);
  assert.equal(word(m, 6), base);
  assert.equal(t.call('SVCUNL').carry, 0);
  assert.equal(word(m, 6), ceiling);
  assert.deepEqual(bytes(m, 0x100, 0x8100), protectedBytes);
});

test('executed exact bound, one-byte overlap and automatic TPA return-frame protection', () => {
  for (const delta of [0, 1]) {
    const t = bench({ 'FIT.SVC': fixture({ image: 256, extra: 256, fixups: [10] }) });
    const base = (word(t.m, 6) & 0xff00) - 512;
    const before = bytes(t.m, 0x100, base);
    assert.equal(t.load('FIT.SVC', base + delta).carry, delta);
    assert.deepEqual(bytes(t.m, 0x100, base), before);
  }
  const t = bench({ 'FIT.SVC': fixture({ image: 256, extra: 256, fixups: [10] }) });
  const ceiling = word(t.m, 6), base = (ceiling & 0xff00) - 512;
  assert.equal(t.load('FIT.SVC', 0x100, base).carry, 1, 'saved PC at base extends two bytes past candidate');
  assert.equal(word(t.m, 6), ceiling);
});

test('page-aligned ceiling rejects both frame bytes and adjacent stack starts before target DMA', () => {
  for (const offset of [-3, -2, -1, 0, 1]) {
    const t = bench({ 'ONE.SVC': fixture(), 'TWO.SVC': fixture({ image: 256, extra: 0, fixups: [10] }) });
    assert.equal(t.load('ONE.SVC').carry, 0);
    const { m } = t, ceiling = word(m, 6);
    assert.equal(ceiling % 256, 0);
    const frame = ceiling + offset;
    const fcb = m.sym('CMDFCB');
    for (let i = 0; i < 36; i += 1) m.write(fcb + i, 0);
    [...Buffer.from('TWO     SVC')].forEach((b, i) => m.write(fcb + 1 + i, b));
    put(m, frame, 0x60);
    const savedFrame = bytes(m, frame, frame + 2);
    Object.assign(m.cpu.cpu, { pc: m.sym('svcLive'), sp: frame, h: 1, l: 0 });
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('svcImage'), 100_000_000, 'frame rejection before image transfer');
    assert.equal(m.pc, 0x60, `entry SP ceiling${offset}: no target image DMA`);
    assert.equal(m.cpu.cpu.flags.C, 1);
    assert.equal(m.cpu.cpu.sp, frame + 2);
    assert.deepEqual(bytes(m, frame, frame + 2), savedFrame, 'both return bytes survive');
    assert.equal(word(m, 6), ceiling);
  }
});

test('executed missing dependencies, relocation damage, truncated image and INIT failure recover', () => {
  const bad = fixture({ image: 130, fixups: [], deps: [{ name: 'ABSENT', version: 2 }] });
  const reloc = fixture({ image: 130, fixups: [] });
  const wild = new Uint8Array(reloc.length + 1);
  wild.set(reloc);
  wild[10] = 1;
  wild[reloc.length] = 106; // Fixup exactly at image end.
  for (const file of [bad, wild, fixture().subarray(0, 128), fixture({ fail: true })]) {
    const t = bench({ 'BAD.SVC': file, 'GOOD.SVC': fixture() });
    const ceiling = word(t.m, 6), protectedBytes = bytes(t.m, 0x100, 0x8100);
    assert.equal(t.load('BAD.SVC').carry, 1);
    assert.equal(word(t.m, 6), ceiling);
    assert.equal(word(t.m, t.m.sym('REGHEAD')), 0);
    assert.equal(t.m.read(t.m.sym('SlDisk')), 0);
    assert.equal(t.load('GOOD.SVC').carry, 0);
    assert.equal(t.call('SVCUNL').carry, 0);
    assert.equal(word(t.m, 6), ceiling);
    assert.deepEqual(bytes(t.m, 0x100, 0x8100), protectedBytes);
  }
});

test('failed direct DMA is confined to its image record and a subsequent load recovers', () => {
  const t = bench({ 'GOOD.SVC': fixture() }), { m } = t;
  const ceiling = word(m, 6), protectedBytes = bytes(m, 0x100, 0x8100);
  const base = (ceiling & 0xff00) - 512;
  const afterImage = bytes(m, base + 389, ceiling);
  const step = m.step.bind(m);
  let reads = 0;
  m.step = () => {
    if (m.pc === 5 && m.cpu.cpu.c === 20 && m.read(m.sym('SlDisk')) && ++reads === 2) {
      const cpu = m.cpu.cpu, dma = word(m, m.sym('CURDMA'));
      assert.equal(dma, base + 128);
      for (let i = 0; i < 128; i += 1) m.write(dma + i, 0xdd);
      cpu.pc = word(m, cpu.sp);
      cpu.sp += 2;
      cpu.a = 7;
      return { cycles: 0 };
    }
    return step();
  };
  assert.equal(t.load('GOOD.SVC').carry, 1);
  m.step = step;
  assert.equal(word(m, 6), ceiling);
  assert.deepEqual(bytes(m, base + 389, ceiling), afterImage);
  assert.deepEqual(bytes(m, 0x100, 0x8100), protectedBytes);
  assert.equal(t.load('GOOD.SVC').carry, 0);
  assert.equal(t.call('SVCUNL').carry, 0);
});

test('dependency phase reuse survives a real sequential FCB extent crossing', () => {
  const body = new Uint8Array(389);
  body[0] = 0x44;
  body[3] = 1;
  body.set(Buffer.from('PROVIDER'), 17);
  body.set([0xaf, 0x21, 64, 0, 0xc9, 0xb7, 0xc9], 25);
  body.set([0, 0, ...Buffer.from('PROVIDER'), 2, 128, 0], 64);
  const provider = packSvc(body, { INIT: 0x119, REMOVE: 0x11e }, [3, 51]).file;
  const client = fixture({ image: 0x3bff, extra: 0,
    deps: Array.from({ length: 255 }, () => ({ name: 'PROVIDER', version: 2 })) });
  const t = bench({ 'PROV.SVC': provider, 'CLIENT.SVC': client }), { m } = t;
  const depths = watch(m);
  const ceiling = word(m, 6);
  assert.equal(t.load('PROV.SVC', 0x100).carry, 0);
  const head = word(m, m.sym('REGHEAD'));
  assert.equal(t.load('CLIENT.SVC', 0x100).carry, 0);
  assert.equal(word(m, 6), 0x7a00, 'unchanged service floor admits the exact page capacity');
  assert.equal(word(m, m.sym('REGHEAD')), head);
  assert.ok(m.read(m.sym('CMDFCB') + 12) > 0, 'BDOS advanced the actual sequential extent');
  assert.equal(t.call('SVCUNL').carry, 0);
  assert.equal(t.call('SVCUNL').carry, 0);
  assert.equal(word(m, 6), ceiling);
  assert.ok(depths().ccp.deepest <= 42, 'existing physical stack bound and guards');
});

test('a chaining BIOS READ hook and BDOS refill/close may clobber the header register', () => {
  const file = fixture({ image: 1025, extra: 0, fixups: Array.from({ length: 700 }, (_, i) => i + 100) });
  const t = bench({ 'CLOBBER.SVC': file }), { m } = t;
  const readVector = m.sym('RAMBIOS') + 13 * 3 + 1;
  const chain = word(m, readVector), hook = 0x78;
  [0xfd, 0x21, 0, 0, 0xc3, chain & 255, chain >> 8].forEach((b, i) => m.write(hook + i, b));
  put(m, readVector, hook);
  const step = m.step.bind(m), pending = [], clobbered = new Set();
  let biosReads = 0, scratchReads = 0;
  m.step = () => {
    const cpu = m.cpu.cpu;
    if (m.pc === hook) biosReads += 1;
    if (m.pc === 5 && [16, 20, 26].includes(cpu.c)) {
      pending.push({ back: word(m, cpu.sp), sp: cpu.sp + 2, fn: cpu.c });
      if (cpu.c === 20 && word(m, m.sym('CURDMA')) === m.sym('LOADBUF')) scratchReads += 1;
    }
    const returned = pending.at(-1);
    if (returned && m.pc === returned.back && cpu.sp === returned.sp) {
      cpu.iy = 0;
      clobbered.add(returned.fn);
      pending.pop();
    }
    return step();
  };
  const ceiling = word(m, 6), protectedBytes = bytes(m, 0x100, 0x8100);
  assert.equal(t.load('CLOBBER.SVC').carry, 0);
  assert.ok(biosReads > 0, 'executed chaining BIOS hook');
  assert.ok(scratchReads > 2, 'first header, mixed tail and later metadata refill');
  assert.deepEqual([...clobbered].sort((a, b) => a - b), [16, 20, 26]);
  assert.equal(t.call('SVCUNL').carry, 0);
  assert.equal(word(m, 6), ceiling);
  assert.deepEqual(bytes(m, 0x100, 0x8100), protectedBytes);
});

test('callback stack depth is measured from its actual entry, separately from loader frames', () => {
  for (const depth of [0, 6]) {
    const body = new Uint8Array(389);
    body[0] = 0x44;
    body[3] = 1;
    body[14] = depth;
    body.set(Buffer.from('DEPTH   '), 17);
    body.set([...Array(depth / 2).fill(0xf5), ...Array(depth / 2).fill(0xf1), 0xaf, 0x21, 0, 0, 0xc9], 25);
    body.set([0xb7, 0xc9], 60);
    const file = packSvc(body, { INIT: 0x119, REMOVE: 0x13c }, []).file;
    const t = bench({ 'DEPTH.SVC': file }), { m } = t;
    const callbacks = watchCallbacks(m);
    assert.equal(t.load('DEPTH.SVC').carry, 0);
    assert.equal(t.call('SVCUNL').carry, 0);
    assert.deepEqual(callbacks, [[15, depth], [4, 0]]);
  }
});

test('a recognised EX record must contain its complete entry word inside the image', () => {
  for (const image of [28, 29, 30]) {
    const file = fixture({ image: 130, extra: 0, fixups: [] });
    file[4] = 25;
    file[6] = image;
    file[7] = 0;
    file.set([69, 88, 1], 25);
    file[29] = 25;
    file[30] = 0;
    const t = bench({ 'SHORT.SVC': file }), { m } = t;
    const ceiling = word(m, 6), base = (ceiling & 0xff00) - 256;
    // Stale page waste must not supply the missing entry bytes.
    m.write(base + 29, 25);
    m.write(base + 30, 0);
    const fcb = m.sym('CMDFCB');
    for (let i = 0; i < 36; i += 1) m.write(fcb + i, 0);
    [...Buffer.from('SHORT   SVC')].forEach((b, i) => m.write(fcb + 1 + i, b));
    const sp = m.sym('CSTKTOP') - 2;
    put(m, sp, 0x60);
    Object.assign(m.cpu.cpu, { pc: m.sym('svcLive'), sp, h: 0x81, l: 0 });
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('SVCCALL'), 100_000_000, 'short EX refusal');
    assert.equal(m.pc, 0x60, `image ${image}: incomplete entry never reaches INIT`);
    assert.equal(m.cpu.cpu.flags.C, 1);
    assert.equal(word(m, 6), ceiling);
  }
});

// The remote services are the starter card's LIVE services, pinned in
// test/inputs.json. TEA and TBUG, which this test loaded before, left the
// card at revision 45.
const REMOTE = ['LIVE', 'LIVEDBG', 'LIVEED', 'LIVEDSK'].map(name => ({ name, input: pinned(`${name}.SVC`) }));

test('unchanged pinned LIVE services individually match model bytes, install and unload via actual BDOS records',
  { skip: REMOTE.find(r => r.input.skip)?.input.skip }, () => {
  const evidence = [];
  for (const { name, input } of REMOTE) {
    check(input);
    const file = readFileSync(input.path), t = bench({ [`${name}.SVC`]: file });
    const { m } = t, ceiling = word(m, 6);
    const original = bytes(m, 0, 65536), modelMemory = original.slice();
    const model = new DirectServiceLoader({ memory: modelMemory, ceiling, protectedEnd: 0x8100, bentry: m.sym('BENTRY') });
    const expected = model.load(recordReader(pad(file)));
    const fcb = m.sym('CMDFCB');
    for (let i = 0; i < 36; i += 1) m.write(fcb + i, 0);
    [...Buffer.from(name.padEnd(8) + 'SVC')].forEach((b, i) => m.write(fcb + 1 + i, b));
    const sp = m.sym('CSTKTOP') - 2;
    put(m, sp, 0x60);
    Object.assign(m.cpu.cpu, { pc: m.sym('svcLive'), sp, h: 0x81, l: 0 });
    const start = m.cycles;
    m.runUntil(() => m.pc === m.sym('SVCCALL') || m.pc === 0x60, 100_000_000, 'pre-INIT boundary');
    assert.equal(m.pc, m.sym('SVCCALL'));
    assert.deepEqual(bytes(m, expected.base, expected.base + expected.image), modelMemory.subarray(expected.base, expected.base + expected.image));
    assert.deepEqual(bytes(m, 0x100, 0x8100), original.subarray(0x100, 0x8100));
    assert.equal(m.read(m.sym('SlDisk')), 0, 'file closed before INIT');
    const callbacks = watchCallbacks(m);
    evidence.push({ name, sha256: createHash('sha256').update(file).digest('hex'),
      preInitTstates: m.cycles - start, base: expected.base, pages: expected.pages,
      pageWaste: expected.pageWaste, ceilingSlack: expected.ceilingSlack,
      remainingTpa: expected.remainingTpa, scratchBytes: 128, callbackDepths: callbacks });
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('CCPENT'), 100_000_000, 'actual service INIT return');
    assert.equal(m.pc, 0x60);
    assert.equal(m.cpu.cpu.flags.C, 0, `${name} INIT succeeds`);
    assert.equal(word(m, 6), expected.base);
    assert.equal(t.call('SVCUNL').carry, 0, `${name} REMOVE succeeds`);
    assert.equal(word(m, 6), ceiling);
  }
  mkdirSync(resolve(ROOT, 'build/direct-service-inputs'), { recursive: true });
  writeFileSync(resolve(ROOT, 'build/direct-service-inputs/z80-evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
});
