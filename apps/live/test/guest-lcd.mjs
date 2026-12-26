// A program's own LCD must survive a LIVE session. GUEST draws four
// rows through TN_LCD, including a mark in the last cell, and LIVE
// then opens MAZE, which draws four other rows when it runs. Every
// TN_LSAV snapshot and restore must hold exactly the rows the last
// program drew, and the panel must show them after each restore and
// after Quit. Snapshots and restores alternate, so nothing restores
// twice or leaves a snapshot behind, and nothing but the program
// writes the panel while no snapshot is held. Six sessions run on
// fresh cards: a disk read that fails as the Debugger starts, an
// open for the Editor, a full session through Edit, a draft Esc, a
// step, a breakpoint, a save and a run, a reopen after a reset
// without Quit, an open of a name with no project and an open that
// Disk refuses. The Debugger's entry note must
// appear on row 3 at every Debugger entry and in no other phase.
import assert from 'node:assert/strict';
import { inDebug } from './built.mjs';
import { boot, card, key, mode, volume, wait } from './keyboard.mjs';

// Enough lines that the cache misses while drain moves them. The rows are
// written by instructions, and the loop ends in jp, since LIVE
// inserts a line only where no line is data or a relative jump.
const pad = Array(300).fill('  nop');
const lines = (rows) => ['  ORG $0100', '  ld hl,$5000', '  call FILL', '  ld b,0', 'NEXT:', '  push bc',
  '  push hl', '  ld c,2', '  call $BF40', '  pop hl', '  ld de,20', '  add hl,de', '  pop bc',
  '  inc b', '  ld a,b', '  cp 4', '  jp nz,NEXT', '  ret', 'FILL:', '  push hl',
  ...[...rows.join('')].flatMap(c => ['  ld (hl),' + c.charCodeAt(0), '  inc hl']),
  '  pop hl', '  ret', ...pad, ''].join('\r\n');
const shell = ['Shell row zero  0123', 'Shell row one   4567', 'Shell row two   89AB',
  'Shell row three    #'];
const moved = ['Maze row zero   0123', 'Maze row one    4567', 'Maze row two    89AB',
  'Maze row three  CDEF'];

// Phases that enter the Debugger and draw its entry note.
const entries = new Set(['failed open', 'open', 'debug', 'save', 'reopen']);
let fresh, phase, notes, faultArmed, faulted, routed, held, events, heldAt;

// Leaving a phase: its snapshots less its restores must equal the
// change in the held state, and LIVE holds a snapshot whenever it
// shows its own rows.
function enter(next) {
  const list = events[phase] ?? [];
  const n = list.filter(e => e.startsWith('snapshot')).length - list.filter(e => e.startsWith('restore')).length;
  assert.equal(n, Number(held) - Number(heldAt[phase] ?? held), phase + ' snapshots and restores balance');
  assert.equal(held, phase !== 'shell' && next !== 'shell', phase + ' leaves the panel ' + (held ? 'held' : 'free'));
  phase = next;
  heldAt[phase] = held;
}

// A fresh card, or a reset on IMAGE, where GUEST has just drawn its
// rows.
function start({ fail = false, editFirst = false, image } = {}) {
  if (!image && fresh) image = Uint8Array.from(fresh);
  else if (!image) {
    image = card();
    const a = volume(image, 'A');
    a.write('GUEST.ASM', Buffer.from(lines(shell)), { text: true });
    a.write('ROOT.ASM', Buffer.from(lines(moved)), { text: true });
    const tas = boot(image, mode);
    for (const f of ['GUEST', 'ROOT']) {
      assert.match(tas.command('TAS ' + f + '.ASM', { maxCycles: 150e6 }), /COM written/);
    }
    // LIVE inserts a line in the pair of a root under another name.
    for (const x of ['.COM', '.TBG']) a.write('MAZE' + x, Buffer.from(a.read('ROOT' + x)));
    fresh = Uint8Array.from(image);
  }
  const m = boot(image, mode);
  const panel = () => String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(0, 80));
  const cpu = m.cpu.cpu, step = m.step.bind(m);
  const word = at => m.read(at) + 256 * m.read(at + 1);
  const text = (at, n) => String.fromCharCode(...Array.from({ length: n }, (_, i) => m.read(at + i)));
  const guest = [...Array(4)].map(() => ' '.repeat(20));
  let want;
  const seen = {}, ticks = {}, early = {};
  const deletes = {};
  const state = { loading: false, noted: false };
  let pending, read, header;
  notes = {};
  faulted = false;
  faultArmed = false;
  routed = false;
  held = false;
  events = {};
  heldAt = {};
  const count = (map, n = 1) => { map[phase] = (map[phase] ?? 0) + n; };
  // The Debugger snapshots into its own GuestLcd. Disk lends the
  // panel through offset 136 of the context page.
  const owner = (at) => at === ((m.read(m.sym('SVCHEAD')) * 256 + inDebug('GUESTLCD')) & 65535)
    ? 'debugger' : (at & 255) === 136 ? 'disk' : 'other';
  // A panel write from above the program area needs a snapshot.
  const panelWrite = (what) => {
    if (word(cpu.sp) >= 0x1000) assert(held, phase + ': ' + what + ' with no snapshot held');
  };
  m.step = () => {
    const pc = m.pc;
    if (pending && pc === pending.ret && cpu.sp === pending.sp) {
      const { b, at, who } = pending;
      pending = undefined;
      if (!(cpu.f & 1)) {
        assert.equal(text(at, 80), want, phase + (b ? ' restore buffer' : ' snapshot'));
        if (b) assert.equal(panel(), want, phase + ' panel after restore');
        assert.equal(held, Boolean(b), phase + (b ? ' restore with no snapshot held' : ' snapshot while held'));
        held = !b;
        (seen[phase] ??= []).push(b ? 'restore' : 'snapshot');
        (events[phase] ??= []).push((b ? 'restore ' : 'snapshot ') + who);
      }
    } else if (read && pc === read.ret && cpu.sp === read.sp) {
      read = undefined;
      cpu.a = 1;
      faulted = true;
    } else if (faultArmed && !faulted && !read && pc === 5 && (cpu.c === 20 || cpu.c === 33)) {
      read = { ret: word(cpu.sp), sp: cpu.sp + 2 };
    } else if (pc === 0xbf40 && cpu.c === 2) {
      const at = cpu.h * 256 + cpu.l;
      if (word(cpu.sp) < 0x1000) {
        // A program's own row: the rows it leaves are the guest's.
        guest[cpu.b] = text(at, 20);
        want = guest.join('');
      } else {
        panelWrite('TN_LCD');
        if (text(at, 15) === 'Loading project') {
          state.loading = true;
        } else if (text(at, 14) === 'Entering debug') {
          assert.equal(cpu.b, 3, 'the entry note on row 3');
          assert(entries.has(phase), 'no entry note in ' + phase);
          count(notes);
          state.noted = true;
          if (fail) faultArmed = true;
        }
      }
    } else if (pc === 5 && cpu.c === 19) {
      // Disk deletes a working file before its row is up.
      count(deletes);
      if (!state.loading) count(early);
    } else if (pc === 0xbf40 && (cpu.c === 22 || cpu.c === 24)) {
      panelWrite(cpu.c === 22 ? 'TN_LCMD' : 'TN_LBYTE');
    }
    if (pc === 0xbf40 && cpu.c === 22 && cpu.b === 0xe7) {
      // A spinner tick. spinLine's next bytes are POP HL, RET C.
      // Ticks before a phase's entry note are the Editor's.
      const ret = word(cpu.sp);
      if (m.read(ret) !== 0xe1 || m.read(ret + 1) !== 0xd8) {
        const k = notes[phase] ? phase : phase + ' before note';
        ticks[k] = (ticks[k] ?? 0) + 1;
        if (!state.noted) ticks['before any note'] = (ticks['before any note'] ?? 0) + 1;
      }
    } else if (pc === 0xbf40 && cpu.c === 27) {
      const at = cpu.h * 256 + cpu.l;
      pending = { b: cpu.b, at, who: owner(at), ret: word(cpu.sp), sp: cpu.sp + 2 };
      if (pending.b) assert.equal(text(pending.at, 80), want, phase + ' restore source');
    }
    if (editFirst && !routed) {
      // A header with pending faults sends the image to the Editor.
      const base = m.read(m.sym('SVCHEAD')) * 256;
      const at = (k) => (base + inDebug(k)) & 65535;
      if (header && pc === header.ret && cpu.sp === header.sp) {
        m.write(at('HEADBUF') + 22, 1);
        routed = true;
      } else if (!header && pc === at('HEADER') && m.read(pc) === 0x11) {
        header = { ret: word(cpu.sp), sp: cpu.sp + 2 };
      }
    }
    return step();
  };
  phase = 'shell';
  m.command('GUEST', { maxCycles: 50e6 });
  assert.equal(panel(), shell.join(''), 'GUEST drew its rows');
  return { m, image, seen, ticks, early, deletes, state, panel, step };
}

function finish(m, step, panel, what) {
  m.runUntil(() => m.ready(), 300e6, phase);
  assert.deepEqual(m.violations, []);
  m.step = step;
  assert.equal(panel(), what.join(''), 'the program rows after Quit');
  enter('shell');
}

function quit(m) {
  key(m, 52);
  wait(m, /Quit LIVE\? Y/);
  key(m, 60);
}

// The events of one owner in phase P. diskBusy lends the panel to
// Disk, which borrows it at the start of an open and keeps it
// through diskBusy.
const owned = (p, who) => (events[p] ?? []).filter(e => e.endsWith(' ' + who));
const lent = ['snapshot disk', 'restore disk'];

// A read that fails as the Debugger starts, after its note.
{
  const { m, seen, panel, step } = start({ fail: true });
  enter('failed open');
  m.type('LIVE MAZE\r');
  m.runUntil(() => m.ready() || /Retry/.test(m.lcdScreen().join('|')), 1500e6, phase);
  if (!m.ready()) {
    console.log('failed open', JSON.stringify(m.lcdScreen()));
    key(m, 12);
  }
  finish(m, step, panel, shell);
  assert(faulted, 'a read failed as the Debugger started');
  assert(seen['failed open']?.includes('snapshot') && seen['failed open'].includes('restore'));
  assert.deepEqual(owned('failed open', 'disk'), lent, 'failed open lends the panel once');
  console.log('failed open', JSON.stringify(events), 'notes', JSON.stringify(notes),
    m.text().split('\n').at(-2));
}

// An open with pending faults loads the image for the Editor without
// a Debugger snapshot.
{
  const { m, seen, ticks, panel, step } = start({ editFirst: true });
  enter('edit first');
  m.type('LIVE MAZE\r');
  wait(m, /EDIT/);
  assert(routed, 'pending faults');
  enter('debug');
  key(m, 12);
  wait(m, /DEBUG/);
  enter('quit');
  quit(m);
  finish(m, step, panel, shell);
  assert(!notes['edit first'], 'no entry note on the way to the Editor');
  assert.deepEqual(owned('edit first', 'debugger'), [], 'no Debugger snapshot on the way to the Editor');
  assert.deepEqual(owned('edit first', 'disk'), lent, 'Disk lends the panel once');
  assert(!ticks['before any note'], 'no tick before the entry note');
  assert(notes.debug > 0, 'entry note from the Editor');
  console.log('edit first', JSON.stringify(events), 'notes', JSON.stringify(notes), 'ticks',
    JSON.stringify(ticks));
}

// The full session.
{
  const { m, seen, ticks, panel, step } = start();
  const go = (name, code, mod, pattern) => {
    enter(name);
    key(m, code, mod);
    if (pattern) wait(m, pattern);
  };
  enter('open');
  m.type('LIVE MAZE\r');
  wait(m, /DEBUG/);
  go('edit', 40, undefined, /EDIT/);
  go('draft', 10, 1);
  for (const k of [49, 50, 51, 10]) key(m, k); // NOP above the first line.
  wait(m, /End run/);
  key(m, 60);
  wait(m, /NOP/);
  go('debug', 12, undefined, /DEBUG/);
  go('step', 27, 2, /0101>LD HL/);
  enter('select');
  for (let i = 0; i < 15; i++) key(m, 4);
  assert.match(m.lcdScreen()[3], /011D>RET/);
  go('set', 13, undefined, /SET/);
  go('break', 24, 2, />RET/);
  go('save', 54, undefined, /Project saved/);
  go('run', 24, 2, /Program ended/);
  enter('quit');
  quit(m);
  finish(m, step, panel, moved);
  console.log(JSON.stringify(events), 'notes', JSON.stringify(notes), 'ticks', JSON.stringify(ticks));
  for (const p of ['open', 'edit', 'debug', 'step', 'break', 'save', 'run']) {
    assert(seen[p]?.includes('snapshot'), p + ' snapshot');
  }
  for (const p of ['edit', 'debug', 'step', 'break', 'save', 'run', 'quit']) {
    assert(seen[p]?.includes('restore'), p + ' restore');
  }
  assert.deepEqual(owned('open', 'disk'), lent, 'open lends the panel once');
  for (const p of ['open', 'debug', 'save']) assert(notes[p] > 0, p + ' entry note');
}

// A reset without Quit leaves the working files for the next open.
{
  const first = start();
  enter('open');
  first.m.type('LIVE MAZE\r');
  wait(first.m, /DEBUG/);
  const { m, seen, early, deletes, state, panel, step } = start({ image: first.image });
  enter('reopen');
  m.type('LIVE MAZE\r');
  wait(m, /DEBUG/);
  enter('quit');
  quit(m);
  finish(m, step, panel, shell);
  console.log('reopen', JSON.stringify(events), 'notes', JSON.stringify(notes), 'deletes',
    JSON.stringify(deletes), 'early', JSON.stringify(early));
  assert(seen.reopen?.includes('snapshot') && seen.reopen.includes('restore'));
  assert(deletes.reopen > 0, 'the reopen deletes working files');
  assert.deepEqual(owned('reopen', 'disk'), lent, 'reopen lends the panel once');
  assert.equal(notes.reopen, 1, 'one entry note on reopen');
  assert(state.loading, 'Loading project... drawn');
  assert(!early.reopen, 'Loading project... before the first delete');
}

// A name with no project goes to Create, and a declined Create
// returns the panel.
{
  const { m, panel, step } = start();
  enter('open new');
  m.type('LIVE ZORK\r');
  wait(m, /Create project/);
  key(m, 49);
  finish(m, step, panel, shell);
  assert.deepEqual(owned('open new', 'disk'), lent, 'open new lends the panel once');
  assert.deepEqual(owned('open new', 'debugger'), [], 'no Debugger entry for a new name');
  console.log('open new', JSON.stringify(events), m.text().split('\n').at(-2));
}

// A reserved type under the stem makes Disk refuse the open.
{
  const image = Uint8Array.from(fresh);
  volume(image, 'A').write('MAZE.SYM', Buffer.from('refused\r\n'), { text: true });
  const { m, panel, step } = start({ image });
  enter('refused');
  m.type('LIVE MAZE\r');
  finish(m, step, panel, shell);
  assert.match(m.text(), /LIVE failed/, 'the refused open reports failure');
  assert.deepEqual(owned('refused', 'disk'), lent, 'a refused open lends the panel once');
  assert.deepEqual(owned('refused', 'debugger'), [], 'no Debugger entry for a refused open');
  console.log('refused', JSON.stringify(events), m.text().split('\n').at(-2));
}
console.log('guest LCD kept through every session');
