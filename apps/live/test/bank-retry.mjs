// The Editor's fourth bank on a small program: a typed
// append, refused ones, a deletion and a paste that appends each line.
// A pasted append takes the paste's own bank from the window, so the
// paste runs again with each of the two refused once. Every
// run must save the same pair, and the pair must open again.
//
// node test/bank-retry.mjs
import assert from 'node:assert/strict';
import { editorPages, inEditor } from './built.mjs';
import { boot, card, files, key, mode, quit, volume, wait } from './keyboard.mjs';
import { readTbg4 } from './model/tbg4.mjs';

const UP = 3, DOWN = 4, BS = 8, ENTER = 10, ESC = 12, SPACE = 13, COLON = 30;
const E = 40, N = 49, S = 54, V = 57, Y = 60, CTRL = 1;
const screen = m => m.lcdScreen().join('|');

// The banks fetched, and a fault: the byte at the window's start is
// changed once, when bank FAULT loads for the NTH time.
function watch(m, fault, nth = 1) {
  const cpu = m.cpu.cpu, ram = m.cpu.hardware.memory, prior = m.mvWatch, log = [];
  const base = m.read(m.sym('SVCHEAD')) * 256 - (3 + editorPages) * 256;
  let bank = 0;
  m.mvWatch = pc => {
    prior?.(pc);
    if (ram[base + inEditor('HDR') + 21] !== 69) return; // LIVEED, not the Disk
    if (pc === base + inEditor('FETCH')) {
      bank = cpu.a;
      log.push(bank);
    }
    if (pc === base + inEditor('READOV') && bank === fault && --nth === 0) ram[base + 32] ^= 1;
  };
  return log;
}
const base = card(), source = volume(base, 'A');
source.write('MAZE.ASM', Buffer.from('  ORG $0100\r\n  JP ORIG\r\nORIG: RET\r\n'), { text: true });
assert.match(boot(base, mode).command('TAS MAZE.ASM', { maxCycles: 300e6 }), /MAZE.COM written/);
// Down to the end row of the listing.
const last = m => { for (let i = 0; i < 12; i++) key(m, DOWN); };
function open(clip, fault, nth) {
  const image = card(), a = volume(image, 'A');
  for (const f of files) a.write(f, source.read(f));
  if (clip) a.write('LIVE.CLP', Buffer.from(clip.join('\r\n') + '\r\n\x1a'));
  const m = boot(image, mode), log = watch(m, fault, nth);
  m.type('LIVE MAZE\r');
  wait(m, /JP ORIG.*DEBUG/);
  key(m, E);
  wait(m, /JP ORIG.*EDIT/);
  last(m);
  wait(m, / RET.*~/);
  log.length = 0;
  return { m, a, log };
}
function type(m, text) {
  for (const c of text) {
    if (c === ':') key(m, COLON, 0);
    else key(m, c === ' ' ? SPACE : 36 + c.charCodeAt(0) - 65);
  }
}
// Until the screen holds still, a bank's load and the listing included.
function settle(m) {
  for (let last, still = 0; still < 4;) {
    const stop = m.cycles + 1e6, now = screen(m);
    while (m.cycles < stop) m.step();
    still = now === last ? still + 1 : 0;
    last = now;
  }
}
const taken = log => log.splice(0).join(',');
function save(m, a) {
  key(m, ESC);
  wait(m, /DEBUG/);
  key(m, S);
  wait(m, /Project saved|Save failed/);
  assert.match(screen(m), /Project saved/);
  quit(m);
  return files.map(f => Buffer.from(a.read(f)));
}

const lines = ['ONE: NOP', 'TWO: NOP', 'THREE: INC A'];
{
  const { m, a, log } = open();
  key(m, ENTER);
  type(m, 'NAP');
  key(m, UP);
  wait(m, /Error/);
  assert.equal(taken(log), '1,3', 'a refused append loads no more than before');
  for (let i = 0; i < 3; i++) key(m, BS);
  type(m, lines[0]);
  key(m, UP);
  wait(m, /End run|0104~ONE:/);
  if (/End run/.test(screen(m))) key(m, Y);
  wait(m, /0104~ONE:/);   // the label has a row of its own
  settle(m);
  assert.equal(taken(log), '1,4,3', 'an append');
  key(m, Y, CTRL);
  settle(m);                    // the label's row goes
  assert.doesNotMatch(screen(m), /ONE:|not supported|Error/);
  assert.equal(taken(log), '4,3', 'a deletion');
  const pair = save(m, a);
  assert.deepEqual([...pair[0].subarray(0, 5)], [0xc3, 3, 1, 0xc9, 0]);
  assert.deepEqual(readTbg4(pair[1]).labels.map(l => l.address), [259]);
  console.log('Typed append, refused append and deletion');
}

// One paste with nothing refused, then each bank refused in turn.
let want;
for (const [fault, nth] of [[], [4, 1], [1, 4]]) {
  const { m, a, log } = open(lines, fault, nth);
  key(m, V, CTRL);
  // Y ends the run once, and N tries a refused bank again once.
  const asked = { run: 0, retry: 0 };
  for (;;) {
    wait(m, /End run|N Retry|0106.THREE:|not supported|Error/);
    const was = screen(m);       // a question stays there until it is redrawn
    if (/End run/.test(was)) asked.run++, key(m, Y);
    else if (/N Retry/.test(was)) asked.retry++, key(m, N);
    else break;
    m.runUntilChecked(() => screen(m) !== was, 400e6, 'the answer');
    settle(m);
  }
  assert.deepEqual(asked, { run: 1, retry: fault ? 1 : 0 });
  m.runUntil(() => m.pc === 0xbf40 && m.cpu.cpu.c === 6, 400e6, 'keys');
  assert.doesNotMatch(screen(m), /not supported|Error/);
  const swaps = taken(log);
  if (!fault) assert.equal(swaps, '1,4,1,4,1,4,1,3', 'a paste of three lines');
  last(m);
  wait(m, /THREE:.*INC A/);
  const pair = save(m, a);
  want ??= pair;
  assert.deepEqual(pair, want, 'the same pair after a refused bank ' + fault);
  assert.deepEqual([...pair[0].subarray(0, 7)], [0xc3, 3, 1, 0xc9, 0, 0, 0x3c]);
  assert.deepEqual(readTbg4(pair[1]).labels.map(l => l.address), [259, 260, 261, 262]);
  console.log('Paste', fault ? `with bank ${fault} refused at its load ${nth}` : 'with every bank loaded', swaps);
}
{
  const image = card();
  files.forEach((f, i) => volume(image, 'A').write(f, want[i]));
  const m = boot(image, mode);
  m.type('LIVE MAZE\r');
  wait(m, /JP ORIG.*DEBUG/);
  key(m, E);
  wait(m, /JP ORIG.*EDIT/);
  last(m);
  wait(m, /THREE:.*INC A/);
  assert.deepEqual(m.violations, []);
  console.log('Pasted rows survived a cold reopen');
}
