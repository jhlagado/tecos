import assert from 'node:assert/strict';
import { test } from 'node:test';
import { build } from './chain-lib.mjs';

const hex = async source => {
  const r = await build(source);
  assert.ifError(r.error);
  return r.bytes.toString('hex');
};
const refusal = async source => {
  const r = await build(source);
  assert.ok(r.error, source);
  return String(r.error.message ?? r.error);
};

test('DB and DW take known and forward fields', async () => {
  assert.equal(await hex('  db "ab","",1,LOW(Fwd),HIGH(Fwd)\n  dw Fwd,-1\nFwd: ret\n'), '6162010901' + '0901ffff' + 'c9');
  assert.match(await refusal('  dw "x"\n'), /invalid|expected|expression/);
});

test('ALIGN fills to any boundary and refuses zero', async () => {
  assert.equal(await hex('  db 1\n  ALIGN 3\n  db 2\n  ALIGN 1\n  db 3\n'), '01000203');
  assert.equal(await hex('  db 1\n  ALIGN 8\n  db 2\n'), '010000000000000002');
  assert.match(await refusal('  ALIGN 0\n'), /value out of range/);
});

test('messages print whole from the shared strings', async () => {
  const cases = [
    ['  bogus\n', 'unknown instruction or directive'],
    ['  jr Far\n  ds 200\nFar: ret\n', 'relative jump out of range'],
    ['  dw Nil\n', 'undefined symbol'],
    ['A1: jr .x\nB1: ret\n', 'private label not defined before this global label'],
    ['.x: ret\n', 'private label before any global label'],
    ['%IF 1\n', 'unbalanced %IF'],
    ['A1: nop\nA1: nop\n', 'symbol already defined'],
    ['  ld a,5 6\n', 'unexpected text'],
  ];
  for (const [source, text] of cases) assert.ok((await refusal(source)).includes(text), text);
});
