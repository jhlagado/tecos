import assert from 'node:assert/strict';
import { test } from 'node:test';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { assemble } from '../tas.mjs';

const message = 'COM output must start at 0100H (COM is the default). For BIN: TAS NAME NAME.BIN';

test('COM origin diagnostic explains the default and explicit BIN syntax without losing old outputs', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'tas-origin-'));
  try {
    writeFileSync(join(dir, 'T.ASM'), 'ORG 4000H\n RET\n');
    const previous = Buffer.from('previous');
    for (const out of [undefined, 'T.COM']) {
      const result = await assemble({ dir, root: 'T.ASM', out,
        initialFiles: { 'THOR.SES': Buffer.from('session'), 'T.COM': previous, 'T.DBG': previous } });
      assert.equal(result.code, 0xff00);
      assert.ok(result.console.includes(message), result.console);
      assert.deepEqual(Buffer.from(result.files.get('T.COM')), previous);
      assert.deepEqual(Buffer.from(result.files.get('T.DBG')), previous);
      assert.ok(Buffer.from(result.files.get('THOR.ERR')).toString('latin1').includes(message));
      assert.equal(Buffer.from(result.files.get('THOR.ERR')).includes(8), false);
      assert.equal(result.files.has('T.$$$'), false);
    }
    const bin = await assemble({ dir, root: 'T.ASM', out: 'T.BIN' });
    assert.equal(bin.code, 0, bin.console);
    assert.doesNotMatch(bin.console, /COM output must start/);
    // BIN padding and extent are covered by the native HEX/BIN tests.
    assert.equal(bin.bytes[0], 0xc9);
    writeFileSync(join(dir, 'T.ASM'), 'ORG 100H\n RET\n');
    const com = await assemble({ dir, root: 'T.ASM' });
    assert.equal(com.code, 0, com.console);
    assert.deepEqual([...com.bytes], [0xc9]);
  } finally { rmSync(dir, { recursive: true, force: true }); }
});
