// Projects through LIVE on the demo card: open, edit, save, reload and cold
// reopen, with the failures of the card that each must survive. test.mjs
// runs every case that is kept.
//
//   node test/projects.mjs CASE NAME
//
// CASE is cut or reads, below, rows, in row-edits.mjs, proof, in
// table-proof.mjs, or tables, guest, find, stale, flip or power, in
// shared-tables.mjs. NAME is a program below. Exit 0 when every check passes.
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync as read, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { watchBanks } from './watch-banks.mjs';
import { heldVolume } from './held-card.mjs';
import { debugPages, editorPages, inDebug, inEditor, install } from './built.mjs';
import { run as coreCase, watchCore } from './shared-tables.mjs';
import { run as skipCase, watchSkips } from './table-proof.mjs';
import { noted, run as rowCase, sources as rowSources } from './row-edits.mjs';
import { readTbg4, toSource } from './model/tbg4.mjs';
import { writeSource } from './model/facts.mjs';

const { TECOS_ROOT, TAS_ROOT } = process.env;
const { volume, ...fixtures } = await import(join(TECOS_ROOT, 'test/lib/fixtures.mjs'));
const boot = (...a) => watchBanks(fixtures.boot(...a));
const { assemble } = await import(join(TAS_ROOT, 'tools/tas.mjs'));
const [mode, name] = process.argv.slice(2);

const org = '  ORG $0100\n';
const BDOS = 'BDOS      EQU   5\n';
// A file control block for T.DAT and a record to write.
const fcb = `FCB:      DB    1,"T       DAT"
          DS    24
REC:      DB    "NEW DATA"
          DS    120
`;
const call = c => `  ld de,FCB\n  ld c,${c}\n  call BDOS\n`;
const useRec = `  ld de,REC
  ld c,26
  call BDOS
`;
const files1 = body => `${BDOS}${org}START:\n${body}  ret\n${fcb}`;
const sources = {
  ...rowSources,
  // Names enough to fill 1,536 slots. One in four begins with T, so the
  // masks of Find hold a bit pattern from end to end.
  FINDRUN: `${org}START:
${Array.from({ length: 1342 }, (_, i) => `${'STAB'[i & 3]}${String(i).padStart(4, '0')}:\n  nop\n`).join('')}  ret
`,
  // The program makes a file when it runs. MID moves by a byte when the
  // NOP and the LD A,7 trade places and nothing else about the image does.
  STALE: `${org}START:
  nop
MID:
  ld a,7
  ld de,OUT
  ld c,22
  call 5
  ret
OUT:      DB    0,"OUT     TXT"
          DB    0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
`,
  HELLO: `; HELLO: print one line through BDOS 9.
${BDOS}${org}START:
  ld de,MSG
  ld c,9
  call BDOS
  ret
MSG:      DB    "HELLO",13,10,"$"
`,
  // Makes a file, before rows enough for many records of each working file. It
  // leaves its last write for LIVE to flush and changes only page zero.
  MAKER: files1('  ld hl,FCB\n  ld de,$005C\n  ld bc,36\n  ldir\n' +
    (call(22) + useRec + call(21)).replaceAll('ld de,FCB\n', 'ld de,$005C\n') + Array.from({ length: 150 }, (_, i) =>
    `ROW${String(i).padStart(3, '0')}:\n${'  nop\n'.repeat(8)}  ld hl,ROW${String(i).padStart(3, '0')}\n`).join('')),
  // Changes the byte at the address held at 0080h, which a test sets. The
  // byte at 0082h is 1 to have errors returned, or 2 to select a drive
  // that isn't there. 0083h is set when the call comes back.
  POKE: `${org}START:
  ld hl,($0080)
  ld a,(hl)
  xor $55
  ld (hl),a
  ld a,($0082)
  ld de,$00FF
  ld c,45
  dec a
  jr z,CALL
  ld de,15
  ld c,14
  dec a
  jr nz,NEXT
CALL:
  call $0005
  ld a,1
  ld ($0083),a
NEXT:
  ld b,2
  ret
LAST:
  call NEXT
  ret
`,
};
// The Editor and the assembler themselves, as their own repositories have them.
const files = {
  TED: join(TECOS_ROOT, 'apps/ted/src'),
  TAS: join(TAS_ROOT, 'tas/src'),
};
// Where cut and reads edit: the first Edit row, from the top, with this text.
const places = { HELLO: 'LD C,' };

async function tas(files, root, stem) {
  const dir = mkdtempSync(join(tmpdir(), 'live-programs-'));
  try {
    for (const [f, text] of Object.entries(files)) writeFileSync(join(dir, f), text, 'latin1');
    // The tail of TAS's command line is the output's name, and may have /C.
    const out = stem + '.COM', r = await assemble({ dir, root, out: noted.has(name) ? out + ' /C' : out });
    assert.equal(r.code, 0, r.console.slice(-400));
    const t = readTbg4(r.dbg);
    return [Buffer.from(r.bytes ?? r.files.get(out).subarray(0, t.end - t.origin)), Buffer.from(r.dbg)];
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
// The TBG names its root file, so every assembly of a program uses it.
const rootName = name + '.ASM';
async function original() {
  if (sources[name]) return tas({ [rootName]: sources[name] }, rootName, name);
  const src = files[name], list = readdirSync(src).filter(f => /\.(asm|inc)$/.test(f));
  return tas(Object.fromEntries(list.map(f => [f, read(join(src, f), 'latin1')])), rootName.toLowerCase(), name);
}
// The source text a pair stands for, through the host model.
const text = (com, tbg) => writeSource(toSource(readTbg4(tbg), com), com);

const [image, tbg] = await original();
console.log('program', name, 'COM', image.length, 'TBG', tbg.length / 128, 'records');

const card = new Uint8Array(read(join(TECOS_ROOT, 'dist/starter.img')));
const { disk, live } = heldVolume(volume, card, 'A', true);
install(disk);
disk.write('PROJECT.COM', image);
disk.write('PROJECT.TBG', tbg);
const padded = com => {
  const file = Buffer.alloc(Math.ceil(com.length / 128) * 128);
  com.copy(file);
  return file;
};
const pair = () => ['PROJECT.COM', 'PROJECT.TBG'].map(f => Buffer.from(disk.read(f)));

// Reload keeps the other set, X21 to X25, beside the first.
const pointRecord = () => ['PROJECT.X05', 'PROJECT.X25'].filter(f => disk.find(f)).join(' ') || 'none';
const F5 = [24, 2], F8 = [27, 2], F10 = [19, 2];
const SHIFT = 0, ESC = 12, E = 40, S = 54, Q = 52, R = 47, Y = 60, N = 49, UP = 3, DOWN = 4, ENTER = 10, BS = 8;
function session(cold) {
  const m = live(boot(card, { matrix: true, tms: true, display: 'vdp' }));
  const head = m.sym('SVCHEAD'), owner = () => 256 * m.read(head);
  // LIVE goes below the page of the TPA's top. The LCD has no service there.
  const root = 256 * m.read(7);
  const db = root - (3 + debugPages) * 256,
    ed = root - (3 + editorPages) * 256;
  const da = k => (db + inDebug(k)) & 65535;
  const poll = da('KEYPOLL'), ep = (ed + inEditor('KEYPOLL')) & 65535;
  const ram = m.cpu.hardware.memory;
  const screen = () => Buffer.from(m.tec1g.state.lcdCtrl.lcd).toString('latin1');
  const io = { r: 0, w: 0 };
  const sd = m.sd, commit = sd.commitWrite.bind(sd), readBlock = sd.readBlock.bind(sd);
  sd.commitWrite = () => { io.w++; commit(); };
  sd.readBlock = arg => { io.r++; return readBlock(arg); };
  const inDisk = () => Buffer.from(ram.subarray(ed + 17, ed + 25)).toString('latin1') === 'LIVEDSK ';
  const skips = watchSkips({ m, ram, owner, db, ed, da, inDisk, disk });
  const core = watchCore({ m, ram, owner, db, ed, da, inDisk, disk, skips });
  const wait = n => { const end = m.cycles + n; while (m.cycles < end) m.step(); };
  const press = (i, b) => m.tec1g.applyMatrixKey(i >> 3, i & 7, b);
  // One key, timed from key down to the next key wait of either child.
  // The Disk can run where the Editor goes. Its name tells them apart.
  // ASK also stops at the Debugger's Y/N offer, or the text it gives,
  // which waits for keys without its key poll.
  function key(label, k, mod, { quiet = false, cap = 1.2e9, handoff = false, ask = false, hold = 150000, sector = false } = {}) {
    io.r = io.w = 0;
    skips.begin();
    const start = m.cycles;
    if (k === undefined) m.type('LIVE PROJECT\r');
    else {
      if (mod !== undefined) press(mod, true);
      press(k, true); wait(hold); press(k, false);
      if (mod !== undefined) press(mod, false);
    }
    // HANDOFF is true or, where the Debugger may keep the page, how long to
    // wait for it to go.
    try {
      if (handoff) m.runUntil(() => owner() !== db || m.ready(), handoff === true ? 2e9 : handoff, 'handoff');
    } catch (error) {
      if (handoff === true) throw error;
    }
    let n = 0;
    // Tecos asks for a key after its own message for a disk error.
    const bdos = () => sector && (n & 4095) === 1 && /Bad Sector$|Select$/.test(m.text());
    const offer = () => ++n && ask && (n & 4095) === 0 && [db, ed].includes(owner()) && (ask === true ? /N revert RAM|N Retry/ : ask).test(screen());
    // ready() is slow, and false while no line is being read.
    m.runUntil(() => m.lineBuf >= 0 && m.ready() || (m.pc === poll && owner() === db) || (m.pc === ep && owner() === ed && !inDisk()) || offer() || bdos(), cap, label);
    const t = (m.cycles - start) / 4e6;
    const where = m.ready() ? 'prompt' : owner() === db ? 'debug' : owner() === ed ? 'edit' : 'other';
    if (!quiet) console.log(`${cold ? 'cold ' : ''}${label}`, t.toFixed(3), where, 'card r/w', io.r, io.w, JSON.stringify(screen()));
    wait(350000);
    if (where === 'edit') { skips.arrive(); core.arrive(); }
    if (where === 'debug') core.debug();
    return where;
  }
  const tap = (k, mod) => key('key', k, mod, { quiet: true });
  const type = t => {
    for (const c of t) {
      const plain = c === ' ' ? 13 : /[A-Za-z,\-.\/0-9;=]/.test(c) ? c.toUpperCase().charCodeAt(0) - 29 : c === "'" ? 14 : -1;
      const shifted = '<_>?)!@#$%^&*(\0:\0+'.indexOf(c);
      if (plain >= 0) tap(plain);
      else if (shifted >= 0) tap(15 + shifted, SHIFT);
      else if (c === '"') tap(14, SHIFT);
      else throw new Error('no key for ' + c);
    }
  };
  // Move down until the marked row (~ in Edit, > in Code) holds TEXT.
  const seek = (t, max = 600) => {
    for (let i = 0; i < max; i++) {
      const rows = screen().match(/.{20}/g) ?? [];
      const row = rows.find(r => /[~>]/.test(r.slice(4, 6)));
      if (row && row.toUpperCase().replace(/\s+/g, ' ').includes(t)) return i;
      tap(DOWN);
    }
    throw new Error('not found ' + t + ' ' + JSON.stringify(screen()));
  };
  const open = () => {
    const where = key('open', undefined, undefined, { cap: 3e9 });
    if (where === 'prompt') console.log('text', JSON.stringify(m.text().slice(-200)));
    assert.equal(where, 'debug', name + ' did not open');
  };
  const quit = () => {
    let where = key('quit', Q);
    if (where !== 'prompt') where = key('quitY', Y);
    assert.equal(where, 'prompt', 'LIVE left');
  };
  // The service that runs where the Editor goes.
  const child = () => Buffer.from(ram.subarray(ed + 17, ed + 25)).toString('latin1').trim();
  return { m, wait, key, tap, type, seek, open, quit, screen, owner, db, ed, da, ram, skips, core, child };
}

// Open the project and put a NOP above one of its rows.
function edited() {
  const x = session(false);
  x.open();
  assert.equal(x.key('E', E, undefined, { quiet: true }), 'edit');
  x.seek(places[name]);
  x.tap(ENTER, 1);
  x.type('NOP');
  x.tap(UP);
  if (/End run/.test(x.screen())) x.tap(Y);
  assert.doesNotMatch(x.screen(), /Error|not supported|failed/);
  assert.equal(x.key('Esc', ESC, undefined, { quiet: true }), 'debug');
  return x;
}
const working = () => disk.list().map(f => f.name).filter(f => /^PROJECT\.X/.test(f));

// Cut the power after each block that the card takes of a Save. The card
// alone goes on, without what Tecos still holds. The next open must
// finish: the public pair is the old one or the new one whole, and no
// working file stays after Quit.
if (mode === 'cut') {
  const x = edited();
  const { m, ram } = x, cpu = m.cpu.cpu, prior = m.mvWatch, cuts = [];
  const type = p => Buffer.from(ram.subarray(p, p + 3)).map(b => b & 127).toString('latin1');
  // The blocks are kept and laid on the card one at a time.
  const { sd } = m, commit = sd.commitWrite.bind(sd);
  let label = 'staging', renames = 0;
  m.mvWatch = pc => {
    prior?.(pc);
    if (pc !== 5 || cpu.c !== 23 || [0, x.db].includes(x.owner())) return;
    const fcb = cpu.d * 256 + cpu.e;
    label = type(fcb + 9) + ' to ' + type(fcb + 25);
    renames++;
  };
  const start = card.slice();
  sd.commitWrite = () => {
    const at = sd.writeState.start;
    commit();
    cuts.push([label + ' write ' + (cuts.length + 1), at, card.slice(at, at + 512)]);
  };
  const was = pair();
  assert.equal(x.key('save', S, undefined, { handoff: true }), 'debug');
  assert.match(x.screen(), /Project saved/);
  m.mvWatch = prior;
  sd.commitWrite = commit;
  const now = pair();
  assert(renames > 5 && !now.every((b, i) => b.equals(was[i])), 'the save made a new pair');
  x.quit();
  let opened = 0, last;
  for (const [what, at, block] of cuts) {
    start.set(block, at);
    // Until the files change names one cut stands for the rest, and then
    // the first after each change.
    if (/^(staging|\$\$\$)/.test(what) && opened || last === what.replace(/ write.*/, '')) continue;
    last = what.replace(/ write.*/, '');
    opened++;
    card.set(start);
    const files = volume(card, 'A').list().map(f => f.name).filter(f => f.startsWith('PROJECT.')).map(f => f.slice(8));
    const y = session(true);
    const where = y.key('open', undefined, undefined, { quiet: true, cap: 3e9 });
    const said = where === 'prompt' ? y.m.text().slice(-100) : y.screen();
    if (where === 'debug') y.quit();
    const got = ['PROJECT.COM', 'PROJECT.TBG'].map(f => disk.find(f) ? Buffer.from(disk.read(f)) : Buffer.alloc(0));
    const is = p => p.every((b, i) => b.equals(got[i]));
    const left = working();
    console.log('cut after', what, '|', files.join(' '), '|', where, is(was) ? 'old pair' : is(now) ? 'new pair' : 'MIXED', 'left', left.join(' ') || 'none', where === 'debug' ? '' : JSON.stringify(said));
    assert(is(was) || is(now), 'a mixed pair after ' + what);
    assert.equal(where, 'debug', 'the open after ' + what);
    assert.deepEqual(left, [], 'working files after ' + what);
  }
  console.log('PASS cut', name, opened, 'of', cuts.length, 'writes');
}

// Fail one block of the card that Save reads, one in each session, for as
// long as that Save lasts. The pair must stay the old one or be the new
// one whole. Tecos gives its message and ends LIVE after a key, unless the
// caller had errors returned. LIVE must save on the next S, or open again
// after it has left, and no working file stays.
if (mode === 'reads') {
  const start = card.slice(), was = pair();
  // N counts the blocks. The Nth to be read is the bad one.
  const save = nth => {
    card.set(start);
    const x = edited();
    const { sd } = x.m, handle = sd.handleCommand, f = { count: 0, hits: 0, block: undefined, by: '' };
    const seen = new Set();
    sd.handleCommand = c => {
      if (c.cmd === 17 && !seen.has(c.arg)) {
        seen.add(c.arg);
        if (++f.count === nth) { f.block = c.arg; f.by = x.owner() === x.db ? 'Debugger' : x.owner() === x.ed ? x.child() : 'supervisor'; }
      }
      if (c.cmd !== 17 || c.arg !== f.block) return handle.call(sd, c);
      f.hits++;
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
    };
    f.where = x.key('save', S, undefined, { quiet: true, handoff: 40e6, cap: 1e9, sector: true });
    f.sector = /Bad Sector$/.test(x.m.text());
    sd.handleCommand = handle;
    if (f.sector) f.where = x.key('any key', ENTER, undefined, { quiet: true, cap: 1e9 });
    return [x, f];
  };
  const [plain, all] = save(0);
  assert.match(plain.screen(), /Project saved/);
  const now = pair(), whole = got => [was, now].some(p => p.every((b, i) => b.equals(got[i])));
  plain.quit();
  console.log('blocks read', all.count);
  const ends = {};
  // One in each run of 28, so that every part of Save meets some.
  for (let nth = Number(process.env.FROM ?? 1); nth <= all.count; nth += 28) {
    const [x, f] = save(nth), said = f.where === 'prompt' ? x.m.text().slice(-90) : x.screen(), label = `block ${nth} ${f.by}`;
    const saved = /Project saved/.test(x.screen()) && f.where === 'debug';
    console.log(label, 'failed', f.hits, f.where, JSON.stringify(said.trim().slice(-90)));
    assert(f.hits, label + ' was read');
    assert(whole(pair()), 'a mixed pair after ' + label);
    if (saved) assert.deepEqual(pair(), now, label);
    else assert.match(said, /failed|Bad Sector/i, label);
    if (f.where === 'debug') {
      if (!saved) {
        assert.equal(x.key('save again', S, undefined, { quiet: true, handoff: true, cap: 3e9 }), 'debug', label);
        assert.match(x.screen(), /Project saved/, label);
        assert.deepEqual(pair(), now, 'the next Save after ' + label);
      }
      x.quit();
    } else assert.equal(f.where, 'prompt', label);
    const kept = pair(), got = p => p.every((b, i) => b.equals(kept[i])), y = session(true);
    assert.equal(y.key('open', undefined, undefined, { quiet: true, cap: 3e9 }), 'debug', 'the open after ' + label);
    y.quit();
    assert.deepEqual(pair(), kept, 'the pair opened after ' + label);
    assert.deepEqual(working(), [], 'working files after ' + label);
    assert.deepEqual([...x.m.violations, ...y.m.violations], []);
    const end = f.sector ? 'Bad Sector, ' + (got(was) ? 'old pair' : 'new pair') : saved ? 'saved' : f.where === 'debug' ? 'refused, then saved' : 'left LIVE';
    ends[end] = (ends[end] ?? 0) + 1;
  }
  console.log('PASS reads', name, JSON.stringify(ends));
}

if (mode === 'rows') {
  await rowCase({
    name, session, files: () => disk.list().map(f => f.name).sort(), card, disk, image, tbg, pair, padded, text, tas, rootName, pointRecord,
    restore: files => ['COM', 'TBG'].forEach((t, i) => disk.write('PROJECT.' + t, files[i])),
    keys: { E, ESC, S, R, Q, Y, N, UP, DOWN, ENTER, BS },
  });
}

const tools = {
  name, session, card, disk, image, tbg, pair, padded,
  keys: { E, ESC, S, R, Y, N, UP, DOWN, ENTER, BS, F5, F8, F10 },
};
if (mode === 'proof') await skipCase(mode, tools);
if (['tables', 'guest', 'power', 'find', 'stale', 'flip'].includes(mode)) await coreCase(mode, tools);
