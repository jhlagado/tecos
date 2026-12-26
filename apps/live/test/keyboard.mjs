// LIVE on a copy of the Tecos starter card with the VDP and the matrix
// keyboard, for the checks that press keys and read the LCD.
import assert from 'node:assert/strict';
import { readFileSync as read } from 'node:fs';
import { join } from 'node:path';
import { install } from './built.mjs';
import { watchBanks } from './watch-banks.mjs';

const { TECOS_ROOT, TAS_ROOT } = process.env;
const { volume, withDisplay, ...fixtures } = await import(join(TECOS_ROOT, 'test/lib/fixtures.mjs'));
export { volume };
export const boot = (...a) => watchBanks(fixtures.boot(...a));
export const mode = { matrix: true, tms: true, display: 'vdp' };
export const files = ['MAZE.COM', 'MAZE.TBG'];

export function card() {
  const image = withDisplay(new Uint8Array(read(join(TECOS_ROOT, 'dist/starter.img'))), mode), a = volume(image, 'A');
  a.write('TAS.COM', read(join(TAS_ROOT, 'dist/TAS.COM')));
  install(a);
  return image;
}

/** Press CODE, with MODIFIER held, and wait. */
export function key(m, code, modifier) {
  const down = (k, value) => m.tec1g.applyMatrixKey(k >> 3, k & 7, value);
  const run = n => { for (const end = m.cycles + n; m.cycles < end;) assert(!m.step().halted); };
  if (modifier !== undefined) down(modifier, true);
  down(code, true);
  run(150000);
  down(code, false);
  if (modifier !== undefined) down(modifier, false);
  run(800000);
}

export function wait(m, pattern) {
  const rows = () => m.lcdScreen().join('|');
  try {
    // ready() is slow, and false while no line is being read.
    m.runUntil(() => m.lineBuf >= 0 && m.ready() || m.pc === 0xbf40 && m.cpu.cpu.c === 6 && pattern.test(rows()), 1500e6, String(pattern));
  } catch (error) {
    console.error('Last LCD', rows());
    throw error;
  }
  assert.match(rows(), pattern, m.text().slice(-90) + rows());
}

export function quit(m) {
  const start = m.text().length;
  key(m, 52);
  wait(m, /Quit LIVE/);
  key(m, 60);
  m.runUntil(() => m.ready(), 150e6, 'quit');
  assert.doesNotMatch(m.text().slice(start), /LIVE failed/);
  assert.deepEqual(m.violations, []);
}
