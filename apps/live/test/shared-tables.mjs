// The tables the Editor and the Debugger share, and their copy on the
// card. projects.mjs follows them in every case, and runs these:
//
//   tables NAME   events between two visits of the Editor, in one session
//   guest POKE    the program changes one byte of the tables or of their
//                 mark, also with the copy damaged, and is restarted after
//                 it had disk errors returned
//   find FINDRUN  Find and then a run in one visit of the Debugger, also
//                 with the tables damaged after the Find
//   stale STALE   the Editor cannot write the copy, then the files are in
//                 doubt and Save follows
//   flip NAME     a bit of Disk's copy differs when the Debugger first
//                 reads it
//   power NAME    cut the power after a block in three of those taken while a
//                 copy is written, then start LIVE over the old memory
//
// Whenever the Editor waits for a key after an entry its tables must say
// what the rows and names on the card say. The model here reads X02 to
// X04 itself and shares no code with LIVE.
import assert from 'node:assert/strict';
import { inDebug } from './built.mjs';
import { dropLines } from './held-card.mjs';

export const SIZE = 4080;
const CAP = 1536;

/** The tables that X01 to X04 stand for. FILE names one of the set. */
export function truth(disk, file) {
  const [head, rows, dir, names] = [1, 2, 3, 4].map(n => Buffer.from(disk.read(file(n))));
  const values = new Map(), marks = [], defs = [];
  for (let slot = 0; slot * 16 < names.length && slot < head.readUInt16LE(14); slot++) {
    const at = slot * 16, kind = names[at + 8];
    if (kind) values.set(slot, [kind === 1 ? 3 : 1 + names[at + 9], names.readUInt16LE(at + 10)]);
  }
  const count = dir.readUInt16LE(0), refs = dir.readUInt16LE(2);
  let at = 16, offset = 0, ref = 0;
  for (let row = 0; row <= count; row++) {
    if (row % 128 === 0) {
      marks.push([row, offset, ref]);
      if (row < count) at = dir.readUIntLE(128 + row / 128 * 3, 3);
    }
    if (row === count) break;
    const tag = rows[at];
    let n;
    // Definitions in the order of their rows, at the row's address.
    if (tag === 255 ? rows[at + 3] : tag & 64) {
      const slot = rows.readUInt16LE(at + (tag === 255 ? 4 : 1));
      if (slot < 0xdb00) defs.push([slot, 256 + offset]);
    }
    if (tag === 255) {
      offset += rows[at + 1];
      n = rows[at + 2] & 15;
      at += rows[at + 3] ? 6 : 4;
    } else if (tag === 7) {
      // One inserted byte.
      offset++;
      n = 0;
      at++;
    } else {
      offset += tag & 7;
      n = tag >> 3 & 1;
      at += tag & 64 ? 3 : 1;
    }
    ref += n;
    for (; n; n--) at += rows[at] === 255 ? 9 : 3;
  }
  assert.deepEqual([offset, count, refs], [head.readUInt16LE(6), head.readUInt16LE(10), head.readUInt16LE(12)], 'rows, bytes and references');
  assert.equal(ref, refs, 'references of the rows');
  const labels = defs.filter(([slot]) => values.get(slot)[0] === 3);
  for (const [slot, address] of labels) assert.equal(values.get(slot)[1], address, 'label in slot ' + slot);
  return { values, marks, head: head.subarray(6, 20), labels };
}

/** The same without the labels in the order of their rows. */
export function facts(disk, file) {
  const { labels, ...rest } = truth(disk, file);
  return rest;
}

/** What a block of SIZE bytes says, to compare with truth(). */
export function decode(block) {
  const values = new Map(), marks = [];
  for (let slot = 0; slot < CAP; slot++) {
    const state = block[3072 + (slot & 511)] >> 2 * (slot >> 9) & 3;
    if (state) values.set(slot, [state, block.readUInt16LE(2 * slot)]);
  }
  assert(block.readUInt16LE(4064) <= 80, 'checkpoints: ' + block.toString('hex', 4056, 4080));
  for (let i = 0; i < block.readUInt16LE(4064); i++) marks.push([0, 2, 4].map(n => block.readUInt16LE(3584 + 6 * i + n)));
  return { values, marks, head: block.subarray(4066, 4080) };
}

// CRC-16/CCITT, as SESSION+218 holds it.
export function crc(block) {
  let sum = 0;
  for (const b of block) {
    sum ^= b << 8;
    for (let i = 0; i < 8; i++) sum = (sum << 1 ^ (sum & 0x8000 ? 0x1021 : 0)) & 65535;
  }
  return sum;
}

/**
 * Follow the tables. ARRIVE runs when the Editor waits after an entry.
 * USED says whether that entry took them from the copy.
 */
export function watchCore({ m, ram, owner, db, ed, da, inDisk, disk, skips }) {
  const cpu = m.cpu.cpu, sess = da('SESSION'), prior = m.mvWatch, head = m.sym('SVCHEAD');
  const c = { used: undefined, checked: 0, copies: 0, wrote: 0, writing: false, reads: 0, mark: () => ram[sess + 217] };
  const file = skips.file, copyName = () => file(1).replace(/X(\d)1$/, (_, d) => 'X' + (Number(d) + 1) + '5');
  const copy = f => (ram[f + 9] & 127) === 88 && [49, 51].includes(ram[f + 10] & 127) && (ram[f + 11] & 127) === 53;
  // Track the loaded child from physical RAM, so bank switches to ROM never
  // look like a swap, and overlay bank changes stay inside one Editor visit.
  // This runs at every instruction, so it compares bytes, not strings.
  const role = () => {
    const t = ram[head] << 8;
    if (!t) return undefined;
    if (ram[t + 17] !== 76 || ram[t + 18] !== 73 || ram[t + 19] !== 86 || ram[t + 20] !== 69) return 'other';
    const at = ram[t + 21], next = ram[t + 22];
    if (at === 68 && next === 66) return 'db'; // LIVEDBG
    if (at === 69 && next === 68 || at === 79 && next === 86) return 'ed'; // LIVEED, LIVEOV1 to 4
    return at === 32 ? 'sup' : 'other';
  };
  let from, left, leftFrom;
  // State 0 says that the rows are changing. In every other state the
  // sum speaks for the tables and the copy.
  const sum = () => ram[sess + 218] + 256 * ram[sess + 219];
  // Find's masks, the names record and the comparison of F2 take the place
  // of code that runs only before the first key wait of a visit. Nothing
  // may run there after that wait.
  const [FDMASKS, SYMBUF, ROWINIT] = ['FDMASKS', 'SYMBUF', 'ROWINIT'].map(inDebug);
  const reused = [[FDMASKS, 192], [SYMBUF, 130], [ROWINIT, 128]].map(([at, n]) => [db + at, db + at + n]);
  const poll = da('KEYPOLL');
  let waited = false, steps = 0;
  const swap = (was, now) => {
    if (was === 'ed' || was === 'db') { left = c.block(); leftFrom = was; }
    if (now === 'other') { left = undefined; leftFrom = undefined; return; }
    if (now !== 'ed' && now !== 'db') return;
    c.reads = 0;
    c.wrote = 0;
    // One tool replaced the other, with nothing else between them.
    if (left && leftFrom !== now) {
      assert(c.block().equals(left), 'the tables changed in a swap');
      c.swaps = (c.swaps ?? 0) + 1;
    }
    left = undefined; leftFrom = undefined;
  };
  m.mvWatch = pc => {
    prior?.(pc);
    // One tool stays far longer than 16 instructions.
    const now = pc === 5 || pc === poll || !(++steps & 15) ? role() : from;
    if (now && now !== from) { const was = from; from = now; waited = false; swap(was, from); }
    if (now === 'db') {
      if (pc === poll) waited = true;
      else if (waited && !c.ran && reused.some(([a, b]) => pc >= a && pc < b)) c.ran = (pc - db + 256).toString(16);
    }
    inject?.(pc, now);
    if (pc === da('REALCALL') && now === 'db' && cpu.c === 20 && copy(cpu.d * 256 + cpu.e)) c.reads++;
    if (pc !== 5) return;
    const f = cpu.d * 256 + cpu.e;
    // A record of the copy moves only while its bit is clear, or into
    // tables that are not in use yet.
    if (cpu.c === 21 && now === 'ed' && copy(f)) {
      c.writing = true;
      assert.equal(ram[sess + 217] & 1, 0, 'the copy is trusted while it is written');
    } else if (cpu.c === 20 && copy(f)) c.reads++;
    else if (cpu.c === 16 && c.writing && copy(f)) { c.writing = false; c.copies++; c.wrote++; }
  };
  // The next TIMES calls that TEST accepts return FFh and do nothing else.
  // The Debugger calls the system past its own filter.
  let inject;
  const isCall = (pc, now) => pc === (now === 'db' ? da('REALCALL') : 5);
  c.refuse = (test, times = 1) => {
    const left = { count: times };
    let at, was;
    inject = (pc, now) => {
      if (at !== undefined) { ram[at] = was; at = undefined; }
      if (!left.count) { inject = undefined; return; }
      if (!isCall(pc, now) || !test(cpu.c, cpu.d * 256 + cpu.e, now)) return;
      left.count--;
      [cpu.a, cpu.h, cpu.l] = [255, 0, 255];
      [at, was] = [pc, ram[pc]];
      ram[at] = 0xc9;
    };
    return left;
  };
  // DO runs before the call that TEST accepts.
  c.before = (test, act) => {
    inject = (pc, now) => {
      if (!isCall(pc, now) || !test(cpu.c, cpu.d * 256 + cpu.e, now)) return;
      inject = undefined;
      act();
    };
  };
  c.isCopy = copy;
  c.block = () => Buffer.from(ram.subarray(sess + 512, sess + 512 + SIZE));
  c.labels = () => [...decode(c.block()).values].filter(([, [state]]) => state === 3).map(([slot, [, value]]) => [slot, value]);
  c.name = copyName;
  c.saved = () => {
    const data = Buffer.from(disk.read(copyName()));
    assert.equal(data.length, 4096, copyName());
    return data.subarray(0, SIZE);
  };
  // The Debugger waits for a key: its tables are the ones for the rows.
  c.debug = () => {
    assert.equal(c.ran, undefined, 'code ran where Find or the names record may lie');
    if (!skips.strict || c.loose || !ram[da('MAPOK')]) return;
    c.took = c.reads === 32;
    const want = truth(disk, file), now = decode(c.block());
    assert.deepEqual(now.values, want.values, 'values and kinds in the Debugger');
    assert.deepEqual(now.marks, want.marks, 'checkpoints in the Debugger');
    assert.deepEqual(now.head, want.head, 'header words in the Debugger');
    assert.equal(crc(c.block()), sum(), 'the sum of the tables');
    c.debugged = (c.debugged ?? 0) + 1;
  };
  c.arrive = () => {
    if (skips.left === undefined) return;
    // The copy may have been written before the first key wait.
    c.used = c.reads === 32 && c.wrote === 0;
    if (!skips.strict) return;
    const want = truth(disk, file), now = decode(c.block());
    assert.deepEqual(now.values, want.values, 'values and kinds in the Editor');
    assert.deepEqual(now.marks, want.marks, 'checkpoints in the Editor');
    assert.deepEqual(now.head, want.head, 'header words in the Editor');
    if (c.mark() === 1) assert.equal(crc(c.block()), sum(), 'the sum of the tables');
    if (c.mark() === 1) assert.deepEqual(decode(c.saved()), now, 'a trusted copy');
    c.checked++;
  };
  return c;
}

export async function run(mode, tools) {
  const { name, session, card, disk, image, tbg, pair, padded, keys } = tools;
  const { E, ESC, S, R, Y, N, UP, ENTER, BS, F5, F8, F10 } = keys;
  const clean = Uint8Array.from(card);
  // The row edited, and a change of the same length.
  const place = { TWOK: ['LD B,02', 'LD B,03'] }[name] ?? ['LD B,'];
  const retype = (x, seek, text, above) => {
    for (let i = 0; i < 6; i++) x.tap(UP);
    x.seek(seek);
    x.tap(ENTER, above ? 1 : undefined);
    if (!above) for (let i = 0; i < 20; i++) x.tap(BS);
    x.type(text);
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed/, text);
  };
  const edit = (x, text, above, row = place[0]) => {
    assert.equal(x.key('E to edit', E, undefined, { cap: 3e9 }), 'edit');
    retype(x, row, text, above);
    assert.equal(x.key('Esc edited', ESC, undefined, { cap: 3e9 }), 'debug');
  };
  const enter = (x, label, used) => {
    let where = x.key(label + ': E', E, undefined, { ask: true, cap: 3e9 });
    if (where === 'debug') where = x.key(label + ': N', N, undefined, { cap: 3e9 });
    assert.equal(where, 'edit');
    assert.doesNotMatch(x.screen(), /Retry/, label);
    console.log(' ', label, 'copy read', x.core.used, 'files read whole', x.skips.full, JSON.stringify(x.skips.count), 'mark', x.core.mark());
    if (used !== undefined) assert.equal(x.core.used, used, label + ': the copy');
    const walked = x.skips.count.slice(0, 2).every(([n, all]) => n >= all);
    assert.equal(walked, !x.core.used, label + ': the walk');
    assert.equal(x.key(label + ': Esc', ESC, undefined, { cap: 3e9 }), 'debug');
  };
  const blocks = file => {
    const data = Buffer.from(disk.read(file)), all = Buffer.from(card.buffer, card.byteOffset, card.length);
    return Array.from({ length: Math.ceil(data.length / 512) }, (_, i) => {
      const part = data.subarray(i * 512, i * 512 + 512), found = [];
      for (let at = all.indexOf(part); at >= 0; at = all.indexOf(part, at + 1)) if (at % 512 === 0) found.push(at / 512);
      return found;
    });
  };

  if (mode === 'tables') {
    // Each event, and whether the next E may take the copy.
    const events = {
      step: [x => x.key('step', ...F8), true],
      same: [x => edit(x, place[1]), true],
      insert: [x => edit(x, 'NOP', true, place[1]), true],
      save: [x => {
        assert.equal(x.key('save', S, undefined, { handoff: true, cap: 3e9 }), 'debug');
        assert.match(x.screen(), /Project saved/);
      }, true],
      reload: [x => {
        assert.equal(x.key('reloadPrompt', R), 'debug');
        assert.equal(x.key('reload', Y, undefined, { cap: 3e9 }), 'debug');
      }, true],
      // The card has damage in the copy, and nothing says so but its read.
      lost: [x => {
        const bad = new Set(blocks(x.core.name()).filter(f => f.length === 1).slice(0, 1).flat());
        const { sd } = x.m, handle = sd.handleCommand;
        assert(bad.size);
        dropLines(x.m, bad);
        let failed = 0;
        sd.handleCommand = arg => {
          if (arg.cmd !== 17 || !bad.has(arg.arg)) return handle.call(sd, arg);
          failed++;
          sd.pendingResponse = [0x40];
          sd.delayBytes = 1;
        };
        x.after = () => { sd.handleCommand = handle; assert(failed, 'no read of the copy failed'); };
      }, false],
    };
    const x = session(false);
    x.open();
    assert.equal(x.core.mark(), 1, 'the copy after Open');
    assert.deepEqual(decode(x.core.saved()), facts(disk, x.skips.file), 'the copy Disk wrote');
    enter(x, 'first', true);
    assert.equal(x.core.mark(), 1, 'the state after the first E');
    for (const [event, [act, used]] of Object.entries(events)) {
      console.log('== event', event);
      act(x);
      enter(x, 'after ' + event, used);
      x.after?.();
      if (event === 'lost' && x.core.mark() === 0) {
        enter(x, 'repair after read failure', false);
        assert.equal(x.core.mark(), 1, 'the repaired copy');
      }
    }
    enter(x, 'once more', true);
    assert(x.core.checked > Object.keys(events).length);
    const now = pair();
    x.quit();
    assert.deepEqual(pair(), now, 'pair after quit');
    assert.deepEqual(disk.list().map(f => f.name).filter(f => /^PROJECT\.X/.test(f)), [], 'working files after quit');
    console.log('PASS tables', name);
  }

  const L = k => k.charCodeAt(0) - 29;
  const named = x => x.ram[x.da('MAPOK')];

  if (mode === 'find') {
    // To the end, or to the row selected.
    for (const [damage, ends] of [[true, true], [false, false]]) {
      card.set(clean);
      const x = session(false);
      x.open();
      const good = x.core.block();
      x.tap(L('F'));
      assert.match(x.screen(), /Find:/);
      x.type('T');
      const match = />T/;
      for (let i = 0; i < 40 && !match.test(x.screen().slice(0, 60)); i++) x.wait(1e6);
      assert.match(x.screen().slice(0, 60), match, 'a match in ' + JSON.stringify(x.screen()));
      x.tap(ESC);
      if (!ends) for (let i = 0; i < 2; i++) x.tap(4);
      if (damage) x.ram[x.da('SESSION') + 515] ^= 0x55;
      x.key(ends ? 'run' : 'run to here', F5[0], F5[1], { cap: 3e9 });
      if (ends) assert.match(x.screen(), /Program ended/);
      assert.doesNotMatch(x.screen(), / [89A-F][0-9A-F]{3}>/, 'stopped inside LIVE');
      assert.equal(named(x), 1, 'names after the run');
      if (damage) assert.equal(x.core.reads, 64, 'the copy read again');
      assert(x.core.block().equals(good), 'the tables after the run');
      x.quit();
      assert.deepEqual(pair(), [padded(image), tbg], 'the pair after quit');
    }
    console.log('PASS find', name);
  }

  if (mode === 'stale') {
    // What puts the files in doubt after the copy could not be written.
    const doubts = {
      file: () => assert(/OUT +TXT/.test(disk.list().map(f => f.name.replace('.', ' ')).join(' ')), 'the program made its file'),
      flush: undefined,
    };
    for (const [doubt, next] of [['file', 'save'], ['flush', 'edit']]) {
      card.set(clean);
      const x = session(false);
      x.open();
      const old = x.core.block(), { labels } = truth(disk, x.skips.file);
      assert.equal(x.key('E', E), 'edit');
      retype(x, 'NOP', 'LD A,3');
      retype(x, 'LD A,07', 'NOP');
      // The copy can neither be opened nor made.
      const refused = x.core.refuse((c, f, now) => now === 'ed' && x.core.isCopy(f) && [15, 22].includes(c), 2);
      assert.equal(x.key('Esc', ESC, undefined, { cap: 3e9 }), 'debug');
      assert.equal(refused.count, 0, 'the copy was refused');
      assert.equal(x.core.mark(), 0, 'the state after the refusal');
      const flush = doubt === 'flush' && x.core.refuse((c, f, now) => now === 'db' && c === 48);
      x.key('run', F5[0], F5[1], { cap: 3e9 });
      if (flush) assert.equal(flush.count, 0, 'the flush was refused');
      else doubts[doubt]();
      if (next === 'save') {
        assert.equal(x.key('save', S, undefined, { handoff: true, cap: 3e9 }), 'debug');
        assert.match(x.screen(), /Project saved/);
      }
      // Either no names, or the ones that belong to the rows.
      if (named(x)) assert(!x.core.block().equals(old), 'the tables of the old rows');
      const now = truth(disk, x.skips.file).labels;
      assert.notDeepEqual(now, labels, 'a label moved');
      console.log('==', doubt, next, 'names', named(x), 'mark', x.core.mark());
      enter(x, 'after ' + doubt, false);
      assert.equal(named(x), 1, 'names after the next E');
      assert.equal(x.core.mark(), 1);
      assert.deepEqual(decode(x.core.saved()), facts(disk, x.skips.file), 'the copy after the next E');
      x.quit();
    }
    console.log('PASS stale', name);
  }

  if (mode === 'flip') {
    const x = session(false);
    // One bit of the first record, once it is in memory.
    x.core.before((c, f, now) => now === 'db' && c === 20 && x.core.isCopy(f) && x.core.reads === 1,
      () => { x.ram[x.da('SESSION') + 514] ^= 1; x.core.flipped = true; });
    x.open();
    assert(x.core.flipped, 'nothing was changed');
    assert.equal(named(x), 0, 'names from tables that nothing vouches for');
    enter(x, 'after the open', true);
    assert.equal(named(x), 1, 'names after E');
    x.quit();
    assert.deepEqual(pair(), [padded(image), tbg], 'the pair after quit');
    console.log('PASS flip', name);
  }

  if (mode === 'guest') {
    // Offsets from the session: a value, a state, a checkpoint, the
    // last byte, the mark and a byte of the sum.
    const spots = { value: 512, state: 3584, check: 4100, last: 4591, mark: 217, low: 218 };
    const x = session(false);
    x.open();
    enter(x, 'first');
    // The program runs again and again. Each E mends what it did.
    for (const both of [false, true]) for (const [spot, off] of Object.entries(spots)) {
      if (both && !['value', 'mark'].includes(spot)) continue;
      const at = x.da('SESSION') + off;
      if (both) for (const list of blocks(x.core.name()).slice(0, 1)) {
        for (const lba of list) card[lba * 512 + 2] ^= 255;
        dropLines(x.m, new Set(list));
      }
      x.tap(...F10); x.tap(Y);
      x.ram.set([at & 255, at >> 8], 0x80);
      x.key('run', F5[0], F5[1], { cap: 800e6 });
      assert.match(x.screen(), /Program ended/);
      const names = x.ram[x.da('MAPOK')];
      console.log('==', spot, both ? 'and the copy' : '', 'names', names);
      // With one good set the names stay. With neither they go.
      assert.equal(names, both && off >= 512 || spot === 'low' ? 0 : 1, 'names after the run');
      x.core.loose = true;
      enter(x, spot);
      x.core.loose = false;
    }
    // The program has errors returned. Restarted, it starts as any program
    // does, so a disk error stops it and a key ends it.
    for (const [part, back] of [[1, 1], [2, 0]]) {
      x.tap(...F10); x.tap(Y);
      x.ram.set([0x84, 0, part, 0], 0x80);
      x.key('run', F5[0], F5[1], { cap: 800e6, sector: true });
      assert.equal(x.ram[0x83], back, 'the call came back');
      assert.equal(/Bdos Err On P: Select$/.test(x.m.text()), !back, 'the error');
      if (!back) x.tap(ENTER);
      assert.match(x.screen(), /Program ended/);
    }
    enter(x, 'once more', true);
    // Memory changes the program's own bytes only.
    const at = x.da('SESSION') + 512, was = x.ram[at], state = x.core.mark();
    x.tap(L('M')); x.tap(L('F')); x.type(at.toString(16).toUpperCase().padStart(4, '0')); x.tap(ENTER);
    x.tap(ENTER); x.type((was ^ 0x55).toString(16).toUpperCase().padStart(2, '0'));
    assert.match(x.screen(), /Not writable/);
    x.tap(ESC); x.tap(L('C'));
    assert.deepEqual([x.ram[at], x.core.mark()], [was, state], 'a refused byte');
    x.quit();
    assert.deepEqual(pair(), [padded(image), tbg], 'the pair after quit');
    console.log('PASS guest', name);
  }

  if (mode === 'power') {
    const x = session(false);
    x.open();
    enter(x, 'first', true);
    // Every block the card takes from the first record of the copy that
    // Esc writes to the end of that Esc.
    const { sd } = x.m, commit = sd.commitWrite, cuts = [];
    assert.equal(x.key('E to edit', E), 'edit');
    retype(x, place[0], 'NOP', true);
    const start = card.slice(), old = pair();
    sd.commitWrite = () => {
      const at = sd.writeState.start;
      commit.call(sd);
      cuts.push([x.core.writing || x.core.copies > 0, at, card.slice(at, at + 512), Buffer.from(x.ram.subarray(x.da('SESSION'), x.da('SESSION') + 512 + SIZE))]);
    };
    x.core.copies = 0;
    assert.equal(x.key('Esc edited', ESC, undefined, { cap: 3e9 }), 'debug');
    sd.commitWrite = commit;
    const during = cuts.filter(([on]) => on).length;
    console.log('blocks', cuts.length, 'with the copy', during);
    assert(during >= 8, 'the copy is eight blocks');
    let opened = 0, seen = 0;
    for (const [on, at, block, memory] of cuts) {
      start.set(block, at);
      // One in three, from the first.
      if (!on || seen++ % 3) continue;
      card.set(start);
      opened++;
      // The memory of the session that lost power, where the new one goes.
      const y = session(true);
      y.ram.set(memory, y.da('SESSION'));
      assert.equal(y.key('open', undefined, undefined, { quiet: true, cap: 3e9 }), 'debug');
      assert.deepEqual(decode(y.core.saved()), facts(disk, y.skips.file), 'the copy after the cut');
      enter(y, 'cut ' + opened, true);
      y.quit();
      assert.deepEqual(pair(), old, 'the pair after the cut');
    }
    console.log('PASS power', name, opened);
  }
}
