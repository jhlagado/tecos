import assert from 'node:assert/strict';
import { test } from 'node:test';
import { sections } from '../dbg-sym.mjs';
import { build } from './chain-lib.mjs';

const equates = n => Array.from({ length: n }, (_, i) => 'S' + String(i).padStart(7, '0') + ' EQU 1\n').join('');

test('a full arena slides the image just above the long tail', async () => {
  // 1,800 symbols leave less than the arena needs beside 4 KiB of image.
  for (const size of [4096, 4150, 4223, 4224]) {
    const r = await build('  DS ' + size + ',1\n' + equates(1800));
    assert.ifError(r.error);
    assert.equal(r.bytes.length, size);
    assert.ok(r.bytes.every(b => b === 1));
  }
});

test('TBG4 keeps the text of an addend past a signed word', async () => {
  const r = await build('Foo EQU 40000\n  dw Foo-32768,Foo-32769,Foo-0\nBar EQU Foo-10000\nBaz EQU Bar+32767\nQux EQU Bar+$8000\n  db HIGH(Foo-32769)\n');
  assert.ifError(r.error);
  assert.equal(r.bytes.toString('hex'), '401c3f1c409c1c');
  const program = Buffer.from(sections(r.dbg).get(4)).toString('latin1');
  assert.ok(program.includes('\x00\x12\x00\x00\x00\x80'));   // Foo-32768, a word
  assert.ok(program.includes('\x02\x16\x09Foo-32769'));      // its text
  assert.ok(program.includes('\x04\x11\x00\x00'));           // Foo-0, a name
  assert.ok(program.includes('\x00\x02\x01\x00\xff\x7f'));   // Bar+32767
  assert.ok(program.includes('\x00\x06\x09Bar+$8000'));
  assert.ok(program.includes('\x00\x36\x0fHIGH(Foo-32769)'));
});
