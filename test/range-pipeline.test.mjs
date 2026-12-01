// The range-analysis pipeline on the host: descriptors, rewrites, the code
// a proven range selects, and rewrite equivalence over every word input.
// Native execution is tools/qualify-range-pipeline.mjs.
import assert from 'node:assert/strict';
import {compile, reference, bounds, widthOf, signedOf, formatRpn, WORD_MIN, WORD_MAX} from '../tools/range-pipeline.mjs';
import {FIXTURES, RANGE_PAIRS} from '../tools/range-fixtures.mjs';

const seed = compile('(I%\\4)+1');
assert.deepEqual(seed.recordedFacts.map(widthOf), [16, 3, 14, 1, 15], 'I%, 4, \\, 1, +');
assert.deepEqual(seed.recordedFacts.map(signedOf), [true, false, true, false, true]);
assert.equal(seed.checks, 0, 'a 15-bit sum needs no store check');
assert.equal(compile('(I%\\2)+3').checks, 0, 'a 16-bit sum needs no store check');
assert.equal(compile('I%+3').checks, 1, 'a 17-bit sum is checked once');

const rewritten = t => formatRpn(compile(t).rpn);
assert.equal(rewritten('I%\\4+1+2'), 'I% 4 idiv 3 add');
assert.equal(rewritten('(I%+3-3)\\4'), 'I% 4 idiv');
assert.equal(rewritten('1+I%\\4'), 'I% 4 idiv 1 add');
assert.equal(rewritten('I%\\2\\2'), 'I% 4 idiv');
assert.equal(rewritten('I%*-4'), 'I% -4 mul');
assert.equal(rewritten('(I%+3)\\4-1'), 'I% 3 add 4 idiv -1 add', 'no merge across \\');
assert.equal(rewritten('(I%*4)\\4'), 'I% 4 mul 4 idiv', 'the dividend can leave a word');

for (const [p, q] of RANGE_PAIRS) {
  const [a, b] = [p, q].map(t => compile(t));
  assert.equal(a.rpn.map(o => o.op).join(), b.rpn.map(o => o.op).join(), p + ' and ' + q + ' share operations');
  assert.notDeepEqual(a.lines, b.lines, p + ' and ' + q + ' differ in code');
}
assert.ok(compile('(I%\\256+128)\\2').lines.includes('srl l'), 'a byte-sized dividend shifts L alone');
assert.ok(!compile('(I%\\4+8192)\\4').lines.slice(9).includes('bit 7,h'), 'a nonnegative dividend has no bias');

let evaluations = 0;
for (const f of FIXTURES) {
  const r = compile(f.text);
  assert.equal(r.admitted, f.admit, f.text + ': ' + (r.reason ?? 'admitted'));
  if (!r.rpn || r.recorded.some(o => o.op === 'div' || (o.op === 'load' && o.name !== 'I%'))) continue;
  for (let x = WORD_MIN; x <= WORD_MAX; x++) {
    const env = {'I%': x}, trace = [];
    const p = reference(r.recorded, env), q = reference(r.rpn, env, trace);
    assert.ok(!p.inexact && p.error === q.error && p.value === q.value, f.text + ' at ' + x);
    trace.forEach((v, i) => {
      const [lo, hi] = bounds(r.facts[i]);
      assert.ok(v >= lo && v <= hi, f.text + ' step ' + i + ' at ' + x);
    });
    evaluations++;
  }
}
console.log(JSON.stringify({check: 'range-pipeline', fixtures: FIXTURES.length,
  admitted: FIXTURES.filter(f => f.admit).length, evaluations, result: 'pass', nativeExecutions: 0}));
