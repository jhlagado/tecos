// LIVE HELLO on the Tecos starter card with the services of this build,
// on each display, some without SHELL.COM and some with MON3.SVC
// resident. Each opens, goes to Edit and back, and quits with the card's
// console, page zero and TPA as they were. Tecos loads no service below
// 7A00h, so with MON3.SVC and a display's service resident there is no
// room for the Debugger's image, and LIVE must fail back to the prompt.
// Disk has run by then, so its private working files may stay behind. The
// next open on that card must work and clear them.
// TECOS_ROOT is a checkout with dist/starter.img.
//
// node test/consoles.mjs
import assert from 'node:assert/strict';
import { readFileSync as read } from 'node:fs';
import { join } from 'node:path';
import { debugPages, install } from './built.mjs';

const { TECOS_ROOT } = process.env;
const { boot, volume } = await import(join(TECOS_ROOT, 'test/lib/fixtures.mjs'));
const card = read(join(TECOS_ROOT, 'dist/starter.img'));
// The Debugger's image pages lie below LIVE.SVC's three.
const FLOOR = 0x7a, IMAGE = debugPages, SUPERVISOR = 3;
const E = 40, ESC = 12, Q = 52, Y = 60;
// One LIVE HELLO on IMAGE, as far as Edit where there is room. Returns
// the TPA's top.
function session(image, display, mon3) {
  const m = boot(image, { matrix: true, display, tms: display === 'vdp' });
  const screen = () => m.lcdScreen().join('|'), top = () => m.read(6) + 256 * m.read(7);
  const vectors = () => Array.from({ length: 48 }, (_, i) => m.read(8 + i));
  if (mon3) {
    const bare = top();
    m.command('MON3.SVC');
    assert(top() < bare, 'MON3.SVC resident');
  }
  const before = top(), page = vectors();
  assert.equal(m.consoleDisplay(), display);
  const wait = re => {
    m.runUntilChecked(() => m.ready() || re.test(screen()), 400e6, String(re));
    assert.match(screen(), re, m.text().slice(-90));
    for (const end = m.cycles + 350000; m.cycles < end;) m.step();
  };
  const key = k => {
    for (const down of [true, false]) {
      m.tec1g.applyMatrixKey(k >> 3, k & 7, down);
      for (const end = m.cycles + (down ? 150000 : 800000); m.cycles < end;) assert(!m.step().halted);
    }
  };
  const opens = (before >> 8) - SUPERVISOR - IMAGE >= FLOOR;
  const from = m.text().length;
  m.type('LIVE HELLO\r');
  m.runUntil(() => !m.ready(), 5e6, 'LIVE starts');
  if (opens) {
    wait(/0100>LD A,41.*DEBUG/);
    assert(top() < before);
    key(E);
    wait(/0100~LD A,41.*EDIT  Esc to exit/);
    key(ESC);
    wait(/DEBUG/);
    key(Q);
    wait(/Quit LIVE/);
    key(Y);
  }
  m.runUntil(() => m.ready(), 400e6, 'prompt');
  assert.equal(/LIVE failed/.test(m.text().slice(from)), !opens, m.text().slice(from));
  assert.equal(top(), before);
  assert.equal(m.consoleDisplay(), display);
  assert.deepEqual(vectors(), page);
  assert.deepEqual(m.violations, []);
  return before;
}

let failed = 0;
for (const [display, shell, mon3] of [
  ['lcd', true, false], ['vdp', true, false], ['glcd', true, false], ['vdp', false, true], ['lcd', true, true],
]) {
  const name = `${display} ${shell ? 'with' : 'without'} SHELL.COM${mon3 ? ', MON3.SVC resident' : ''}`;
  try {
    const image = Uint8Array.from(card), a = volume(image, 'A');
    install(a);
    if (!shell) a.erase('SHELL.COM');
    const list = () => a.list().map(f => f.name).sort(), files = list();
    const top = session(image, display, mon3);
    const opens = (top >> 8) - SUPERVISOR - IMAGE >= FLOOR, left = list().filter(f => !files.includes(f));
    assert.deepEqual(list().filter(f => !left.includes(f)), files, 'files');
    assert.deepEqual(left, []);
    console.log('pass', name, opens ? 'opens' : 'refused', 'TPA top', top.toString(16));
  } catch (error) {
    failed++;
    console.log('FAIL', name + ':', String(error.message).replace(/\s+/g, ' ').slice(0, 200));
  }
}
assert.equal(failed, 0, failed + ' failed');
console.log('PASS consoles');
