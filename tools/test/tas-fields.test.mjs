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
