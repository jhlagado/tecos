import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { boot, volume, GLCD_SYMBOLS, ROOT, SHELL_SVC } from './lib/fixtures.mjs';
import { shell, colours } from '../tools/supervisor.mjs';

const card = () => new Uint8Array(readFileSync(new URL('../build/supv/live.img', import.meta.url)));
const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const s = shell.symbols, t = colours.RED.symbols;
// makeSvc reports offsets relative to the assembly origin, even for EQU.
const base = s.LIVEBASE + 256, end = s.LIVEEND + 256, low = s.STACKLOW + 256;
const target = Buffer.from(Array.from({ length: base - 256 }, (_, i) => (i ^ (i >> 8)) & 255));

function session(image, names, { fail = false, refuse = false } = {}) {
  const m = boot(image), root = word(m, 6), child = root - 256;
  const step = m.step.bind(m);
  let saved, pc, active = false, depth = 0, privateDepth = 0, removed = 0, entered = 0;
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (m.pc === root + s.LIVERUN) {
      active = true;
      assert.equal(sp, end);
      // Overwrite even the old overlay and prompt stack after the last jump.
      target.forEach((value, i) => m.write(256 + i, value));
    }
    if (active) {
      if (sp >= base && sp < end) depth = Math.max(depth, end - sp);
      if (sp >= child && sp < child + t.STACKTOP) privateDepth = Math.max(privateDepth, child + t.STACKTOP - sp);
      if (m.pc === root + s.SUPLOAD) assert.equal(word(m, 6), root);
      if (m.pc === child + t.ENTRY) {
        assert.equal(word(m, 6), child);
        assert.equal(removed, entered++);
        saved = sp;
        pc = word(m, sp);
        assert.ok(pc >= root && pc < root + shell.image);
      }
      if (m.pc === pc) {
        assert.equal(sp, saved + 2);
        assert.equal(word(m, 6), child);
        pc = undefined;
      }
      if (m.pc === child + t.REMOVE) {
        assert.equal(pc, undefined);
        assert.ok(sp >= low && sp < end);
        removed++;
        if (refuse) m.write(m.pc, 0x37); // SCF
      }
      if (m.pc === root + s.SUPRUN && sp !== end - 2) assert.fail('session stack');
      if (m.pc === root + s.LIVEBACK) {
        assert.equal(sp, end);
        assert.deepEqual(target.map((_, i) => m.read(256 + i)), target);
        active = false;
      }
    }
    return step();
  };
  m.type('LIVE DEMO.ENV &ECHO resumed\r');
  for (const [i, name] of names.entries()) {
    m.runUntil(() => m.waitingForInput() && (m.ready() ||
      (entered === i + 1 && m.text().endsWith('Q quit '))), 30_000_000, 'managed input');
    assert.ok(m.text().endsWith(name.padEnd(8) + (i + 1) % 10 + ' N next  Q quit '), m.text());
    m.type(i + 1 === names.length && !fail ? 'q' : 'n');
  }
  m.runUntil(() => m.ready(), 30_000_000, 'SHELL prompt');
  assert.equal(active, false);
  assert.equal(entered, names.length);
  assert.equal(removed, names.length);
  assert.equal(word(m, 6), refuse ? child : root);
  assert.equal(m.text().includes('LIVE failed'), fail, m.text());
  assert.equal(m.text().includes('\r\nresumed'), !fail, m.text());
  assert.ok(depth > 0 && depth < end - low && privateDepth > 0 && privateDepth < 64);
  assert.deepEqual(m.violations, []);
  console.log({ root, child, depth, privateDepth, names });
  return m;
}

test('six-page SHELL replaces one child at a time and resumes the pending line', () => {
  assert.equal(shell.image + Buffer.from(shell.file).readUInt16LE(8), 6 * 256);
  assert.equal(base, 0x7900);
  assert.equal(end, 0x7a00);
  assert.equal(end - low, 99);
  session(card(), ['RED', 'BLUE', 'GREEN', 'RED']);
});

test('editing only DEMO.ENV changes the first tool, successor, repeat and wrap', () => {
  const image = card(), disk = volume(image, 'A');
  disk.write('DEMO.ENV', Buffer.from('green\tred\nblue RED'), { text: true });
  for (const name of ['RED', 'BLUE', 'GREEN', 'SHELL']) {
    assert.deepEqual(disk.read(name + '.SVC'), volume(card(), 'A').read(name + '.SVC'));
  }
  session(image, ['GREEN', 'RED', 'BLUE', 'RED', 'GREEN']);
});

test('eight slots fit, including a name ending at the last record byte', () => {
  const image = card();
  volume(image, 'A').write('DEMO.ENV', Buffer.from('RED BLUE GREEN RED BLUE GREEN RED BLUE'.padStart(128)));
  session(image, ['RED', 'BLUE', 'GREEN', 'RED', 'BLUE', 'GREEN', 'RED', 'BLUE', 'RED']);
});

test('invalid routes fail before entry and the next LIVE reads a fresh file', () => {
  const image = card(), disk = volume(image, 'A');
  const bad = ['', ' ', 'RED *', 'RED ABCDEFGHI', 'RED '.repeat(9), 'RED'.padEnd(129)];
  bad.forEach((body, i) => disk.write('BAD' + i + '.ENV', Buffer.from(body)));
  const m = boot(image), root = word(m, 6);
  for (const i of [...bad.keys(), bad.length]) {
    assert.match(m.command('LIVE BAD' + i + '.ENV', { maxCycles: 20_000_000 }), /LIVE failed/);
    assert.equal(word(m, 6), root);
  }
  m.type('LIVE DEMO.ENV\r');
  m.expect(/RED +1 N next  Q quit $/);
  m.type('q');
  m.runUntil(() => m.ready(), 30_000_000, 'quit');
  assert.equal(word(m, 6), root);
  assert.match(m.command('TYPE DEMO.ENV'), /RED BLUE GREEN/);
  assert.deepEqual(m.violations, []);
});

test('missing successor stops after removal', () => {
  const image = card();
  volume(image, 'A').erase('BLUE.SVC');
  session(image, ['RED'], { fail: true });
});

test('refused removal retains the child and stops the chain', () => {
  session(card(), ['RED'], { fail: true, refuse: true });
});

for (const display of ['glcd', 'vdp']) test('SHELL keeps earlier services through a ' + display + ' session', () => {
  const image = card();
  const startup = Buffer.from(volume(image, 'A').read('STARTUP.CMD', { text: true })).toString();
  assert.deepEqual(startup.trim().split(/\r?\n/), ['SHELL.SVC', 'VDP.SVC', 'GLCD.SVC']);
  const vdp = display === 'vdp';
  if (vdp) {
    // Add an ordinary resident after both display lines.
    const disk = volume(image, 'A');
    disk.write('ONE.SVC', readFileSync(new URL('../build/supv/ONE.SVC', import.meta.url)));
    disk.write('STARTUP.CMD', Buffer.from(startup.trim() + '\nONE.SVC\n'), { text: true });
  }
  const m = boot(image, { matrix: true, glcd: true, tms: vdp });
  const root = word(m, 6), child = root - 256, shellBase = root + 4 * 256;
  const driver = vdp ? root + 256 : root;
  const check = () => {
    assert.equal(m.consoleDisplay(), display);
    if (vdp) {
      assert.equal(m.read(root + 8), driver >> 8);
      assert.equal(m.read(m.sym('VDVEC') + 1), driver >> 8);
    } else assert.equal(word(m, m.sym('GLVEC')), driver + GLCD_SYMBOLS.VTAB);
    assert.equal(m.read(driver + 8), shellBase >> 8);
    assert.equal(m.read(shellBase + 8), 0);
  };
  check();
  m.type('LIVE DEMO.ENV\r');
  for (const [i, name] of ['RED', 'BLUE', 'GREEN'].entries()) {
    m.expect(new RegExp(name + ' +' + (i + 1) + ' N next  Q quit $'));
    check();
    assert.equal(word(m, 6), child);
    assert.equal(m.read(child + 8), root >> 8);
    m.type(i === 2 ? 'Q' : 'N');
  }
  m.runUntil(() => m.ready(), 80_000_000, display + ' prompt');
  check();
  assert.equal(word(m, 6), root);
  assert.match(m.command('SERVICES'), vdp ? /ONE 1\r\nVDP 3\r\nSHELL 6/ : /GLCD 4\r\nSHELL 6/);
  assert.deepEqual(m.violations, []);
});

test('distribution TAS builds the ordinary SHELL and LIVE remains opt-in', async () => {
  const { assembleShell } = await import('../tools/lib/tas-distribution.mjs');
  const { tasAssembler } = await import('../tools/lib/tas-rom.mjs');
  const { makeSvc } = await import('../tools/lib/svc.mjs');
  const shipped = Buffer.from(await assembleShell(ROOT, await tasAssembler()));
  assert.deepEqual(shipped, Buffer.from(SHELL_SVC));
  assert.equal(shipped.includes('LIVE\0'), false);
  assert.ok(Buffer.from(shell.file).includes('LIVE\0'));
  assert.equal(base, 0x7900);
  const dev = await makeSvc(ROOT + '/services/shell.asm', {
    work: ROOT + '/build/supv', defs: { V_LIVE: 0, V_DEV: 1 },
  });
  assert.equal(dev.symbols.LIVEBASE + 256, 0x6000);
  assert.ok(Buffer.from(dev.file).includes('LIVE\0'));
});
