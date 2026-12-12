import { test } from 'node:test';
import assert from 'node:assert/strict';
import { boot, volume } from './lib/fixtures.mjs';
import { readFileSync } from 'node:fs';
import { managed, handoff, tools } from '../tools/supervisor.mjs';

const word = (m, at) => m.read(at) | m.read(at + 1) << 8;
const bytes = (m, start, end) => Buffer.from(Array.from({ length: end - start }, (_, i) => m.read(start + i)));
const com = handoff.symbols;
const tool = tools.RED.symbols;

function run(keys, { missing = false, refuse = false, invalid = false } = {}) {
  const image = new Uint8Array(readFileSync(new URL('../build/supv/handoff.img', import.meta.url)));
  if (missing) volume(image, 'A').erase('BLUE.SVC');
  if (invalid) {
    const broken = tools.RED.file.slice();
    broken[tool.RECORD + 2] = 88; // Valid service, wrong registry name.
    volume(image, 'A').write('RED.SVC', broken);
  }
  const m = boot(image), root = word(m, 6), child = root - 256;
  const trace = [], step = m.step.bind(m);
  let visits = 0, returned = 0;
  let back, stack = com.STACKTOP, privateLow = child + tool.STACKTOP, saved, target, returnPc;
  m.step = () => {
    const sp = m.cpu.cpu.sp;
    if (m.pc === com.FAILED && !target) assert.fail(m.text());
    if (m.pc === root + managed.symbols.SUPRUN) {
      returnPc = word(m, sp);
      assert.ok(returnPc >= 0x100 && returnPc < com.CONTEXT);
      target = bytes(m, 0x100, com.CONTEXT);
      stack = sp;
    }
    if (target) {
      if (sp >= com.STACKLOW && sp < stack) stack = sp;
      if (sp >= child + tool.STACKLOW && sp < privateLow) privateLow = sp;
      if (m.pc === root + managed.symbols.SUPLOAD) {
        assert.equal(word(m, 6), root);
        trace.push('load');
      }
      if (m.pc === child + tool.ENTRY) {
        assert.equal(word(m, 6), child);
        visits++;
        saved = sp;
        back = word(m, sp);
        assert.ok(sp >= com.STACKLOW && sp < com.STACKTOP);
        assert.ok(word(m, sp) >= root && word(m, sp) < root + managed.image);
        trace.push(bytes(m, child + 17, child + 25).toString().trim());
      }
      if (m.pc === back) {
        assert.equal(sp, saved + 2, 'the child returned on the original stack');
        assert.equal(word(m, 6), child, 'the child stays installed until SUPV resumes');
        assert.equal(m.cpu.cpu.a, keys[returned++].toUpperCase().charCodeAt(0));
        back = undefined;
      }
      if (m.pc === child + tool.REMOVE) {
        assert.ok(sp >= com.STACKLOW && sp < com.STACKTOP);
        trace.push('remove');
        if (refuse) m.write(m.pc, 0x37); // SCF in place of XOR A
      }
    }
    return step();
  };
  m.type('HANDOFF\r');
  for (const [i, key] of [...keys].entries()) {
    m.runUntil(() => m.pc === returnPc || (visits === i + 1 && m.waitingForInput() && m.text().endsWith('Q quit ')),
      30_000_000, 'tool ready');
    assert.notEqual(m.pc, returnPc, m.text());
    assert.equal(word(m, child + tool.SAVED), saved);
    const toolPc = word(m, child + tool.STACKTOP - 2);
    assert.ok(toolPc >= child && toolPc < child + tool.STACKLOW);
    const label = i % 2 ? 'BLUE' : 'RED';
    assert.ok(m.text().endsWith(label.padEnd(8) + (i + 1) % 10 + ' N next  Q quit '), m.text());
    m.type(key);
  }
  m.runUntil(() => m.pc === returnPc && target, 30_000_000, 'return from SUPV');
  assert.equal(returned, keys.length);
  assert.equal(m.cpu.cpu.sp, com.STACKTOP);
  assert.equal(m.cpu.cpu.flags.C, Number(missing || refuse || invalid));
  assert.equal(word(m, 6), refuse ? child : root);
  assert.equal(word(m, com.CONTEXT + 4), word(m, 6));
  assert.deepEqual(bytes(m, 0x100, com.CONTEXT), target);
  assert.equal(m.read(com.CONTEXT + 55), keys.length % 10);
  assert.ok(stack > com.STACKLOW && privateLow > child + tool.STACKLOW);
  assert.equal(word(m, com.STACKLOW), 0, 'caller stack bottom untouched');
  if (visits) assert.ok(privateLow < child + tool.STACKTOP);
  console.log({ root, trace, callerBytes: com.STACKTOP - stack, toolBytes: child + tool.STACKTOP - privateLow });
  m.runUntil(() => m.ready(), 30_000_000, 'prompt');
  assert.match(m.text(), missing || refuse || invalid ? /Handoff failed/ : /COM resumed/);
  assert.equal(word(m, 6), refuse ? child : root);
  assert.deepEqual(m.violations, []);
  return trace;
}

test('SUPV switches RED to BLUE and back before Q resumes the COM', () => {
  assert.deepEqual(run('Nnq'), ['load', 'RED', 'remove', 'load', 'BLUE', 'remove', 'load', 'RED', 'remove']);
});
test('Q exits the first service directly', () => {
  assert.deepEqual(run('Q'), ['load', 'RED', 'remove']);
});
test('a refusing REMOVE prevents a switch and keeps its owner', () => {
  assert.deepEqual(run('N', { refuse: true }), ['load', 'RED', 'remove']);
});
test('a missing second tool returns failure after releasing the first', () => {
  assert.deepEqual(run('N', { missing: true }), ['load', 'RED', 'remove', 'load']);
});

test('an installed child without the managed record is removed without entry', () => {
  assert.deepEqual(run('', { invalid: true }), ['load', 'remove']);
});
test('the shared visit digit survives ten page replacements and wraps', () => {
  const trace = run('NNNNNNNNNNQ');
  assert.equal(trace.filter(event => event === 'remove').length, 11);
});
