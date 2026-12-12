// Real tool entries under a synthetic foreground caller with an actual return
// frame and immutable 0100h..2FFFh target sentinels. The editable project is
// at 4000h and the load bound at 6000h. This does not implement managed entry.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { makeSvc } from '../tools/lib/svc.mjs';
import { ABI, ROOT, boot, standardCard, volume } from './lib/fixtures.mjs';
import { finishBarePrompt, publicContext } from './lib/public-caller.mjs';

const supervisor = await makeSvc(resolve(ROOT, 'services/supv.asm'), { work: resolve(ROOT, 'build/supv-entry') });
const root = ROOT, project = resolve(ROOT, 'test/fixtures/supervisor-project');
const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const put = (m, at, n) => { m.write(at, n & 255); m.write(at + 1, n >> 8); };
const bytes = (m, at, n) => Uint8Array.from({ length: n }, (_, i) => m.read(at + i));
const rows = m => [0, 1, 2, 3].map(row => String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(row * 20, row * 20 + 20)));
const report = [];
for (const name of ['TEA', 'TBUG']) {
 test(`unchanged ${name} interactive exit preserves a protected caller region`, {
  skip: !existsSync(resolve(ROOT, 'build/direct-service-inputs', `${name}.SVC`)),
 }, () => {
  const file = readFileSync(resolve(root, 'build/direct-service-inputs', `${name}.SVC`));
  const card = standardCard(), a = volume(card, 'A');
  a.write('SUPV.SVC', supervisor.file);
  a.write(`${name}.SVC`, file);
  for (const type of ['TEA', 'LIN', 'REF', 'SYM']) a.write(`PROBE.${type}`, readFileSync(resolve(project, `PROBE.${type}`)));
  const m = boot(card, { matrix: true });
  m.command('CON TTY');
  finishBarePrompt(m);
  const start = (pc, hl = 0, de = 0, bc = 0) => {
    publicContext(m); put(m, 0x5f00, 0x60);
    Object.assign(m.cpu.cpu, { pc, sp: 0x5f00, a: 0, h: hl >> 8, l: hl & 255,
      d: de >> 8, e: de & 255, b: bc >> 8, c: bc & 255 });
  };
  const call = (...args) => {
    start(...args);
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('CCPENT'), 100_000_000, 'public call return');
    assert.equal(m.pc, 0x60); assert.equal(m.cpu.cpu.sp, 0x5f02);
    assert.equal(m.cpu.cpu.flags.C, 0);
    return m.cpu.cpu.h * 256 + m.cpu.cpu.l;
  };
  const fcb = stem => {
    for (let i = 0; i < 36; i += 1) m.write(0x3d00 + i, 0);
    [...Buffer.from(stem.padEnd(8) + 'SVC')].forEach((b, i) => m.write(0x3d01 + i, b));
    return 0x3d00;
  };
  call(m.sym('TEC_SVC'), 0x6000, fcb('SUPV'), ABI.TN_RES);
  [...Buffer.from('SUPV    ')].forEach((b, i) => m.write(0x3d80 + i, b));
  const table = call(m.sym('TEC_SVC'), 0, 0x3d80, 256 + ABI.TN_FIND), context = 0x3e00;
  put(m, context, 0x6000);
  call(word(m, table), context);
  call(word(m, table + 2), context, fcb(name));
  const rootTop = word(m, context + 2);
  const base = word(m, 6), external = name === 'TEA' ? 6740 : 131;
  assert.ok(base - external >= 0x6000, 'explicit workspace/guest-gap preflight');
  for (let at = 0x100; at < 0x3000; at += 1) m.write(at, at * 17 & 255);
  const target = bytes(m, 0x100, 0x2f00);
  for (let i = 0; i < 36; i += 1) m.write(0x5c + i, 0);
  [...Buffer.from('PROBE   ')].forEach((b, i) => m.write(0x5d + i, b));
  const tail = name === 'TBUG' ? ' /S SUPV 0' : '';
  m.write(0x80, tail.length);
  [...Buffer.from(tail)].forEach((b, i) => m.write(0x81 + i, b));
  start(base + file.readUInt16LE(29));
  const key = (n, down) => m.tec1g.applyMatrixKey(n >> 3, n & 7, down);
  if (name === 'TEA') {
    m.runUntil(() => rows(m).some(r => r.includes('RET')) || m.pc === 0x60,
      100_000_000, 'TEA editor opens');
    assert.notEqual(m.pc, 0x60, m.text());
    const opened = rows(m);
    key(1, true); key(52, true);
    m.runUntil(() => m.pc === 0x60 || m.pc === m.sym('CCPENT'), 100_000_000, 'TEA Ctrl+Q');
    key(52, false); key(1, false);
    assert.equal(m.pc, 0x60); assert.equal(m.cpu.cpu.sp, 0x5f02);
    assert.deepEqual(bytes(m, 0x100, 0x2f00), target);
    assert.equal(word(m, 6), base, 'TEA returns while remaining installed');
    call(word(m, table + 4), context);
    assert.equal(word(m, 6), rootTop, 'the coordinator can then pop it explicitly');
    report.push({ name, base, workspace: external, opened, exit: 'ordinary caller return', targetIntact: true });
  } else {
    const hint = ' TBUG Tab Fn+1 Help ';
    m.runUntil(() => rows(m)[3] === hint || m.pc === 0x60 || m.pc === m.sym('CCPENT'),
      100_000_000, 'TBUG resident entry stop');
    assert.equal(rows(m)[3], hint, rows(m).join('|'));
    m.runUntil(() => rows(m)[3] !== hint, 20_000_000, 'hint clears');
    let until = m.cycles + 200_000;
    m.runUntil(() => m.cycles >= until, 500_000, 'first stop redraw');
    const opened = rows(m);
    key(52, true); until = m.cycles + 100_000;
    m.runUntil(() => m.cycles >= until, 200_000, 'Q press'); key(52, false);
    m.runUntil(() => /Quit TBUG/.test(rows(m)[3]), 10_000_000, 'quit confirmation');
    until = m.cycles + 250_000; m.runUntil(() => m.cycles >= until, 500_000, 'key release');
    key(60, true);
    until = m.cycles + 100_000;
    m.runUntil(() => m.pc === m.sym('CCPENT') || m.pc === 0x60 || m.cycles >= until, 200_000, 'Y press');
    key(60, false);
    m.runUntil(() => m.pc === m.sym('CCPENT') || m.pc === 0x60, 100_000_000, 'confirmed TBUG quit');
    key(60, false);
    assert.equal(m.pc, m.sym('CCPENT'));
    assert.equal(word(m, 6), base, 'TBUG quit retains its allocation');
    assert.equal(word(m, 0x5f00), 0x60, 'caller return frame survives, but was not resumed');
    assert.deepEqual(bytes(m, 0x100, 0x2f00), target);
    const warmSp = m.cpu.cpu.sp;
    m.runUntil(() => m.ready(), 100_000_000, 'ordinary prompt after TBUG quit');
    m.command('UNLOAD');
    assert.equal(word(m, 6), rootTop, 'explicit OS unload then releases TBUG');
    assert.deepEqual(bytes(m, 0x100, 0x2f00), target);
    report.push({ name, base, guestGap: external, opened, exit: 'normal OS warm boot, not caller return',
      sp: warmSp, residentOnExit: true, explicitUnloadRestoredTop: rootTop, targetIntact: true });
  }
  report.at(-1).fileSha256 = createHash('sha256').update(file).digest('hex');
  writeFileSync(resolve(ROOT, 'build/supv-entry/evidence.json'), JSON.stringify(report, null, 2) + '\n');
 });
}
