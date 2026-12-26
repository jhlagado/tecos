// What E and Esc may leave out, and what they must not. projects.mjs
// watches every case this way, and runs these:
//
//   proof NAME   each event that can change a working file, or that fails
//                while E compares RAM, then E and what it must do
import assert from 'node:assert/strict';
import { dropLines } from './held-card.mjs';

const TABLES = ['X02', 'X03', 'X04'];

/**
 * Follow each visit of one session. A comparison left out must find RAM
 * equal to the image on the card, and a proof left out must find the
 * three files as the index holds them.
 */
export function watchSkips({ m, ram, owner, db, ed, da, inDisk, disk }) {
  const cpu = m.cpu.cpu, sess = da('SESSION'), prior = m.mvWatch;
  const at = { offer: da('OFFER'), walk: da('WALKRAM'), load: da('COLOAD'), points: da('BPLOAD') };
  // The active set is X01 to X05 or X21 to X25.
  const file = n => 'PROJECT.X' + String.fromCharCode(ram[sess + 120] + (n > 10 ? 1 : 0)) + n % 10;
  const s = { strict: true, left: undefined, reads: {} };
  let offered = false, compared = false, entering = false;
  const equal = where => {
    const end = ram[sess + 100] + 256 * ram[sess + 101];
    const image = Buffer.from(disk.read(file(1))).subarray(128, 128 + end - 256);
    assert(end > 256 && image.length === end - 256, 'image length');
    if (s.strict) assert.equal(Buffer.from(ram.subarray(256, end)).compare(image), 0, 'RAM differs from the image at a comparison left out at ' + where);
  };
  m.mvWatch = pc => {
    prior?.(pc);
    if (pc === at.offer && owner() === db) { offered = true; compared = false; }
    else if (pc === at.load && owner() === db) { entering = true; compared = false; }
    else if (pc === at.walk && owner() === db) { compared = true; }
    else if (pc === at.points && entering && owner() === db) {
      entering = false;
      if (!compared) equal('entry');
    } else if (offered && owner() === ed && !inDisk()) {
      offered = false;
      s.left = ram[sess + 217];
      s.adopt = ram[sess + 458] === 1;
      s.reads = {};
      if (!compared) equal('E');
    } else if (pc === 5 && (cpu.c === 20 || cpu.c === 33) && owner() === ed && !inDisk()) {
      const f = cpu.d * 256 + cpu.e, ext = 'X0' + String.fromCharCode(ram[f + 11] & 127);
      if ((ram[f + 9] & 127) !== 88 || ![48, 50].includes(ram[f + 10] & 127)) return;
      const record = cpu.c === 33 ? ram[f + 33] + 256 * ram[f + 34] : 128 * ram[f + 12] + ram[f + 32];
      (s.reads[ext] ??= new Set()).add(record);
    }
  };
  return Object.assign(s, {
    file,
    begin() { s.left = undefined; },
    // The Editor waits for a key after E: did it read every record? After
    // N it adopts no rows and reads only what it needs, on any build.
    arrive() {
      if (s.left === undefined) return;
      // shared-tables.mjs compares the tables themselves.
      const files = TABLES.map((_, i) => Buffer.from(disk.read(file(i + 2))));
      s.count = files.map((f, i) => [s.reads[TABLES[i]]?.size ?? 0, f.length / 128]);
      s.full = s.count.every(([n, all]) => n >= all);
      if (!s.adopt) s.full = undefined;
    },
  });
}

export async function run(mode, c) {
  const { name, session, card, disk, image, tbg, pair, padded, keys } = c;
  const { E, ESC, Y, N, UP, DOWN, ENTER, BS, F5, F8, F10 } = keys;
  const L = k => k.charCodeAt(0) - 29;
  const clean = Uint8Array.from(card);
  const ramOf = x => Buffer.from(x.ram.subarray(256, 256 + image.length));

  // Every 512-byte block of the card that holds a block of FILE.
  const blocks = file => {
    const data = Buffer.from(disk.read(file)), all = Buffer.from(card.buffer, card.byteOffset, card.length);
    return Array.from({ length: Math.ceil(data.length / 512) }, (_, i) => {
      const part = data.subarray(i * 512, i * 512 + 512), found = [];
      for (let at = all.indexOf(part); at >= 0; at = all.indexOf(part, at + 1)) if (at % 512 === 0) found.push(at / 512);
      assert(found.length, 'block of ' + file);
      return found;
    });
  };
  const retype = (x, place, text) => {
    for (let i = 0; i < 6; i++) x.tap(UP);
    x.seek(place);
    x.tap(ENTER);
    for (let i = 0; i < 20; i++) x.tap(BS);
    x.type(text);
    x.tap(UP);
    if (/End run/.test(x.screen())) x.tap(Y);
    assert.doesNotMatch(x.screen(), /Error|not supported|failed/, text);
  };

  // One same-length edit, so that LIVE has something to lose.
  const place = ['LD B,02', 'LD B,03'];
  const edit = x => {
    if (x.edited) return;
    assert.equal(x.key('E to edit', E), 'edit');
    retype(x, ...place);
    assert.equal(x.key('Esc edited', ESC, undefined, { cap: 3e9 }), 'debug');
    x.edited = true;
  };
  // Fail reads of FILE's blocks, or of its block ONLY, while ACT runs.
  const failing = (x, file, act, only) => {
    const { sd } = x.m, handle = sd.handleCommand;
    const bad = new Set(only === undefined ? blocks(file).flat() : blocks(file)[only]);
    let failed = 0;
    sd.handleCommand = arg => {
      if (arg.cmd !== 17 || !bad.has(arg.arg)) return handle.call(sd, arg);
      failed++;
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
    };
    dropLines(x.m, bad);
    try { act(() => failed); } finally { sd.handleCommand = handle; }
    assert(failed, 'no read of ' + file + ' failed');
  };
  // The card refuses every write once the Debugger asks for a flush.
  const refusing = (x, act) => {
    const { sd } = x.m, commit = sd.commitWrite, prior = x.m.mvWatch;
    let refused = 0, flushing = false;
    x.m.mvWatch = pc => {
      prior?.(pc);
      if (pc === x.da('REALCALL') && x.owner() === x.db && x.m.cpu.cpu.c === 48) flushing = true;
    };
    sd.commitWrite = () => {
      if (!flushing) return commit.call(sd);
      refused++; sd.writeState = null; sd.pendingResponse = [0x0d, 0xff]; sd.delayBytes = 1;
    };
    try { act(); } finally { sd.commitWrite = commit; x.m.mvWatch = prior; }
    return refused;
  };
  // F5 alone would stop at the selection when it is not PC. A restart returns it.
  const restart = x => { x.tap(...F10); x.tap(Y); };
  const go = x => x.key('run', F5[0], F5[1], { cap: 800e6 });
  const runAll = x => { restart(x); return go(x); };
  const mark = x => x.ram[x.da('SESSION') + 217];
  // The Debugger's map of the names.
  const mapOf = x => new Map(x.core.labels());
  // Memory: find AT, and type DIGITS over its byte. Code shows memory
  // only from a row with an address, and P goes to one.
  const find = (x, at) => { x.tap(L('M')); x.tap(L('F')); x.type(at); x.tap(ENTER); };
  const memory = (x, at, digits) => { find(x, at); x.tap(ENTER); x.type(digits); x.tap(ESC); x.tap(L('C')); };
  // A byte of the image's first records and its last, each changed. The
  // third block of X01 lies between them.
  const early = 0x0140, late = 0x0100 + image.length - 1, BETWEEN = 2;
  const change = (x, at) => {
    x.tap(L('P'));
    const now = x.ram[at] ^ 1;
    memory(x, at.toString(16).toUpperCase().padStart(4, '0'), now.toString(16).toUpperCase().padStart(2, '0'));
    assert.equal(x.ram[at], now, 'typed at ' + at.toString(16));
  };
  // Each ends in the Debugger with a clean stop. The second value says
  // whether E must then make the tables again.
  const events = {
    // A read of the rows fails under the Debugger's Code view.
    read: [x => failing(x, x.skips.file(2), failed => {
      for (let i = 0; i < 400 && !failed(); i++) x.tap(DOWN, name === 'MAKER' ? undefined : 1);
      console.log('read failed', JSON.stringify(x.screen()), 'index', mark(x));
    }), true],
    // Quit and start LIVE again in the same machine, with the old
    // session's index count put back where a cold start would find it.
    relaunch: [x => {
      const at = x.da('SESSION') + 217, old = Buffer.from(x.ram.subarray(at, at + 3));
      x.quit();
      x.ram.set(old, at);
      x.open();
    }, false],
    // A program that makes a file, run to its end.
    guest: [x => {
      runAll(x);
      assert.match(x.screen(), /Program ended/);
      assert.equal(mark(x), 255, 'the call retired the index');
    }, true],
    // A read of the image fails while E compares it. With an edit not
    // saved LIVE asks, and N makes E again. With none it leaves for the
    // prompt, and the next LIVE starts cold.
    image: [x => {
      edit(x);
      x.key('step', ...F8);
      failing(x, x.skips.file(1), () => {
        assert.equal(x.key('E, read fails', E, undefined, { ask: true, cap: 3e9 }), 'debug');
        assert.match(x.screen(), /N Retry/);
      });
      x.asked = true;
    }, true],
    // The comparison fails before a byte that differs. After N Retry E
    // must compare again and find it.
    late: [x => {
      edit(x);
      change(x, late);
      failing(x, x.skips.file(1), () => {
        assert.equal(x.key('E, read fails', E, undefined, { ask: true, cap: 3e9 }), 'debug');
        assert.match(x.screen(), /N Retry/);
      }, BETWEEN);
      x.asked = x.changed = true;
    }, true],
    // The revert fails, with the first records copied and the rest not.
    partial: [x => {
      edit(x);
      const was = x.ram[early];
      change(x, early);
      change(x, late);
      const now = x.ram[late];
      assert.equal(x.key('E', E, undefined, { ask: true, cap: 3e9 }), 'debug');
      assert.match(x.screen(), /Code or refs changed/);
      failing(x, x.skips.file(1), () => {
        assert.equal(x.key('N, read fails', N, undefined, { ask: /N Retry/, cap: 3e9 }), 'debug');
        assert.match(x.screen(), /N Retry/);
      }, BETWEEN);
      assert.deepEqual([x.ram[early], x.ram[late]], [was, now], 'a part of the image');
      x.asked = x.changed = true;
    }, true],
    left: [x => {
      x.key('step', ...F8);
      failing(x, x.skips.file(1), () =>
        assert.equal(x.key('E, read fails', E, undefined, { ask: true, cap: 3e9 }), 'prompt'));
      assert.deepEqual(pair(), [padded(image), tbg], 'the pair LIVE left');
      x.open();
    }, false],
    // The program's call retires the index. Then the card refuses the
    // block it left, or a read of the rows fails, and a label has moved in
    // the working files. The map from before must not come back.
    movedFlush: [x => {
      // The restart flushes too, before the program's call.
      restart(x);
      const n = refusing(x, () => go(x));
      assert(n > 0, 'the card refused nothing');
      move(x);
    }, true],
    movedRead: [x => { events.guest[0](x); x.tap(19, 2); x.tap(Y); events.read[0](x); move(x); }, true],
  };
  // Change FILE on the card at AT, behind Tecos and LIVE.
  const put = (x, file, at, bytes) => {
    const hit = blocks(file);
    bytes.forEach((b, i) => { for (const lba of hit[at + i >> 9]) card[lba * 512 + (at + i & 511)] = b; });
    dropLines(x.m, new Set(hit.flat()));
    assert.deepEqual(Buffer.from(disk.read(file)).subarray(at, at + bytes.length), Buffer.from(bytes));
  };
  // Move the label START, which nothing names, past the LD HL after it,
  // in the rows and in its name's slot. Both rows keep their size.
  const move = x => {
    const [rows, names] = [2, 4].map(n => Buffer.from(disk.read(x.skips.file(n))));
    const slot = names.indexOf('START   ') / 16, map = mapOf(x);
    assert(Number.isInteger(slot) && slot >= 0 && map.has(slot), 'slot ' + slot);
    const at = rows.findIndex((b, i) => (b & 0xc0) === 0x40 && rows.readUInt16LE(i + 1) === slot && rows[i + 3] === 11);
    assert(at > 0);
    put(x, x.skips.file(2), at, [...rows.subarray(at + 3, at + 7), ...rows.subarray(at, at + 3)]);
    // The slot holds the address and then the row, each two bytes.
    const [addr, , row] = names.subarray(slot * 16 + 10);
    put(x, x.skips.file(4), slot * 16 + 10, [addr + 3]);
    put(x, x.skips.file(4), slot * 16 + 12, [row + 1]);
    x.names = map.set(slot, map.get(slot) + 3);
  };
  // Events that share a session, in their order.
  const usual = name === 'MAKER' ? [['guest', 'movedRead'], ['movedFlush']] : [['left', 'relaunch', 'read', 'image', 'late', 'partial']];
  const enter = x => {
    // A question about a failed read takes N, which makes E again.
    let where = x.asked ? x.key('N Retry', N, undefined, { ask: /N revert RAM(?!.*N Retry)/, cap: 3e9 }) : x.key('E', E, undefined, { ask: true, cap: 3e9 });
    x.asked = false;
    if (x.changed) {
      x.changed = false;
      assert.equal(where, 'debug', 'E without the offer');
      assert.match(x.screen(), /Code or refs changed/);
      where = x.key('N', N, undefined, { cap: 3e9 });
      assert.deepEqual(ramOf(x), Buffer.from(disk.read(x.skips.file(1))).subarray(128, 128 + image.length), 'RAM after the revert');
    }
    if (where === 'debug') where = x.key('N', N, undefined, { cap: 3e9 });
    assert.equal(where, 'edit');
  };
  if (mode === 'proof') {
    for (const list of usual) {
      card.set(clean);
      const x = session(false);
      x.open();
      enter(x);
      assert(!x.skips.full, 'the first E takes the copy');
      assert.equal(x.key('Esc', ESC), 'debug');
      for (const event of list) {
        const [act, doubt] = events[event];
        console.log('== event', event);
        act(x);
        enter(x);
        console.log('files read whole', x.skips.full, JSON.stringify(x.skips.count), JSON.stringify(x.screen()));
        assert.doesNotMatch(x.screen(), /Retry/);
        assert.equal(x.core.used, !doubt, 'the copy after ' + event);
        assert.equal(x.key('Esc', ESC), 'debug');
        if (x.names) assert.deepEqual(mapOf(x), x.names, 'the map of the rows as they are');
      }
      x.quit();
    }
    console.log('PASS proof', name);
  }
}
