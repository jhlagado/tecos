import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { assemble } from '../tas.mjs';
import { sections } from '../dbg-sym.mjs';
import { verifyDirectory } from './directory.mjs';

async function build(source) {
  const dir = mkdtempSync(join(tmpdir(), 'tas-directory-'));
  try {
    writeFileSync(join(dir, 'T.ASM'), source);
    const r = await assemble({ dir, root: 'T.ASM', out: 'T.BIN' });
    assert.equal(r.code, 0, r.console);
    return Buffer.from(r.dbg);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test('aliases retain source order across scopes and forward uses', async () => {
  const file = await build('  jp LAST\nFIRST:\nMIDDLE:\nLAST: nop\n.loop: jr .loop\nNEXT: nop\n.loop: ret\n');
  assert.equal(verifyDirectory(file), 6);
  const entry = sections(file).get(2);
  assert.deepEqual([2, 6, 10].map(n => entry.readUInt16LE(n)), [1, 2, 0]);
  entry[2] ^= 1;
  assert.throws(() => verifyDirectory(file));
  entry[2] ^= 1;
  const header = file.subarray(-128);
  header[4] = 3;
  assert.throws(() => verifyDirectory(file), /version 4/);
  header[4] = 4;
  const offset = Array.from({length: header[12]}, (_, i) => 16 + i * 8).find(i => header[i] === 2);
  header.writeUInt32LE(entry.length - 4, offset + 4);
  assert.throws(() => verifyDirectory(file));
});

test('equates stay in names and checkpoints count preceding labels', async () => {
  assert.equal(verifyDirectory(await build('LIMIT EQU 17\n  db LIMIT\n')), 0);
  const lines = Array.from({length: 130}, (_, i) => 'TAG' + i + ': nop\n');
  assert.equal(verifyDirectory(await build(lines.join(''))), 130);
});

test('leading origins and private definitions keep their own values', async () => {
  assert.equal(verifyDirectory(await build('HELLO:\n  ORG 8000H\n  DB 1\n')), 1);
  assert.equal(verifyDirectory(await build('  ORG 3000H\nSTART:\n  ORG 100H\n  jp .Next\n.val EQU 4\n.next: ret\n')), 2);
});

test('read errors on each spool pass leave the public pair intact', async t => {
  const dir = mkdtempSync(join(tmpdir(), 'tas-spool-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  writeFileSync(join(dir, 'T.ASM'), 'FIRST: nop\n.last: ret\n');
  const initialFiles = { 'T.COM': Buffer.from('old image'), 'T.TBG': Buffer.from('old companion') };
  for (const pass of [1, 2, 3]) {
    let attempts = 0;
    const r = await assemble({ dir, root: 'T.ASM', initialFiles,
      failRead: ({name, offset}) => name === 'T.$$S' && !offset && ++attempts === pass });
    assert.equal(attempts, pass);
    assert.equal(r.code, 0xff00);
    for (const [name, value] of Object.entries(initialFiles)) assert.deepEqual(Buffer.from(r.files.get(name)), value);
  }
});
