import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { assemble } from '../tas.mjs';

async function run(source, included = undefined, out = 'T.COM') {
  const dir = mkdtempSync(join(tmpdir(), 'tas-end-'));
  try {
    writeFileSync(join(dir, 'T.ASM'), source);
    if (included !== undefined) writeFileSync(join(dir, 'I.ASM'), included);
    return await assemble({ dir, root: 'T.ASM', out });
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

test('bare END is case insensitive, emits nothing and continues assembly', async () => {
  const result = await run('ORG 100H\n END ; compatibility\n DB 1\n eNd\n DB 2\n END\n');
  assert.equal(result.code, 0, result.console);
  assert.deepEqual([...result.bytes], [1, 2]);
});

test('END in an include continues through the include and back to its parent', async () => {
  const result = await run('ORG 100H\n%INCLUDE "I.ASM"\n DB 3\n', 'DB 1\n END\n DB 2\n');
  assert.equal(result.code, 0, result.console);
  assert.deepEqual([...result.bytes], [1, 2, 3]);
});

test('END accepts a following chained statement and leaves forward fixups intact', async () => {
  const result = await run('ORG 100H\n DW LAST\n END \\ DB 42\nLAST: RET\n');
  assert.equal(result.code, 0, result.console);
  assert.deepEqual([...result.bytes], [3, 1, 42, 0xc9]);
});

test('END at physical EOF is accepted without a final newline', async () => {
  const result = await run('ORG 100H\n RET\n END');
  assert.equal(result.code, 0, result.console);
  assert.deepEqual([...result.bytes], [0xc9]);
});

test('END operands are refused and END-like identifiers remain labels', async () => {
  for (const operand of ['4000H', 'START', ',']) {
    const result = await run(`ORG 100H\nSTART: RET\n END ${operand}\n`);
    assert.equal(result.code, 0xff00, result.console);
    assert.equal(result.files.has('T.COM'), false);
  }
  const labels = await run('ORG 100H\nEND: DB 1\nENDING: DW END\n');
  assert.equal(labels.code, 0, labels.console);
  assert.deepEqual([...labels.bytes], [1, 0, 1]);
});

test('END does not create an Intel HEX entry-address record', async () => {
  const result = await run('ORG 4000H\n DB 42\n END\n DB 43\n', undefined, 'T.HEX');
  assert.equal(result.code, 0, result.console);
  assert.equal(Buffer.from(result.bytes).toString('ascii'), ':024000002A2B69\r\n:00000001FF\r\n');
});
