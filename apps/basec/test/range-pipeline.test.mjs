// The range-analysis pipeline on the host: descriptors, rewrites, the code
// a proven range selects, and rewrite equivalence over every word of I%
// with sampled J% and K%.
// Native execution is tools/qualify-range-pipeline.mjs.
import assert from 'node:assert/strict';
import {compile, reference, bounds, widthOf, signedOf, formatRpn} from '../tools/range-pipeline.mjs';
import {FIXTURES, RANGE_PAIRS, environments} from '../tools/range-fixtures.mjs';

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

// Wide regions: a 24-bit check, and a fitting value widened.
assert.equal(rewritten('J%+I%*2'), 'I% 2 mul J% add', 'a load moves right of a computed value');
assert.equal(rewritten('I%+J%'), 'I% J% add', 'two loads stay');
assert.ok(compile('I%*4+J%-3').lines.includes('rl c'), 'the Caverns room exit is wide');
assert.ok(!compile('I%+J%').lines.includes('rl c'), 'a sum of two loads checks one ADC');
assert.equal(compile('I%*10+J%', {guard: false}).admitted, false, 'a wide product needs a power of two');

const VARS = new Set(['I%', 'J%', 'K%']);
let evaluations = 0;
for (const f of FIXTURES) {
  const r = compile(f.text, {condition: f.condition});
  assert.equal(r.admitted, f.admit, f.text + ': ' + (r.reason ?? 'admitted'));
  if (!r.rpn || r.recorded.some(o => o.op === 'div' || (o.op === 'load' && !VARS.has(o.name)))) continue;
  for (const env of environments(r.recorded)) {
    const trace = [];
    // I16MUL's traps belong to the integer code, so only an admitted value
    // has them.
    const opt = {condition: f.condition}, admitted = r.admitted ? 1 : 0;
    const p = reference(r.recorded, env, undefined, {...opt, facts: admitted ? r.recordedFacts : undefined});
    const q = reference(r.rpn, env, trace, {...opt, facts: admitted ? r.facts : undefined});
    // A value the integer code refuses stays f32, where it may round.
    if (p.inexact && !r.admitted) continue;
    assert.ok(!p.inexact && p.error === q.error && p.value === q.value, f.text + ' at ' + JSON.stringify(env));
    // A product marked for I16MUL is a word only where the code narrows
    // it, so only an admitted value's facts promise that.
    if (r.facts && (r.admitted || !r.facts.some(d => d & 0x200))) trace.forEach((v, i) => {
      const [lo, hi] = bounds(r.facts[i]);
      assert.ok(v >= lo && v <= hi, f.text + ' step ' + i + ' at ' + JSON.stringify(env));
    });
    evaluations++;
  }
}
console.log(JSON.stringify({check: 'range-pipeline', fixtures: FIXTURES.length,
  admitted: FIXTURES.filter(f => f.admit).length, evaluations, result: 'pass', nativeExecutions: 0}));
