// Finite inert-control source. UNRUN; allocate independently after source review.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {checkBundle} from './fmtcheck.mjs';
import {fileURLToPath} from 'node:url';

const path = fileURLToPath(new URL('./fmtdata/cases.dat', import.meta.url));
const raw = readFileSync(path); assert.ok(raw.length <= 131072, 'bounded fixture data');
const cases = JSON.parse(raw);
assert.ok(Array.isArray(cases) && cases.length >= 1 && cases.length <= 64);
let count = 0;
for (const c of cases) {
  assert.ok(Array.isArray(c.entries) && c.entries.length <= 8);
  const entries = c.entries.map(e => {
    assert.ok(typeof e.text === 'string');
    const repeat = e.repeat ?? 1;
    assert.ok(Number.isInteger(repeat) && repeat >= 1 && repeat <= 24577);
    assert.ok(e.text.length * repeat <= 24577);
    return {path: e.path, namespace: e.namespace ?? 'test', kind: e.kind ?? 'source',
      bytes: Buffer.from(e.text.repeat(repeat), 'latin1')};
  });
  let result, error;
  try { result = checkBundle(entries, c.exceptions ?? [], c.protectedRows ?? []); } catch (e) { error = e; }
  if (c.expectedThrow) assert.ok(error, c.name + ': expected refusal');
  else {
    if (error) throw error;
    if (c.expectedRules.length === 0) assert.deepEqual(result.faults, [], c.name);
    else for (const rule of c.expectedRules) assert.ok(result.faults.some(f => f.rule === rule), c.name + ': missing ' + rule);
    assert.equal(result.staticOnly, true);
  }
  count++;
}
console.log(JSON.stringify({state: 'FINITE_STATIC_CONTROLS_COMPLETE_REVIEW_REQUIRED', controls: count,
  targetImported: false, assemblyExecuted: false, nativeAcceptance: false}));
