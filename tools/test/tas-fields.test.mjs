import assert from 'node:assert/strict';
import { test } from 'node:test';
import { sections } from '../dbg-sym.mjs';
import { build } from './chain-lib.mjs';

test('each mnemonic group and all three IM forms select the expected opcodes', async () => {
  const source = [
    'adc a,b', 'bit 7,a', 'cpl', 'daa', 'ei', 'halt', 'im 0', 'im 1', 'im 2',
    'jp (ix)', 'ld (iy-2),b', 'neg', 'or c', 'push af', 'ret', 'scf', 'xor l'
  ].map(op => '  ' + op + '\n').join('');
  const r = await build(source);
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), '88cb7f2f27fb76ed46ed56ed5edde9fd70feed44b1f5c937ad');
  for (const initial of 'FGKMQTUVWYZ') {
    assert.ok((await build('  ' + initial + 'XY 1\n')).error, initial);
  }
});

test('the whole digit run must match the radix selected by the suffix', async () => {
  const r = await build('  dw 0ffh,$ff,11111111b,%11111111,255,10bh\n');
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), 'ff00ff00ff00ff00ff000b01');
  for (const literal of ['102b', '12z', '0ffhh']) {
    assert.match((await build('  dw ' + literal + '\n')).error, /invalid number/);
  }
});

test('TBG4 fields preserve references, addend styles, characters and expressions', async () => {
  const r = await build("Root:\n.loc: dw .loc+0,Root-2\n  db loW (.loc+$01),HIGH(Root),%11,0Ah,'A',1+2*3\n");
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), '0001fe000101030a4107');
  const program = Buffer.from(sections(r.dbg).get(4));
  assert.equal(program.toString('hex'), [
    '0b0c000005542e41534d00', // T.ASM
    '072b0000000000',         // Root
    '0f220400800011008002120000feff', // .loc and two words
    '20010600b300800100013400000000023002033001043003053505312b322a33',
    '040d0000'
  ].join(''));
});

test('shared forms retain every opcode and prefix', async () => {
  const ops = [
    'and b', 'bit 0,b', 'cp b', 'ccf', 'cpd', 'cpdr', 'cpi', 'cpir', 'cpl', 'daa',
    'di', 'ei', 'exx', 'halt', 'ind', 'indr', 'ini', 'inir', 'ldd', 'lddr', 'ldi',
    'ldir', 'neg', 'nop', 'or b', 'otdr', 'otir', 'outd', 'outi', 'res 0,b',
    'reti', 'retn', 'rl b', 'rla', 'rlc b', 'rlca', 'rld', 'rr b', 'rra', 'rrc b',
    'rrca', 'rrd', 'sub b', 'scf', 'set 0,b', 'sla b', 'sra b', 'srl b', 'xor b'
  ];
  const r = await build(ops.map(op => '  ' + op + '\n').join(''));
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), [
    'a0cb40b83feda9edb9eda1edb12f27',
    'f3fbd976edaaedbaeda2edb2eda8edb8eda0',
    'edb0ed4400b0edbbedb3edabeda3cb80',
    'ed4ded45cb1017cb0007ed6fcb181fcb08',
    '0fed679037cbc0cb20cb28cb38a8'
  ].join(''));
});

test('index and immediate fields retain separate captures and general expressions keep their text', async () => {
  const r = await build([
    'Root: nop',
    '.pr: ld (ix+low(.pr-1)),HIGH(rOoT+$0100)',
    "  db low(Root+0),Root+low(1),- -1,7 % %11,' '+1,'\\n'+1",
    ''
  ].join('\n'));
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), '00dd36000200010101210b');
  const program = Buffer.from(sections(r.dbg).get(4));
  assert.equal(program.toString('hex'), [
    '0b0c000005542e41534d00072b0000000000030001052b000080',
    '10000402430080ffff03b40040050001', // private displacement, mixed-case immediate
    '3e0106003300000000',               // LOW(Root+0)
    '01360b526f6f742b4c4f57283129',     // Root+LOW(1)
    '0235032d2d31',                     // --1
    '03350d37202520253030303030303131', // 7 % %00000011
    '0435052720272b31053506275c6e272b31040d0000'
  ].join(''));
});

test('alternating arithmetic destinations preserve carries, signs and forward addends', async () => {
  const r = await build('  dw 3+4,8-11,9*256,-1000/7,-1000 % 7,7^3,1<<14,-16>>2\n  dw 1+Next,Next-1\nNext: ret\n');
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), '0700fdff000972fffaff04000040fcff15011301c9');
  for (const expr of ['2-Next', 'HIGH(Next)+1', 'Next*2', 'Next+Next', '1/0', '65535*129']) {
    assert.ok((await build('  dw ' + expr + '\nNext: ret\n')).error, expr);
  }
});

test('TBG4 expression counts expand at 255 bytes and preserve later fields', async () => {
  for (const [terms, op, suffix, length] of [
    [25, '+', '+1234', 254], [25, '+', '+12345', 255], [25, '+', '+1234+1', 256],
    [31, '+', '', 309], [41, '%', '', 489]
  ]) {
    const expr = Array(terms).fill('%1').join(op) + suffix;
    const expected = Array(terms).fill('%00000001').join(op === '%' ? ' % ' : op) + suffix;
    const tail = length === 309 ? ',9' : '';
    const r = await build('  db ' + expr + tail + '\n');
    assert.ifError(r.error);
    const p = Buffer.from(sections(r.dbg).get(4));
    const start = p[0]; // Skip the file record.
    assert.equal(p[start], 0); // Extended statement length.
    const count = start + 7;
    assert.equal(p[count], Math.min(255, length));
    if (length >= 255) assert.equal(p.readUInt16LE(count + 1), length);
    const text = count + (length >= 255 ? 3 : 1);
    assert.equal(p.toString('ascii', text, text + length), expected);
    const end = start + p.readUInt16LE(start + 1);
    assert.equal(p.toString('hex', text + length, end), tail ? '013000' : '');
    if (tail) assert.equal(r.bytes.toString('hex'), '1f09');
  }
});
