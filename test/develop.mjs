// Explicit integration suite. Requires the managed builds in both sibling repositories.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { test } from 'node:test';
import { boot, volume } from './lib/fixtures.mjs';
import { cardPath, shell, writeProject } from '../tools/develop.mjs';
import { packSvc } from '../tools/lib/svc.mjs';

const card = () => new Uint8Array(readFileSync(cardPath));
const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const bytes = (m, at, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(at + i)));
const s = shell.symbols;
const session = s.LIVEBASE + 256;
const stack = s.LIVEEND + 256;
const rows = m => Buffer.from(m.tec1g.state.lcdCtrl.lcd).toString('latin1');
const owner = m => m.read(m.sym('SVCHEAD')) * 256;
const name = m => bytes(m, owner(m) + 17, 8).toString().trim();
const machine = image => boot(image, { matrix: true, tms: true });

function wait(m, cycles) {
  const end = m.cycles + cycles;
  // One emulated block instruction can cross the release instant.
  while (m.cycles < end) assert.ok(!m.step().halted, 'CPU halted during key input');
}
function press(m, key, modifier, delay = 800_000) {
  const set = (k, down) => m.tec1g.applyMatrixKey(k >> 3, k & 7, down);
  if (modifier !== undefined) set(modifier, true);
  set(key, true);
  wait(m, 150_000);
  set(key, false);
  if (modifier !== undefined) set(modifier, false);
  wait(m, delay);
}
function open(m) {
  m.type('LIVE HELLO.ENV\r');
  wait(m, 20_000_000);
  assert.equal(name(m), 'TEA', m.text());
}
function edit(m, digit) {
  press(m, 10); // Enter edits the selected line at its end.
  press(m, 8); // Backspace.
  press(m, 19 + digit);
  press(m, 3, undefined, 3_000_000); // Up commits, keeping the first line selected.
  assert.ok(rows(m).includes('LD A,4' + digit), rows(m));
  assert.equal(m.read(0x101), 0x40 + digit);
}

test('edit, save, debug RAM, return, edit again, quit and reopen without a COM', () => {
  const image = card(), disk = volume(image, 'A'), m = machine(image);
  const root = owner(m), shellBase = m.read(root + 8) << 8;
  const vectors = () => [word(m, 6), bytes(m, 0x30, 3), bytes(m, word(m, 1), 3)];
  const original = vectors();
  const step = m.step.bind(m), trace = [];
  const entries = ['TEA.SVC', 'TBUG.SVC'].map(file => {
    const data = Buffer.from(disk.read(file));
    return root - Math.ceil(data.readUInt16LE(6) / 256) * 256 + data.readUInt16LE(36);
  });
  // The TEA stack follows a 129-byte line buffer and saved SP. TBUG's
  // command stack ends at VarEnd. Track only while a child owns execution.
  const editorTop = root - 45 * 256 - 6740 + 129 + 2 + 128;
  const debugBytes = Buffer.from(disk.read('TBUG.SVC')).readUInt16LE(6);
  const debugAlloc = Math.ceil(debugBytes / 256) * 256;
  assert.ok(debugAlloc + 6656 <= 45 * 256 + 6740, 'TBUG fits below editing peak');
  const debugTop = root - debugAlloc + debugBytes;
  let teaDepth = 0, debugDepth = 0, guestDepth = 0;
  let depth = 0, back, saved, tool;
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (sp >= session && sp < stack) depth = Math.max(depth, stack - sp);
    if (back && tool === 'TEA' && sp >= editorTop - 128 && sp < editorTop) teaDepth = Math.max(teaDepth, editorTop - sp);
    if (back && tool === 'TBUG') {
      if (sp >= debugTop - 256 && sp < debugTop) debugDepth = Math.max(debugDepth, debugTop - sp);
      if (sp >= 0x5f00 && sp < session - 3) guestDepth = Math.max(guestDepth, session - 3 - sp);
    }
    if (m.pc === shellBase + s.SUPLOAD) assert.equal(owner(m), root);
    if (m.pc === shellBase + s.SUPPOP) {
      assert.equal(back, undefined);
      assert.equal(word(m, 6), owner(m));
      assert.ok(sp < stack && sp >= s.STACKLOW + 256);
      trace.push('pop');
    }
    if (entries.includes(m.pc) && (m.pc & 0xff00) === owner(m)) {
      saved = sp;
      back = word(m, sp);
      assert.ok(back >= shellBase && back < shellBase + shell.image);
      tool = name(m);
      trace.push(tool);
    }
    if (m.pc === back) {
      assert.equal(sp, saved + 2);
      assert.equal(word(m, 6), owner(m));
      back = undefined;
    }
    return step();
  };
  open(m);
  edit(m, 2);
  const target = bytes(m, 256, 9);
  press(m, 24, 2, 15_000_000); // F5.
  assert.equal(name(m), 'TBUG', m.text());
  assert.equal(word(m, session + 100), 0x109);
  assert.deepEqual(bytes(m, 256, 9), target);
  assert.equal(word(m, 6), session - 3);
  assert.match(rows(m), /0100>LD A,42/);
  press(m, 27, 2); // Step into.
  assert.match(rows(m), /0102>LD E,A/);
  press(m, 24, 2, 2_000_000); // Run through BDOS and RET.
  assert.match(rows(m), /Program ended/);
  assert.ok(m.text().endsWith('B'), m.text());
  press(m, 21, 2, 15_000_000); // Fn+2.
  assert.equal(name(m), 'TEA');
  assert.deepEqual(bytes(m, 256, 9), target);
  edit(m, 3);
  press(m, 52, 1, 12_000_000); // Ctrl+Q.
  m.runUntil(() => m.ready(), 30_000_000, 'editor quit');
  assert.deepEqual(vectors(), original);
  m.write(0x101, 0); // Force the next open to recover the new byte from disk.
  open(m);
  assert.match(rows(m), /LD A,43/);
  press(m, 24, 2, 15_000_000);
  assert.equal(name(m), 'TBUG');
  press(m, 52);
  assert.match(rows(m), /Quit TBUG/);
  press(m, 60);
  m.runUntil(() => m.ready(), 30_000_000, 'debugger quit');
  assert.deepEqual(vectors(), original);
  assert.equal(owner(m), root);
  assert.equal(disk.list().some(f => f.name === 'HELLO.COM'), false);
  assert.deepEqual(trace, ['TEA', 'pop', 'TBUG', 'pop', 'TEA', 'pop', 'TEA', 'pop', 'TBUG', 'pop']);
  assert.ok(depth > 0 && depth < stack - (s.STACKLOW + 256));
  assert.deepEqual(m.violations, []);
  assert.ok(teaDepth > 0 && teaDepth < 128);
  assert.ok(debugDepth > 0 && debugDepth < 96);
  assert.ok(guestDepth > 0 && guestDepth < 128);
  console.log({ depth, teaDepth, debugDepth, guestDepth, root, trace });
});

test('TBUG refuses entry without a published image end', () => {
  const image = card();
  volume(image, 'A').write('HELLO.ENV', Buffer.from('TBUG TEA'), { text: true });
  const m = machine(image), root = owner(m);
  assert.match(m.command('LIVE HELLO.ENV'), /LIVE failed/);
  assert.equal(owner(m), root);
  assert.equal(word(m, 6), root);
});

test('TEA refuses an oversized or non-COM project before writing target bytes', () => {
  for (const [offset, value] of [[6, 0x5e01], [4, 0x4000]]) {
    const image = card(), disk = volume(image, 'A');
    const data = Buffer.from(disk.read('HELLO.TEA'));
    data.writeUInt16LE(value, offset);
    disk.write('HELLO.TEA', data);
    const m = machine(image), root = owner(m);
    m.write(0x100, 0x55);
    m.write(0x4000, 0x66);
    assert.match(m.command('LIVE HELLO.ENV'), /LIVE failed/);
    assert.equal(m.read(0x100), 0x55);
    assert.equal(m.read(0x4000), 0x66);
    assert.equal(owner(m), root);
  }
});

test('TEA checks external workspace before taking its private stack', () => {
  const image = card(), disk = volume(image, 'A');
  const pad = new Uint8Array(32);
  pad[0] = 0x44;
  pad[3] = 1;
  pad.set(Buffer.from('PAD     '), 17);
  pad.set([0xaf, 0x21, 0, 0, 0xc9, 0xb7, 0xc9], 25);
  // B000h minus seven pages and 45 TEA pages gives 7C00h.
  // Subtracting 6,740 bytes would put work at 61ACh inside the stop record.
  pad[9] = 6;
  disk.write('PAD.SVC', packSvc(pad, { INIT: 0x119, REMOVE: 0x11e }, []).file);
  const m = machine(image);
  m.command('PAD.SVC');
  const root = owner(m);
  assert.equal(root, 0xa900);
  assert.match(m.command('LIVE HELLO.ENV'), /LIVE failed/);
  assert.equal(owner(m), root);
  assert.equal(word(m, 6), root);
});

test('the last record below 5F00h fits without touching the guest stack allowance', () => {
  const image = card();
  writeProject(volume(image, 'A'), p => {
    p.replace(0, 0, Array.from({ length: 0x5e00 / 16 }, () => ({ kind: 1, bytes: Array(16).fill(0x41) })));
  });
  const m = machine(image);
  m.write(0x5f00, 0xa5);
  m.type('LIVE HELLO.ENV\r');
  m.runUntil(() => m.read(0x5eff) === 0x41 && rows(m).includes('ORG 0100'), 300_000_000, 'exact fit');
  assert.equal(name(m), 'TEA');
  assert.equal(m.read(0x5f00), 0xa5);
  assert.deepEqual(m.violations, []);
});

test('empty and unresolved projects stay in TEA on F5', () => {
  for (const source of ['', '  JP UNKNOWN']) {
    const image = card();
    writeProject(volume(image, 'A'), (_, add) => { if (source) add(source); });
    const m = machine(image);
    open(m);
    press(m, 24, 2, 3_000_000);
    assert.equal(name(m), 'TEA');
    assert.match(rows(m), /\? 9/);
    assert.equal(word(m, session + 100), 0);
  }
});

test('F9 still writes the current COM without starting the debugger', () => {
  const image = card();
  const m = machine(image);
  open(m);
  edit(m, 4);
  press(m, 28, 2, 10_000_000);
  assert.match(rows(m), /Exported/);
  assert.equal(name(m), 'TEA');
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'saved export');
  assert.deepEqual(Buffer.from(volume(image, 'A').read('HELLO.COM')).subarray(0, 9),
    Buffer.from([0x3e, 0x44, 0x5f, 0x0e, 2, 0xcd, 5, 0, 0xc9]));
});

test('the GLCD driver survives a managed edit, debug and quit', () => {
  const m = boot(card(), { matrix: true, glcd: true });
  const root = owner(m), driver = word(m, m.sym('GLVEC'));
  assert.equal(name(m), 'GLCD');
  open(m);
  press(m, 24, 2, 16_000_000);
  assert.equal(name(m), 'TBUG');
  press(m, 52);
  press(m, 60);
  m.runUntil(() => m.ready(), 30_000_000, 'GLCD prompt');
  assert.equal(word(m, m.sym('GLVEC')), driver);
  assert.equal(owner(m), root);
  assert.match(m.command('SERVICES'), /GLCD 4\r\nSHELL 6/);
  assert.deepEqual(m.violations, []);
});

test('managed TEA keeps clipboard, address search and completion', () => {
  const m = machine(card());
  open(m);
  press(m, 38, 1, 3_000_000); // Ctrl+C.
  assert.match(rows(m), /Copied/);
  press(m, 57, 1, 3_000_000); // Ctrl+V.
  assert.deepEqual(bytes(m, 256, 4), Buffer.from([0x3e, 0x41, 0x3e, 0x41]));
  press(m, 41, 1); // Ctrl+F.
  for (const key of [20, 19, 23, 10]) press(m, key); // 104, Enter.
  press(m, 23, 2); // F4 shows addresses.
  assert.match(rows(m), /0104>LD E,A/);
  press(m, 23, 2);
  press(m, 10, 1); // Ctrl+Enter inserts a line.
  press(m, 39, 0); // D
  press(m, 6); // Right completes the mnemonic.
  assert.match(rows(m), /DAA/);
  press(m, 12);
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'editor quit');
  assert.deepEqual(m.violations, []);
});

// A program with observable writes, forward labels, a backward branch and
// a nested return via BDOS. The final two bytes belong to the running program.
const sum = [
  'COUNT EQU 3', 'START: LD HL,TABLE', '  LD B,COUNT', '  LD DE,0',
  'LOOP: LD A,(HL)', '  ADD A,E', '  LD E,A', '  INC HL', '  DJNZ LOOP',
  '  LD (TOTAL),DE', '  CALL SHOW', '  RET', 'SHOW: LD C,02',
  '  LD A,(TOTAL)', '  ADD A,30', '  LD E,A', '  JP 0005',
  'TABLE: DB 1,2,3', 'TOTAL: DW 0',
];


for (const [lines, size] of [[19, 38], [192, 326], [833, 1560]]) {
  test('sum a table and pass the same ' + size + ' bytes between TEA and TBUG', () => {
    const image = card(), disk = volume(image, 'A');
    const source = [...sum];
    const program = [...Buffer.from('21210106031100007e835f2310faed532401cd1601c90e023a2401c6305fc305000102030000', 'hex')];
    // Extend the tail with recognisable bytes across record and page boundaries.
    while (source.length < lines) {
      const value = source.length & 255;
      if (size - program.length > lines - source.length) {
        source.push('  LD A,' + value.toString(16).padStart(2, '0').toUpperCase());
        program.push(0x3e, value);
      } else {
        source.push('  NOP');
        program.push(0);
      }
    }
    const expected = Buffer.from(program);
    assert.equal(expected.length, size);
    writeProject(disk, (_, add) => source.forEach(add));
    const stale = Buffer.alloc(128, 0x76); // HALT at entry if loaded.
    disk.write('HELLO.COM', stale);
    const m = machine(image);
    const root = owner(m), shellBase = m.read(root + 8) << 8;
    const target = () => bytes(m, 256, size);
    const entries = new Map(['TEA', 'TBUG'].map(tool => {
      const file = Buffer.from(disk.read(tool + '.SVC'));
      return [root - Math.ceil(file.readUInt16LE(6) / 256) * 256 + file.readUInt16LE(36), tool];
    }));
    const step = m.step.bind(m), write = m.cpu.hardware.memWrite;
    let writes = 0, departing;
    const visits = [];
    m.cpu.hardware.memWrite = (addr, value) => {
      if (addr >= 256 && addr < 256 + size) writes++;
      return write(addr, value);
    };
    m.step = () => {
      if (m.pc === shellBase + s.SUPPOP) {
        departing = target();
        writes = 0;
      }
      const tool = entries.get(m.pc);
      // TEA also executes at TBUG’s entry address while committing an edit.
      if (tool && (m.pc & 0xff00) === owner(m)) {
        assert.equal(name(m), tool);
        if (departing) {
          assert.equal(writes, 0, 'SHELL wrote into the project between tools');
          assert.deepEqual(target(), departing);
        }
        visits.push([tool, departing && word(m, 0x124)]);
        writes = 0;
      }
      return step();
    };
    const delay = size > 1000 ? 45_000_000 : 20_000_000;
    m.type('LIVE HELLO.ENV\r');
    wait(m, delay);
    assert.equal(name(m), 'TEA');
    assert.deepEqual(target(), expected);
    for (const count of [3, 2]) {
      if (count === 2) {
        press(m, 10); // Edit COUNT EQU 0003.
        press(m, 8);
        press(m, 21);
        press(m, 3, undefined, 3_000_000);
        assert.match(rows(m), /COUNT EQU 0002/);
        expected[4] = 2; // F5 reconciles references.
      }
      press(m, 24, 2, delay);
      assert.equal(name(m), 'TBUG', rows(m));
      assert.equal(word(m, session + 100), 256 + size);
      assert.equal(writes, 0, 'debugger rewrote the program on entry');
      assert.deepEqual(target(), expected);
      assert.match(rows(m), /0100>LD HL,TABLE/);
      press(m, 27, 2); // Step into LD HL,TABLE.
      assert.equal(m.read(0x104), count);
      assert.match(rows(m), /0103>LD B,COUNT/);
      press(m, 24, 2, 3_000_000);
      assert.match(rows(m), /Program ended/);
      const result = count === 3 ? 6 : 3;
      assert.ok(m.text().endsWith(String(result)));
      const ran = Buffer.from(expected);
      ran[36] = result;
      assert.deepEqual(target(), ran);
      press(m, 21, 2, delay);
      assert.equal(name(m), 'TEA');
      assert.deepEqual(departing, ran);
      assert.match(rows(m), /Keep RAM data/, rows(m));
      assert.equal(writes, 0);
      assert.deepEqual(target(), ran);
      press(m, 49, undefined, delay); // N restores the saved project.
      assert.ok(writes > 0);
      assert.deepEqual(target(), expected);
    }
    assert.deepEqual(visits, [['TEA', undefined], ['TBUG', 0], ['TEA', 6], ['TBUG', 0], ['TEA', 3]]);
    press(m, 52, 1, delay);
    m.runUntil(() => m.ready(), 30_000_000, 'quit');
    assert.equal(owner(m), root);
    assert.deepEqual(m.violations, []);
    assert.deepEqual(Buffer.from(disk.read('HELLO.COM')), stale);

    // Reboot from this card, with none of the old machine's RAM.
    const fresh = machine(image);
    fresh.type('LIVE HELLO.ENV\r');
    wait(fresh, delay);
    assert.match(rows(fresh), /COUNT EQU 0002/);
    assert.deepEqual(bytes(fresh, 256, size), expected);
    assert.deepEqual(fresh.violations, []);
  });
}

test('leave a stopped CALL for TEA and verify the next F5 starts afresh', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => sum.forEach(add));
  const path = join(dirname(cardPath), 'sum.img');
  writeFileSync(path, image);
  const m = machine(new Uint8Array(readFileSync(path))), root = owner(m);
  const original = word(m, 6);
  open(m);
  const saved = bytes(m, 256, 38);
  press(m, 24, 2, 20_000_000);
  for (let i = 0; i < 19; i++) press(m, 27, 2);
  assert.ok(rows(m).includes('0112>CALL SHOW'));
  assert.equal(word(m, 0x124), 6);
  press(m, 27, 2);
  assert.match(rows(m), /0116>LD C,02/);
  assert.equal(word(m, 0x5ff9), 0x115, 'CALL return address on guest stack');
  press(m, 21, 2, 20_000_000);
  assert.equal(name(m), 'TEA');
  assert.match(rows(m), /Keep RAM data/, rows(m));
  assert.equal(word(m, 0x124), 6);
  press(m, 60, undefined, 4_000_000); // Adopt the result.
  saved[36] = 6;
  assert.deepEqual(bytes(m, 256, 38), saved);
  press(m, 24, 2, 20_000_000);
  assert.match(rows(m), /0100>LD HL,TABLE/);
  assert.deepEqual(bytes(m, 256, 38), saved);
  press(m, 24, 2, 3_000_000);
  assert.match(rows(m), /Program ended/);
  assert.ok(m.text().endsWith('6'));
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /COUNT EQU 0003/); // No change, no question.
  press(m, 10);
  press(m, 8);
  press(m, 21);
  press(m, 3, undefined, 3_000_000);
  press(m, 24, 2, 20_000_000);
  assert.equal(m.read(0x104), 2);
  assert.equal(word(m, 0x124), 6);
  press(m, 24, 2, 3_000_000);
  assert.ok(m.text().endsWith('63'));
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM data/);
  press(m, 60, undefined, 4_000_000);
  assert.equal(word(m, 0x124), 3);
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'editor quit');
  open(m);
  assert.equal(word(m, 0x124), 3);
  assert.match(rows(m), /COUNT EQU 0002/);
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'editor quit');
  assert.equal(owner(m), root);
  assert.equal(word(m, 6), original);
  assert.deepEqual(m.violations, []);
});

test('adopt a changed counter, edit, increment again and recover it after reboot', () => {
  const image = card(), disk = volume(image, 'A');
  // The two bytes of VALUE straddle a record boundary.
  // Their sum stays constant. A checksum alone cannot detect this change.
  writeProject(disk, (_, add) => {
    for (const line of ['  LD HL,VALUE', '  INC (HL)', '  INC HL', '  DEC (HL)', '  RET']) add(line);
    for (let i = 0; i < 120; i++) add('  NOP');
    add('VALUE: DB 0,9');
  });
  const m = machine(image), root = owner(m);
  const counter = () => [...bytes(m, 0x17f, 2)];
  const top = root - 45 * 256 - 6740 + 129 + 2 + 128;
  let depth = 0;
  const step = m.step.bind(m);
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (sp >= top - 128 && sp < top) depth = Math.max(depth, top - sp);
    return step();
  };
  open(m);
  assert.deepEqual(counter(), [0, 9]);
  for (const run of [1, 2]) {
    press(m, 24, 2, 20_000_000);
    assert.equal(name(m), 'TBUG');
    assert.deepEqual(counter(), [run - 1, 10 - run]);
    const saved = Buffer.from(disk.read('HELLO.TEA'));
    press(m, 24, 2, 3_000_000);
    assert.match(rows(m), /Program ended/);
    press(m, 21, 2, 20_000_000);
    assert.match(rows(m), /Keep RAM data\? Y\/N  N reload     Q quit/);
    assert.deepEqual(counter(), [run, 9 - run]);
    press(m, 60, undefined, 6_000_000);
    assert.equal(name(m), 'TEA');
    assert.deepEqual(counter(), [run, 9 - run]);
    assert.deepEqual(Buffer.from(disk.read('HELLO.TEA')), saved);
    if (run === 1) {
      // Replace a padding NOP with DAA via the real editor.
      for (let i = 0; i < 5; i++) press(m, 4);
      press(m, 23, 2); // F4 shows addresses.
      assert.match(rows(m), /0107>NOP/);
      press(m, 23, 2);
      press(m, 10);
      for (let i = 0; i < 3; i++) press(m, 8);
      press(m, 39, 0);
      press(m, 6);
      press(m, 3, undefined, 3_000_000);
      assert.equal(m.read(0x107), 0x27, rows(m));
    }
  }
  press(m, 52, 1, 20_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'save adopted data and quit');
  assert.equal(owner(m), root);
  assert.deepEqual(m.violations, []);
  const fresh = machine(image);
  open(fresh);
  assert.equal(fresh.read(0x107), 0x27);
  assert.deepEqual([...bytes(fresh, 0x17f, 2)], [2, 7]);
  assert.deepEqual(fresh.violations, []);
  assert.ok(depth > 0 && depth < 128);
  console.log({ counterStack: depth });
});

test('changed code and symbolic data cannot be adopted as literal values', () => {
  for (const last of ['ITEM: NOP', 'ITEM: DW START']) {
    const image = card(), disk = volume(image, 'A');
    writeProject(disk, (_, add) => {
      for (const line of ['START: LD HL,ITEM', '  INC (HL)', '  RET', last]) add(line);
    });
    const m = machine(image), root = owner(m);
    open(m);
    press(m, 24, 2, 20_000_000);
    const saved = Buffer.from(disk.read('HELLO.TEA'));
    press(m, 24, 2, 3_000_000);
    assert.equal(m.read(0x105), 1);
    press(m, 21, 2, 20_000_000);
    assert.match(rows(m), /Code or refs changed/);
    press(m, 60); // Y must not open an inconsistent project.
    assert.match(rows(m), /Code or refs changed/);
    press(m, 52);
    m.runUntil(() => m.ready(), 30_000_000, 'leave changed code');
    assert.equal(owner(m), root);
    assert.doesNotMatch(m.text(), /LIVE failed/);
    assert.deepEqual(Buffer.from(disk.read('HELLO.TEA')), saved);
    assert.deepEqual(m.violations, []);
  }
});

test('a mismatched return length or damaged saved record cannot replace RAM', () => {
  for (const fault of ['length', 'checksum', 'short']) {
    const image = card(), disk = volume(image, 'A');
    const file = Buffer.from(disk.read('HELLO.TEA'));
    if (fault === 'checksum') file[128] ^= 1;
    disk.write('HELLO.TEA', fault === 'short' ? file.subarray(0, 128) : file);
    const m = machine(image), root = owner(m);
    // Inject the returning context at the public managed entry, after
    // LIVE has initialised its empty session. No emulator disk cache edits.
    const svc = Buffer.from(disk.read('TEA.SVC'));
    const entry = root - 45 * 256 + svc.readUInt16LE(36);
    const step = m.step.bind(m);
    let injected = false;
    m.step = () => {
      if (m.pc === entry) {
        injected = true;
        m.write(session + 100, fault === 'length' ? 10 : 9);
        m.write(session + 101, 1);
        m.write(0x100, 0x55);
      }
      return step();
    };
    assert.match(m.command('LIVE HELLO.ENV'), /LIVE failed/);
    assert.ok(injected);
    assert.equal(m.read(0x100), 0x55);
    assert.equal(owner(m), root);
    assert.deepEqual(m.violations, []);
  }
});

test('the final byte of a full managed project can change and be adopted', () => {
  const image = card();
  writeProject(volume(image, 'A'), p => {
    const lines = Array.from({ length: 0x5e00 / 16 }, () => ({ kind: 1, bytes: Array(16).fill(0x41) }));
    // LD HL,5EFFh / INC (HL) / RET.
    lines[0].bytes.splice(0, 5, 0x21, 0xff, 0x5e, 0x34, 0xc9);
    p.replace(0, 0, lines);
  });
  const m = machine(image);
  m.write(0x5f00, 0xa5);
  m.type('LIVE HELLO.ENV\r');
  const ready = () => rows(m).includes('>DB');
  m.runUntil(ready, 300_000_000, 'full project');
  wait(m, 500_000);
  press(m, 24, 2);
  m.runUntil(() => rows(m).includes('0100>LD HL'), 300_000_000, 'debugger');
  wait(m, 2_000_000);
  assert.equal(word(m, session + 100), 0x5f00);
  press(m, 24, 2, 3_000_000);
  assert.match(rows(m), /Program ended/);
  assert.equal(m.read(0x5eff), 0x42);
  press(m, 21, 2);
  m.runUntil(() => rows(m).includes('Keep RAM data'), 300_000_000, 'last byte comparison');
  wait(m, 500_000);
  press(m, 60);
  m.runUntil(ready, 300_000_000, 'adopt last byte');
  assert.equal(m.read(0x5eff), 0x42);
  assert.equal(m.read(0x5f00), 0xa5);
  assert.deepEqual(m.violations, []);
});

test('resume SHOW on the suspended stack, then refuse resume after termination', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => sum.forEach(add));
  const m = machine(image), root = owner(m);
  open(m);
  press(m, 24, 2, 20_000_000);
  for (let i = 0; i < 20; i++) press(m, 27, 2);
  assert.match(rows(m), /0116>LD C,02/);
  const frame = bytes(m, 0x5ff9, 4);
  assert.equal(word(m, 0x5ff9), 0x115);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM data/);
  assert.equal(word(m, 0x6100), 0x116);
  assert.equal(word(m, 0x6102), 0x5ff9);
  assert.equal(m.read(session + 55), 'S'.charCodeAt(0));
  press(m, 60, undefined, 4_000_000);
  assert.match(rows(m), /F6 resume/);
  press(m, 25, 2, 20_000_000);
  assert.equal(name(m), 'TBUG');
  assert.match(rows(m), /0116>LD C,02/);
  assert.deepEqual(bytes(m, 0x5ff9, 4), frame);
  assert.equal(word(m, 0x124), 6);
  press(m, 24, 2, 3_000_000);
  assert.ok(m.text().endsWith('6'));
  assert.match(rows(m), /Program ended/);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM data/);
  press(m, 60, undefined, 4_000_000);
  press(m, 25, 2);
  assert.match(rows(m), /No stop/);
  press(m, 10);
  press(m, 8);
  press(m, 21);
  press(m, 3, undefined, 3_000_000);
  press(m, 24, 2, 20_000_000);
  press(m, 27, 2);
  assert.match(rows(m), /0103>LD B,COUNT/);
  press(m, 24, 2, 3_000_000);
  assert.ok(m.text().endsWith('63'));
  press(m, 21, 2, 20_000_000);
  press(m, 60, undefined, 4_000_000);
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'quit');
  assert.equal(owner(m), root);
  assert.deepEqual(m.violations, []);
  const fresh = machine(image);
  open(fresh);
  assert.match(rows(fresh), /COUNT EQU 0002/);
  assert.equal(word(fresh, 0x124), 3);
  assert.deepEqual(fresh.violations, []);
});

test('resume matches uninterrupted execution for both banks, flags, DMA and page zero', () => {
  const calls = [
    'LD DE,0400', 'LD C,1A', 'CALL 0005',
    'LD E,01', 'LD C,20', 'CALL 0005',
    'LD E,0FF', 'LD C,2D', 'CALL 0005',
  ];
  const setup = [
    'LD A,55', 'LD (0080),A', 'LD (005C),A', 'LD I,A',
    'LD BC,1234', 'LD DE,2345', 'LD HL,3456', 'XOR A', 'INC A',
    "EX AF,AF'", 'EXX', 'LD BC,4567', 'LD DE,5678', 'LD HL,6789',
    'LD IX,789A', 'LD IY,2345', 'LD A,42', 'SCF', 'EI', 'NOP',
  ];
  function run(switchTools) {
    const image = card();
    writeProject(volume(image, 'A'), (_, add) => {
      for (const line of [...calls, ...setup, 'RET']) add('  ' + line);
    });
    const m = machine(image), root = owner(m);
    open(m);
    press(m, 24, 2, 20_000_000);
    assert.equal(name(m), 'TBUG', rows(m));
    const pc = word(m, session + 100) - 1;
    for (const line of [...calls, ...setup]) press(m, line === 'CALL 0005' ? 26 : 27, 2);
    assert.match(rows(m), />RET/, rows(m));
    const args = bytes(m, 0x5c, 164);
    assert.equal(m.read(0x80), 0x55);
    assert.equal(m.read(m.sym('USERNO')), 1);
    if (switchTools) {
      press(m, 21, 2, 20_000_000);
      assert.equal(name(m), 'TEA');
      assert.equal(m.read(m.sym('USERNO')), 0);
      assert.equal(m.read(m.sym('ERRMODE')), 0);
      assert.equal(word(m, 0x6100), pc);
      press(m, 25, 2, 20_000_000);
      assert.equal(name(m), 'TBUG', rows(m));
      assert.match(rows(m), />RET/);
      assert.deepEqual(bytes(m, 0x5c, 164), args);
    }
    assert.equal(word(m, m.sym('CURDMA')), 0x400);
    assert.equal(m.read(m.sym('USERNO')), 1);
    assert.equal(m.read(m.sym('ERRMODE')), 255);
    const step = m.step.bind(m);
    let atReturn;
    m.step = () => {
      if (m.pc === pc) {
        const { r, cycle_counter, ...state } = m.cpu.captureCpuState();
        atReturn = state;
      }
      return step();
    };
    press(m, 24, 2, 3_000_000);
    assert.match(rows(m), /Program ended/);
    assert.ok(atReturn);
    assert.deepEqual([atReturn.b, atReturn.b_prime, atReturn.ix, atReturn.iy, atReturn.i],
      [0x45, 0x12, 0x789a, 0x2345, 0x55]);
    assert.ok(atReturn.iff1);
    press(m, 52);
    press(m, 60);
    m.runUntil(() => m.ready(), 30_000_000, 'return to SHELL');
    assert.equal(owner(m), root);
    assert.equal(m.read(m.sym('USERNO')), 0);
    assert.equal(m.read(m.sym('ERRMODE')), 0);
    assert.deepEqual(m.violations, []);
    return atReturn;
  }
  const control = run(false);
  assert.deepEqual(run(true), control);
});

test('a patch to an executed instruction leaves the stopped register alone', () => {
  const m = machine(card());
  open(m);
  press(m, 25, 2);
  assert.match(rows(m), /No stop/);
  press(m, 24, 2, 20_000_000);
  press(m, 27, 2);
  assert.match(rows(m), /0102>LD E,A/);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /F6 resume/);
  edit(m, 2);
  assert.match(rows(m), /Patched/);
  press(m, 25, 2);
  assert.equal(name(m), 'TEA');
  assert.match(rows(m), /Ctrl\+S F6/);
  press(m, 54, 1, 12_000_000);
  assert.match(rows(m), /F6 resume/);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0102>LD E,A/);
  press(m, 24, 2, 3_000_000);
  assert.ok(m.text().endsWith('A'));
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /LD A,42/);
  assert.deepEqual(m.violations, []);
});

test('choosing the saved image invalidates a stop with modified data', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['  LD HL,ITEM', '  INC (HL)', '  RET', 'ITEM: DB 0']) add(line);
  });
  const m = machine(image);
  open(m);
  press(m, 24, 2, 20_000_000);
  press(m, 27, 2);
  press(m, 27, 2);
  assert.equal(m.read(0x105), 1);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM data/);
  press(m, 49, undefined, 4_000_000);
  assert.equal(m.read(0x105), 0);
  press(m, 25, 2);
  assert.match(rows(m), /No stop/);
  assert.equal(name(m), 'TEA');
  assert.deepEqual(m.violations, []);
});

test('refuse an invalid resume before writing vectors, then open a clean session', () => {
  // The saved PC cannot point at the exclusive end. SP must leave room
  // below and cannot start inside the debugger return word.
  for (const [at, val] of [[0x6100, 0x109], [0x6102, 0x5f3f], [0x6102, 0x5ffc],
    [0x6119, 0x00], [0x611f, 0x108], [0x5ffb, 0x100]]) {
    const m = machine(card()), root = owner(m);
    const rst = bytes(m, 0x30, 3), original = word(m, 6);
    open(m);
    press(m, 24, 2, 20_000_000);
    press(m, 27, 2);
    press(m, 21, 2, 20_000_000);
    assert.match(rows(m), /F6 resume/);
    m.write(at, val & 255);
    m.write(at + 1, val >> 8);
    press(m, 25, 2, 20_000_000);
    m.runUntil(() => m.ready(), 30_000_000, 'failed resume');
    assert.match(m.text(), /LIVE failed/);
    assert.equal(owner(m), root);
    assert.deepEqual(bytes(m, 0x30, 3), rst);
    assert.equal(word(m, 6), original);
    open(m);
    press(m, 25, 2);
    assert.match(rows(m), /No stop/);
    assert.deepEqual(m.violations, []);
  }
});

test('SHELL refuses a v1 tool and an old context cannot enter a v2 tool', () => {
  for (const old of ['record', 'context']) {
    const image = card(), disk = volume(image, 'A');
    const svc = Buffer.from(disk.read('TEA.SVC'));
    if (old === 'record') {
      svc[35] = 1;
      disk.write('TEA.SVC', svc);
    }
    const m = machine(image), root = owner(m);
    const entry = root - 45 * 256 + svc.readUInt16LE(36);
    const step = m.step.bind(m);
    let entered = false;
    m.step = () => {
      if (m.pc === entry && (m.pc & 0xff00) === owner(m)) {
        entered = true;
        assert.equal(word(m, session), 0x6200);
        if (old === 'context') m.write(session + 1, 0x61);
      }
      return step();
    };
    assert.match(m.command('LIVE HELLO.ENV'), /LIVE failed/);
    assert.equal(entered, old === 'context');
    assert.equal(owner(m), root);
    assert.deepEqual(m.violations, []);
  }
});

test('patch an immediate at the stopped PC halfway through ten iterations', () => {
  const image = card(), disk = volume(image, 'A');
  writeProject(disk, (_, add) => {
    for (const line of ['  LD B,0A', 'LOOP: PUSH BC', '  LD A,41', '  LD E,A',
      '  LD C,02', '  CALL 0005', '  POP BC', '  DJNZ LOOP', '  RET']) add(line);
  });
  const path = join(dirname(cardPath), 'patch.img');
  writeFileSync(path, image);
  const m = machine(image), root = owner(m);
  open(m);
  const original = bytes(m, 0x100, 15);
  press(m, 24, 2, 20_000_000);
  press(m, 27, 2);
  for (let i = 0; i < 5; i++) {
    for (const key of [27, 27, 27, 27, 26, 27, 27]) press(m, key, 2);
  }
  press(m, 27, 2); // PUSH BC on iteration six.
  assert.match(rows(m), /0103>LD A,41/);
  assert.ok(m.text().endsWith('AAAAA'), m.text());
  const frame = bytes(m, 0x5ff9, 4);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /F6 resume/);
  assert.equal(word(m, 0x6100), 0x103);
  assert.equal(m.read(0x6107), 5);
  press(m, 4);
  press(m, 4);
  press(m, 23, 2); // F4 shows addresses.
  assert.match(rows(m), /0103>LD A,41/);
  press(m, 23, 2);
  press(m, 10);
  press(m, 8);
  press(m, 21);
  press(m, 3, undefined, 3_000_000);
  assert.match(rows(m), /Patched/);
  original[4] = 0x42;
  assert.deepEqual(bytes(m, 0x100, 15), original);
  press(m, 54, 1, 12_000_000);
  assert.match(rows(m), /F6 resume/);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0103>LD A,42/);
  assert.deepEqual(bytes(m, 0x5ff9, 4), frame);
  press(m, 24, 2, 3_000_000);
  assert.match(rows(m), /Program ended/);
  assert.ok(m.text().endsWith('AAAAABBBBB'), m.text());
  press(m, 52);
  press(m, 60);
  m.runUntil(() => m.ready(), 30_000_000, 'quit');
  assert.equal(owner(m), root);
  assert.deepEqual(m.violations, []);
  const fresh = machine(image);
  open(fresh);
  assert.deepEqual(bytes(fresh, 0x100, 15), original);
});

test('end-run warning precedes mutations and N preserves the stopped program', () => {
  const image = card(), disk = volume(image, 'A');
  writeProject(disk, (_, add) => {
    for (const line of ['  LD A,41', 'SHOW: LD E,A', '  RET', '  JP SHOW']) add(line);
  });
  const m = machine(image);
  open(m);
  press(m, 24, 2, 20_000_000);
  press(m, 27, 2);
  press(m, 21, 2, 20_000_000);
  const original = bytes(m, 0x100, 9), stop = bytes(m, 0x6100, 197);
  const files = () => ['TEA', 'LIN', 'REF', 'SYM'].map(ext => Buffer.from(disk.read('HELLO.' + ext)));
  const saved = files();
  const longerInstruction = () => {
    press(m, 10);
    for (let i = 0; i < 4; i++) press(m, 8);
    press(m, 37, 0); // LD BC,41 is one byte longer.
    press(m, 38, 0);
    for (const key of [15, 23, 20, 3]) press(m, key);
  };
  const insert = () => {
    press(m, 10, 1);
    press(m, 39, 0);
    press(m, 6); // Complete DAA.
    press(m, 3);
  };
  for (const action of [longerInstruction, insert, ...[60, 59, 57].map(key => () => press(m, key, 1))]) {
    action();
    assert.match(rows(m), /End run\? Y\/N/);
    assert.deepEqual(bytes(m, 0x100, 9), original);
    press(m, 49);
    press(m, 23, 2); // F4 shows addresses.
    assert.match(rows(m), /0100>LD A,41/);
    press(m, 23, 2);
    assert.deepEqual(bytes(m, 0x100, 9), original);
    assert.deepEqual(bytes(m, 0x6100, 197), stop);
    assert.deepEqual(files(), saved);
  }
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0102>LD E,A/);
  press(m, 21, 2, 20_000_000);
  longerInstruction();
  assert.match(rows(m), /End run\? Y\/N/);
  press(m, 60, undefined, 3_000_000);
  press(m, 23, 2); // F4 shows addresses.
  assert.match(rows(m), /0100>LD BC,0041/);
  press(m, 23, 2);
  press(m, 25, 2);
  assert.match(rows(m), /No stop/);
  press(m, 24, 2, 20_000_000);
  assert.match(rows(m), /0100>LD BC,0041/);
  assert.equal(word(m, 0x106), 0x103); // JP SHOW follows the moved label.
  assert.deepEqual(m.violations, []);
});

test('same-size changes allow references but resume needs a fault-free save', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['  LD HL,1234', '  CP 41', '  LD SP,5FFB', '  DB 3E,41',
      'HERE: LD A,41', '  LD HL,HERE', '  RET']) add(line);
  });
  const m = machine(image);
  open(m);
  press(m, 24, 2, 20_000_000);
  press(m, 21, 2, 20_000_000);
  const changeDigit = () => {
    press(m, 10);
    press(m, 8);
    press(m, 21);
    press(m, 4, undefined, 3_000_000);
  };
  changeDigit();
  assert.match(rows(m), /Patched/);
  assert.equal(word(m, 0x101), 0x1232);
  changeDigit();
  assert.match(rows(m), /Patched/);
  assert.equal(m.read(0x104), 0x42);
  changeDigit(); // LD SP,5FF2.
  assert.match(rows(m), /Patched/);
  changeDigit(); // DB data resembling LD A,n.
  assert.match(rows(m), /End run\? Y\/N/);
  press(m, 12);
  press(m, 4);
  changeDigit(); // HERE: LD A,42 retains the label.
  assert.match(rows(m), /Patched/);
  assert.equal(m.read(0x10b), 0x42);
  changeDigit(); // LD HL,HER2 refers to an undefined symbol.
  assert.match(rows(m), /Patched/);
  press(m, 54, 1, 12_000_000);
  assert.match(rows(m), /1 faults/);
  press(m, 25, 2);
  assert.equal(name(m), 'TEA');
  assert.match(rows(m), /Ctrl\+S/);
  press(m, 3);
  press(m, 10);
  press(m, 8);
  press(m, 40, 0); // Restore HERE.
  press(m, 3, undefined, 3_000_000);
  press(m, 54, 1, 12_000_000);
  assert.match(rows(m), /F6 resume/);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0100>LD HL,1232/);
  assert.deepEqual(m.violations, []);
});

test('swap POP for PUSH on a labelled line and execute it on the original stack', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['HEAD: POP BC', '  POP DE', '  RET', '  JP HEAD']) add(line);
  });
  const m = machine(image);
  open(m);
  press(m, 24, 2, 20_000_000);
  assert.match(rows(m), /0100>POP BC/);
  const exit = word(m, 0x5ffb);
  press(m, 21, 2, 20_000_000);
  press(m, 10);
  for (let i = 0; i < 9; i++) press(m, 8);
  for (const key of [59, 29, 13, 51, 50, 51, 13, 37, 38]) press(m, key, key > 29 ? 0 : undefined);
  press(m, 3); // HEAX: POP BC changes only the name.
  assert.match(rows(m), /End run\? Y\/N/);
  press(m, 49);
  assert.match(rows(m), /HEAD:/);
  press(m, 10);
  for (let i = 0; i < 6; i++) press(m, 8);
  for (const key of [51, 56, 54, 43, 13, 37, 38]) press(m, key, key === 13 ? undefined : 0);
  press(m, 3, undefined, 3_000_000);
  assert.match(rows(m), /Patched/);
  assert.equal(m.read(0x100), 0xc5);
  assert.equal(word(m, 0x6102), 0x5ffb);
  press(m, 54, 1, 12_000_000);
  assert.match(rows(m), /F6 resume/);
  assert.equal(word(m, 0x104), 0x100); // JP HEAD still resolves.
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0100>PUSH BC/);
  press(m, 27, 2);
  assert.match(rows(m), /0101>POP DE/);
  assert.equal(word(m, 0x5ff9), 0);
  assert.equal(word(m, 0x5ffb), exit);
  press(m, 24, 2, 3_000_000);
  assert.match(rows(m), /Program ended/);
  assert.deepEqual(m.violations, []);
});

test('TEA source view, addresses and selection survive a debugger round trip', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['START: LD A,41', '  LD E,A', '  RET']) add(line);
  });
  const m = machine(image);
  open(m);
  const code = bytes(m, 256, 4);
  const display = () => rows(m).match(/.{20}/g).map(row => row.trimEnd());
  assert.deepEqual(display(), [' ORG 0100', 'START:', '>LD A,41', ' LD E,A']);
  press(m, 23, 2);
  assert.deepEqual(display(), [' 0100 START:', ' 0100>LD A,41', ' 0102 LD E,A', ' 0103 RET']);
  press(m, 4, 0); // Shift+Down marks both lines.
  press(m, 23, 2);
  assert.deepEqual(display(), ['START:', '*LD A,41', '+LD E,A', ' RET']);
  press(m, 23, 2);
  assert.match(rows(m), /\*0102>LD E,A/);
  press(m, 24, 2, 20_000_000);
  assert.equal(name(m), 'TBUG');
  assert.match(rows(m), /0100>LD A,41/);
  press(m, 21, 2, 20_000_000);
  assert.equal(name(m), 'TEA');
  assert.match(rows(m), /0102>LD E,A/);
  assert.match(rows(m), /F6 resume/);
  press(m, 23, 2);
  assert.match(rows(m), />LD E,A/);
  assert.deepEqual(bytes(m, 256, 4), code);
  press(m, 23, 2);
  press(m, 52, 1, 12_000_000);
  m.runUntil(() => m.ready(), 30_000_000, 'editor quit');
  open(m);
  assert.equal(display()[0], ' ORG 0100');
  assert.equal(display()[1], 'START:');
  assert.deepEqual(m.violations, []);
});

test('editing and Find keep the cursor inside their own fields in both views', () => {
  const m = machine(card());
  open(m);
  const lcd = m.tec1g.state.lcdCtrl;
  for (const width of [19, 14]) {
    press(m, 10, 1); // Insert before the first line.
    assert.equal(lcd.lcdAddr, 0x80 + 20 - width);
    for (let i = 0; i < width - 1; i++) press(m, 20);
    assert.equal(lcd.lcdAddr, 0x80 + 19);
    press(m, 21);
    assert.equal(lcd.lcdAddr, 0x80 + 19);
    assert.equal(rows(m).slice(20 - width, 20), '1'.repeat(width - 2) + '2 ');
    const before = rows(m);
    press(m, 23, 2); // F4 is ignored during entry.
    assert.equal(rows(m), before);
    press(m, 12);
    press(m, 41, 1); // Ctrl+F uses its own six-cell prefix.
    press(m, 20);
    assert.equal(lcd.lcdAddr, 0x80 + 0x54 + 7);
    press(m, 12);
    press(m, 23, 2);
  }
  assert.equal(m.read(0x100), 0x3e);
  assert.deepEqual(m.violations, []);
});

test('source navigation selects equates, attached operations and standalone labels', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['COUNT EQU 3', 'START: LD B,COUNT', 'MID:', '  RET', 'DATA: DB 01', '  DW START']) add(line);
  });
  const m = machine(image);
  open(m);
  const display = () => rows(m).match(/.{20}/g).map(row => row.trimEnd());
  const code = bytes(m, 256, 6);
  assert.deepEqual(display(), [' ORG 0100', '>COUNT EQU 0003', 'START:', ' LD B,COUNT']);
  press(m, 4);
  assert.deepEqual(display(), [' COUNT EQU 0003', 'START:', '>LD B,COUNT', 'MID:']);
  press(m, 10);
  assert.match(rows(m), />START: LD B,COUNT/);
  press(m, 12);
  press(m, 4);
  assert.equal(display()[3], 'MID:'.padEnd(19) + '>');
  press(m, 4);
  assert.ok(display().includes('>RET'));
  press(m, 4);
  assert.deepEqual(display().slice(-2), ['DATA:', '>DB 01']);
  press(m, 4);
  assert.ok(display().includes('>DW START'));
  press(m, 3);
  assert.ok(display().includes('>DB 01'));
  press(m, 41, 1); // Find START.
  for (const key of [54, 55, 36, 53, 55]) press(m, key, 0);
  press(m, 10);
  assert.ok(display().includes('START:'));
  assert.ok(display().includes('>LD B,COUNT'));
  press(m, 3);
  assert.equal(display()[1], '>COUNT EQU 0003');
  assert.deepEqual(bytes(m, 256, 6), code);
  assert.deepEqual(m.violations, []);
});

test('scrolling a labelled data row leaves the whole label and the cursor in place', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    add('TABLE: DB 01,02,03,04,05,06,07,08');
    add('  RET');
  });
  const m = machine(image);
  open(m);
  const display = () => rows(m).match(/.{20}/g).map(row => row.trimEnd());
  const first = display();
  assert.equal(first[1], 'TABLE:');
  assert.equal(first[2], '>DB 01,02,03,04,05,~');
  press(m, 6);
  assert.equal(display()[1], 'TABLE:');
  assert.match(display()[2], /^>1,02,/);
  press(m, 5);
  assert.deepEqual(display(), first);
  press(m, 23, 2);
  press(m, 6);
  assert.equal(display()[0], ' 0100 TABLE:');
  assert.match(display()[1], /^ 0100>1,02,/);
  press(m, 23, 2);
  assert.deepEqual(display(), first);
  press(m, 4, 0);
  press(m, 38, 1, 4_000_000);
  const clip = Buffer.from(volume(image, 'A').read('TEA.CLP')).toString('latin1').split('\x1a')[0];
  assert.equal(clip, 'TABLE: DB 01,02,03,04,05,06,07,08\r\nRET\r\n');
  assert.deepEqual(m.violations, []);
});

// The complete Mark program before the operand edit and NOP insertion.
// No TBG or COM. A misleading standalone .BRK must stay untouched.
const greeting = [
  '  LD A,03', '  LD (LEFT),A', 'AGAIN: LD A,(LEFT)', '  OR A',
  '  JR Z,DONE', '  LD DE,MSG', '  LD C,09', '  CALL 0005', '  LD HL,LEFT',
  '  DEC (HL)', '  JR AGAIN', 'DONE: RET', 'LEFT: DB 00',
  'MSG: DB 48,65,6C,6C,6F,2C,20', '  DB 4D,61,72,6B,21,0D,0A,24',
];

function greetCard() {
  const image = card(), disk = volume(image, 'A');
  writeProject(disk, (_, add) => greeting.forEach(add));
  for (const ext of ['ENV', 'TEA', 'LIN', 'REF', 'SYM']) {
    disk.write('GREET.' + ext, disk.read('HELLO.' + ext));
  }
  disk.write('GREET.BRK', Buffer.from([0x42, 1, 0x80, 1, 2, 1]));
  return image;
}

function debugGreet(image) {
  const m = machine(image);
  m.type('LIVE GREET.ENV\r');
  wait(m, 20_000_000);
  assert.equal(name(m), 'TEA');
  press(m, 24, 2, 20_000_000);
  assert.equal(name(m), 'TBUG', rows(m));
  assert.match(rows(m), /0102 LD \(LEFT\),A/);
  return m;
}

function quitDebug(m, shift = false) {
  press(m, 52, shift ? 0 : undefined);
  assert.match(rows(m), /Quit TBUG/);
  press(m, 60);
  m.runUntil(() => m.ready(), 30_000_000, 'quit debugger');
  assert.deepEqual(m.violations, []);
}

test('GREET names, relative branches and data navigation follow live RAM', () => {
  const image = greetCard(), m = debugGreet(image);
  assert.match(rows(m), /AGAIN:/);
  press(m, 27, 2);
  press(m, 27, 2);
  assert.match(rows(m), /0105>LD A,\(LEFT\)/);
  press(m, 27, 2);
  assert.match(rows(m), /0109 JR Z,DONE/);
  press(m, 47); // L for Labels
  assert.match(rows(m), /0105>AGAIN/);
  assert.match(rows(m), /0119 DONE/);
  assert.match(rows(m), /011A LEFT/);
  press(m, 41); // Find L
  press(m, 47);
  press(m, 10);
  assert.match(rows(m), /011A>LEFT/);
  press(m, 10); // Memory at LEFT
  assert.match(rows(m), /0118 EC C9>03 48/);
  press(m, 12); // Back to Labels
  press(m, 38); // C for Code
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM/);
  press(m, 60, undefined, 4_000_000);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0108>OR A/);
  assert.match(rows(m), /0109 JR Z,DONE/);
  assert.equal(m.read(0x11a), 3);
  press(m, 24, 2, 4_000_000);
  assert.equal(m.text().match(/Hello, Mark!/g).length, 3);
  quitDebug(m);
});

test('GREET breakpoint survives F2, patch, F6 and a cold start, then Q saves removal', () => {
  const image = greetCard(), disk = volume(image, 'A'), brk = Buffer.from(disk.read('GREET.BRK'));
  const m = debugGreet(image);
  press(m, 47);
  press(m, 13); // Space on AGAIN
  assert.match(rows(m), /BP SET 0105/);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /F6 resume/);
  assert.equal(word(m, 0x6100), 0x100);
  function crc16(data) {
    let crc = 0;
    for (const byte of data) {
      crc ^= byte << 8;
      for (let i = 0; i < 8; ++i) crc = ((crc << 1) ^ (crc & 0x8000 ? 0x1021 : 0)) & 0xffff;
    }
    return crc;
  }
  const saved = Buffer.from(disk.read('GREET.LBP'));
  const count = Buffer.from(disk.read('GREET.TEA')).readUInt16LE(10);
  assert.equal(saved.readUInt16LE(4), 0x105);
  assert.equal(saved.readUInt16LE(20), crc16(disk.read('GREET.LIN').subarray(0, 4 * count)));
  assert.equal(saved.readUInt16LE(22), crc16(saved.subarray(0, 22)));
  press(m, 10);
  press(m, 8);
  press(m, 21);
  press(m, 3, undefined, 3_000_000);
  press(m, 54, 1, 12_000_000);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0100>LD A,02/);
  press(m, 24, 2, 2_000_000);
  assert.match(rows(m), /0105>LD A,\(LEFT\)/);
  assert.equal(m.read(0x11a), 2);
  quitDebug(m);
  const fresh = debugGreet(image);
  press(fresh, 24, 2, 2_000_000);
  assert.match(rows(fresh), /0105>LD A,\(LEFT\)/);
  press(fresh, 13);
  assert.match(rows(fresh), /BP REMOVED 0105/);
  quitDebug(fresh);
  assert.deepEqual(Buffer.from(disk.read('GREET.LBP')).subarray(4, 20), Buffer.alloc(16));
  assert.deepEqual(Buffer.from(disk.read('GREET.BRK')), brk);
  assert.deepEqual(disk.verify(), []);
});

// Inject just the documented handoff at the child entry. This permits
// corrupt files to reach TBUG without TEA repairing them on F5.
function debugOnly(image, target, budget = 20_000_000) {
  const disk = volume(image, 'A');
  disk.write('HELLO.ENV', Buffer.from('TBUG TEA'), { text: true });
  const m = machine(image), root = owner(m);
  const svc = Buffer.from(disk.read('TBUG.SVC'));
  const base = root - Math.ceil(svc.readUInt16LE(6) / 256) * 256;
  const entry = base + svc.readUInt16LE(36);
  const guard = base - 6656 - 1, stackTop = base + svc.readUInt16LE(6);
  m.type('LIVE HELLO.ENV\r');
  m.runUntil(() => m.pc === entry && owner(m) === base, 30_000_000, 'managed TBUG entry');
  const size = 0x100 + target.length;
  m.write(session + 100, size & 255);
  m.write(session + 101, size >> 8);
  target.forEach((b, i) => m.write(256 + i, b));
  m.write(guard, 0xa5);
  let depth = 0, reads = 0;
  const start = m.cycles, step = m.step.bind(m), bdos = m.sym('BENTRY');
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (sp >= stackTop - 256 && sp < stackTop) depth = Math.max(depth, stackTop - sp);
    if (m.pc === bdos && [20, 33].includes(m.cpu.cpu.c)) reads++;
    return step();
  };
  m.runUntil(() => rows(m).includes('TBUG Fn+2'), budget, 'managed first screen');
  const first = m.cycles - start;
  wait(m, 3_000_000);
  assert.deepEqual(bytes(m, 256, target.length), target);
  return { m, reads: () => reads, check() {
    assert.ok(depth > 0 && depth < 96, 'debugger stack ' + depth);
    assert.equal(m.read(guard), 0xa5);
    assert.deepEqual(m.violations, []);
    return { depth, reads, first };
  } };
}

function projectBytes(disk) {
  const data = Buffer.from(disk.read('HELLO.TEA'));
  return data.subarray(128, 128 + data.readUInt16LE(6));
}

test('GREET first display and local navigation reuse debugger caches', () => {
  const image = greetCard();
  const { m, check, reads } = debugOnly(image, projectBytes(volume(image, 'A')));
  assert.match(rows(m), /0102 LD \(LEFT\),A/);
  const initial = reads();
  press(m, 4);
  press(m, 3);
  assert.equal(reads(), initial);
  console.log({ greet: check() });
  quitDebug(m);
});

test('missing, damaged and stale TEA metadata leave numeric debugging usable', () => {
  for (const fault of ['missing', 'sum', 'line', 'slot', 'name', 'capacity', 'reference', 'same sum']) {
    const image = card(), disk = volume(image, 'A');
    writeProject(disk, (_, add) => sum.forEach(add));
    const target = projectBytes(disk);
    const change = (ext, alter) => {
      const file = 'HELLO.' + ext, data = Buffer.from(disk.read(file));
      alter(data);
      disk.write(file, data);
    };
    if (fault === 'missing') disk.erase('HELLO.SYM');
    if (fault === 'sum') change('TEA', d => d[20] ^= 1);
    if (fault === 'line') change('LIN', d => d[4]++);
    if (fault === 'slot') change('SYM', d => d[d.indexOf('TABLE   ') + 10]++);
    if (fault === 'name') change('SYM', d => d[d.indexOf('TABLE   ') + 2] = 13);
    if (fault === 'capacity') change('TEA', d => d.writeUInt16LE(511, 14));
    if (fault === 'reference') change('REF', d => d.writeUInt16LE(0xffff, 4));
    if (fault === 'same sum') [target[8], target[9]] = [target[9], target[8]];
    const { m, check } = debugOnly(image, target);
    assert.match(rows(m), /0100>LD HL,0121/, fault);
    if (fault !== 'reference') assert.doesNotMatch(rows(m), /START:|COUNT/, fault);
    press(m, 27, 2);
    assert.match(rows(m), /0103>LD B,/);
    check();
    quitDebug(m);
  }
});

test('equal image lengths with relocated labels invalidate saved breakpoints', () => {
  const image = card(), disk = volume(image, 'A');
  function project(code) {
    writeProject(disk, (_, add) => code.forEach(add));
    const m = machine(image);
    open(m);
    press(m, 24, 2, 20_000_000);
    return m;
  }
  const old = project(['  NOP', 'LOOP: NOP', '  RET']);
  press(old, 47);
  press(old, 13);
  assert.match(rows(old), /BP SET 0101/);
  quitDebug(old);
  const saved = Buffer.from(disk.read('HELLO.LBP'));
  assert.equal(saved.readUInt16LE(4), 0x101);
  const moved = project(['LOOP: NOP', '  NOP', '  RET']);
  assert.match(rows(moved), /LOOP:.*0100>NOP/);
  press(moved, 24, 2, 2_000_000);
  assert.match(rows(moved), /Program ended/);
  quitDebug(moved);
  assert.deepEqual(Buffer.from(disk.read('HELLO.LBP')), saved);
});

test('a foreign breakpoint file stays intact and Shift+Q still permits exit', () => {
  const image = greetCard(), disk = volume(image, 'A'), data = Buffer.alloc(128, 0xaa);
  disk.write('GREET.LBP', data);
  const m = debugGreet(image);
  press(m, 13);
  press(m, 21, 2, 4_000_000);
  assert.equal(name(m), 'TBUG');
  assert.match(rows(m), /BP save failed/);
  assert.equal(m.read(session + 55), 0);
  quitDebug(m, true);
  assert.deepEqual(Buffer.from(disk.read('GREET.LBP')), data);
});

test('managed symbol index at 8192 lines, 8191 references and 896 names', () => {
  const image = card(), disk = volume(image, 'A');
  writeProject(disk, p => {
    const count = p.intern('COUNT');
    const lines = [{ definitions: [{ id: count, kind: 2, value: 3 }] }];
    for (let i = 1; i <= 8191; ++i) {
      const line = { bytes: [0x06, 0], references: [{ offset: 1, id: count, field: 3 }] };
      if (i < 895 || i === 8191) {
        const id = p.intern('L' + String(i).padStart(4, '0'));
        line.definitions = [{ id, kind: 1 }];
      }
      lines.push(line);
    }
    p.replace(0, 0, lines);
  }, 1024);
  const { m, check, reads } = debugOnly(image, projectBytes(disk), 400_000_000);
  assert.match(rows(m), /L0001:.*0100>LD B,COUNT/);
  const initial = reads();
  press(m, 4);
  assert.match(rows(m), /0102>LD B,COUNT/);
  press(m, 3);
  assert.match(rows(m), /0100>LD B,COUNT/);
  const scrollReads = reads() - initial;
  assert.equal(scrollReads, 0);
  assert.ok(initial <= 530);
  press(m, 42); // G 40FC, the final instruction
  for (const k of [23, 19, 41, 38, 10]) press(m, k);
  wait(m, 5_000_000);
  assert.match(rows(m), /L8191:.*40FC>LD B,COUNT/);
  console.log({ ...check(), initial, scrollReads });
  quitDebug(m);
});

test('symbolic indexed and immediate operands keep matching literals numeric', () => {
  const image = card();
  writeProject(volume(image, 'A'), (_, add) => {
    for (const line of ['DELTA EQU 3', 'NUM EQU 2', '  LD (IX+DELTA),NUM', '  LD B,03',
      '  LD HL,0100', '  RET']) add(line);
  });
  const { m, check } = debugOnly(image, projectBytes(volume(image, 'A')));
  assert.match(rows(m), /LD \(IX\+DELTA~/);
  assert.match(rows(m), /LD B,03/);
  assert.match(rows(m), /LD HL,0100/);
  press(m, 6);
  assert.match(rows(m), /DELTA\),NUM/);
  check();
  quitDebug(m);
});

function hexWord(m, value) {
  for (const c of value.toString(16).padStart(4, '0')) {
    const digit = Number.parseInt(c, 16);
    press(m, digit < 10 ? 19 + digit : 36 + digit - 10);
  }
  press(m, 10);
}

test('managed Stack, Memory, Text and Space preserve the session and debugger work', () => {
  const m = debugGreet(greetCard());
  const setSp = value => {
    press(m, 53); // R
    if (rows(m).includes('PC>')) press(m, 6);
    assert.match(rows(m), /SP>/);
    press(m, 10);
    hexWord(m, value);
    press(m, 54); // S
    assert.ok(rows(m).startsWith('SP ' + value.toString(16).toUpperCase()), rows(m));
  };
  setSp(0x5ff9);
  press(m, 10);
  hexWord(m, 0x1234);
  assert.equal(word(m, 0x5ff9), 0x1234);
  for (const at of [0x5ffc, 0x6000, owner(m) - 6656]) {
    setSp(at);
    const saved = word(m, at);
    press(m, 10);
    assert.match(rows(m), /Not writable/, rows(m));
    assert.equal(word(m, at), saved);
  }
  setSp(0x5ffb);
  const protectedBytes = bytes(m, session, 8);
  for (const key of [48, 55]) { // Memory, Text
    press(m, key);
    press(m, 42);
    hexWord(m, session);
    press(m, 13); // No breakpoint in SHELL work.
    assert.match(rows(m), /O: Code, Space: BP/);
    press(m, 10);
    press(m, 36); // A
    if (key === 48) press(m, 36);
    assert.match(rows(m), /Not writable/, rows(m));
    press(m, 12);
    assert.deepEqual(bytes(m, session, 8), protectedBytes);
  }
  quitDebug(m);
});

test('Space in Code cannot set a breakpoint at the session address', () => {
  const m = debugGreet(greetCard());
  press(m, 42);
  hexWord(m, session);
  const before = bytes(m, session, 8);
  press(m, 13);
  assert.match(rows(m), /Not in the COM/);
  assert.deepEqual(bytes(m, session, 8), before);
  quitDebug(m);
});

test('managed register and byte edits still reach RAM and survive symbolic resume', () => {
  const m = debugGreet(greetCard());
  press(m, 57); // V and Fn+1 are standalone commands.
  press(m, 20, 2);
  assert.match(rows(m), /0102 LD \(LEFT\),A/);
  for (const key of [53, 4, 4, 6, 10]) press(m, key); // R, HL, Enter
  hexWord(m, 0x11b);
  assert.match(rows(m), /HL>011B/);
  for (const key of [36, 40, 23, 20, 12]) press(m, key); // A, E, 41, Esc
  assert.equal(m.read(0x11b), 0x41);
  press(m, 55); // Text
  press(m, 42);
  hexWord(m, 0x11b);
  press(m, 10);
  press(m, 37, 0); // B
  press(m, 12);
  assert.equal(m.read(0x11b), 0x42);
  press(m, 21, 2, 20_000_000);
  assert.match(rows(m), /Keep RAM/);
  press(m, 60, undefined, 4_000_000);
  press(m, 25, 2, 20_000_000);
  assert.match(rows(m), /0102 LD \(LEFT\),A/);
  press(m, 53);
  assert.match(rows(m), /HL[ >]011B/);
  press(m, 24, 2, 4_000_000);
  assert.equal(m.text().match(/Bello, Mark!/g).length, 3);
  quitDebug(m);
});
