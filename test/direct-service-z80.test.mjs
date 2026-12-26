import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, standardCard, volume } from './lib/fixtures.mjs';
import { finishBarePrompt, publicContext } from './lib/public-caller.mjs';
import { packSvc } from '../tools/lib/svc.mjs';

const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const put = (m, at, n) => { m.write(at, n & 255); m.write(at + 1, n >> 8); };
const bytes = (m, start, end) => Uint8Array.from({ length: end - start }, (_, i) => m.read(start + i));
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

