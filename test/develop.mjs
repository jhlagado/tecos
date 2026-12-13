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
  const debugTop = root - 37 * 256 + Buffer.from(disk.read('TBUG.SVC')).readUInt16LE(6);
  let teaDepth = 0, debugDepth = 0, guestDepth = 0;
  let depth = 0, back, saved, tool;
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (sp >= session && sp < stack) depth = Math.max(depth, stack - sp);
    if (back && tool === 'TEA' && sp >= editorTop - 128 && sp < editorTop) teaDepth = Math.max(teaDepth, editorTop - sp);
    if (back && tool === 'TBUG') {
      if (sp >= debugTop - 64 && sp < debugTop) debugDepth = Math.max(debugDepth, debugTop - sp);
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
  assert.ok(debugDepth > 0 && debugDepth < 64);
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
      assert.match(rows(m), /0100>LD HL,0121/);
      press(m, 27, 2); // Step into LD HL,TABLE.
      assert.ok(rows(m).includes('0103>LD B,0' + count));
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
  assert.ok(rows(m).includes('0112>CALL $+4'));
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
  assert.match(rows(m), /0100>LD HL,0121/);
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
  assert.match(rows(m), /0103>LD B,02/);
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
