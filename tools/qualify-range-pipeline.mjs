// Qualify the range-analysis pipeline over every signed word input.
//
//   node tools/qualify-range-pipeline.mjs TECOS_ROOT PACKET REPORT.json [BAZC.COM]
//
// For each fixture in range-fixtures.mjs:
//  - the rewritten recording returns the same value or error as the
//    original for all 65,536 values of I%, and every intermediate value
//    lies inside its descriptor;
//  - for an admitted fixture, native TAS assembles the lowered code, which
//    runs from LD HL,(I%) to LD (A%),HL for every input and must store the
//    reference value, or jump to RANGEERR exactly where the reference
//    raises ILLEGAL QUANTITY;
//  - with BAZC.COM, that compiler runs the original statement over every
//    input under ON ERROR, re-armed by its handler as BAZ requires, and its checksums must match the reference, so
//    the reference is the current compiler's behaviour.
import assert from 'node:assert/strict';
import {readFileSync, writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
import {compile, reference, bounds, formatRpn, formatDescriptor, WORD_MIN, WORD_MAX} from './range-pipeline.mjs';
import {FIXTURES, RANGE_PAIRS} from './range-fixtures.mjs';

const [root, packet, reportPath, bazc] = process.argv.slice(2);
assert.ok(root && packet && reportPath, 'usage: qualify-range-pipeline.mjs TECOS_ROOT PACKET REPORT.json [BAZC.COM]');
const h = await createHarness(root, packet);

const inputs = Array.from({length: WORD_MAX - WORD_MIN + 1}, (_, i) => WORD_MIN + i);
const env = x => ({'I%': x});
const same = (p, q) => p.error === q.error && p.value === q.value;

function hostChecks(r) {
  for (const x of inputs) {
    const original = reference(r.recorded, env(x));
    assert.ok(!original.inexact, r.text + ' reaches f32 rounding at ' + x);
    if (!r.rpn) continue;
    const trace = [];
    const rewritten = reference(r.rpn, env(x), trace);
    assert.ok(same(original, rewritten), r.text + ' rewrite changes ' + x + ': ' + JSON.stringify([original, rewritten]));
    trace.forEach((v, i) => {
      const [lo, hi] = bounds(r.facts[i]);
      assert.ok(v >= lo && v <= hi, r.text + ' value ' + v + ' outside ' + formatDescriptor(r.facts[i]) + ' at step ' + i);
    });
  }
}

function runNative(r) {
  const source = ['  org $0100', ...r.lines.map(l => l.endsWith(':') ? l : '  ' + l),
    '  ld (V_A),hl', 'DONE:', '  halt', 'RANGEERR:', '  halt',
    'V_I:', '  dw 0', 'V_A:', '  dw 0', '  db "RNGE"', '  dw DONE,RANGEERR,V_I,V_A', ''].join('\n');
  const {bytes} = h.assemble(source, 'RNGPIPE');
  const image = Buffer.from(bytes), marker = image.lastIndexOf('RNGE');
  const [done, error, cell, target] = [0, 1, 2, 3].map(i => image.readUInt16LE(marker + 4 + 2 * i));
  const machine = h.boot(h.card()), cpu = machine.cpu.cpu, write = machine.cpu.hardware.memWrite;
  for (let i = 0; i < marker; i++) write(0x100 + i, image[i]);
  let minCycles = Infinity, maxCycles = 0, errors = 0;
  for (const x of inputs) {
    const expected = reference(r.recorded, env(x));
    write(cell, x & 0xff); write(cell + 1, (x >> 8) & 0xff);
    write(target, 0xa5); write(target + 1, 0x5a);
    cpu.pc = 0x100;
    const start = machine.cycles;
    machine.runUntil(() => machine.pc === done || machine.pc === error, 2000, r.text);
    const stored = machine.read(target) | machine.read(target + 1) << 8;
    if (expected.error) {
      assert.equal(expected.error, 'IQ', r.text + ' only ILLEGAL QUANTITY is admitted');
      assert.equal(machine.pc, error, r.text + ' should fail for ' + x);
      assert.equal(stored, 0x5aa5, r.text + ' stored before failing for ' + x);
      errors++;
      continue;
    }
    assert.equal(machine.pc, done, r.text + ' failed for ' + x);
    assert.equal(stored, expected.value & 0xffff, r.text + ' wrong for ' + x);
    const cycles = machine.cycles - start;
    minCycles = Math.min(minCycles, cycles);
    maxCycles = Math.max(maxCycles, cycles);
  }
  assert.deepEqual(machine.violations, []);
  return {bytes: done - 0x100, minCycles, maxCycles, errors};
}

// The current compiler, over every input, with errors trapped.
function runBaseline(r) {
  const program = '10 ON ERROR GOTO 100\n20 C%=0:E=0:F%=0:G=0\n30 FOR K=-32768 TO 32767:I%=K\n' +
    '40 A%=' + r.text + ':C%=C% XOR A%\n50 NEXT K:PRINT C%;E;F%;G:END\n100 E=E+1:F%=F% XOR I%:G=G+ERR:ON ERROR GOTO 100:RESUME 50\n';
  const card = h.card(), v = h.volume(card);
  v.write('BAZC.COM', readFileSync(bazc));
  v.write('BAZC.RTL', readFileSync(bazc.replace(/\.COM$/, '.RTL')));
  v.write('RANGE.BAS', Buffer.from(program), {text: true});
  let m = h.boot(card);
  const compiled = m.command('BAZC RANGE', {maxCycles: 400000000});
  assert.match(compiled, /COM written/, r.text + ' baseline compile: ' + compiled);
  v.erase('BAZC.COM'); v.erase('BAZC.RTL'); v.erase('RANGE.BAS');
  m = h.boot(card);
  const out = m.command('RANGE', {maxCycles: 3000000000});
  const got = out.match(/(-?\d+)\s+(\d+)\s+(-?\d+)\s+(\d+)/);
  assert.ok(got, r.text + ' baseline output: ' + out);
  let c = 0, e = 0, f = 0;
  for (const x of inputs) {
    const ref = reference(r.recorded, env(x));
    if (ref.error) { assert.equal(ref.error, 'IQ'); e++; f ^= x; } else c ^= ref.value;
  }
  const signed = n => ((n & 0xffff) ^ 0x8000) - 0x8000;
  const expected = [signed(c), e, signed(f), 5 * e];
  assert.deepEqual(got.slice(1).map(Number), expected, r.text + ' reference differs from BAZC');
  return {checksum: expected[0], errors: e};
}

const rows = [];
for (const fixture of FIXTURES) {
  const r = compile(fixture.text);
  assert.equal(r.admitted, fixture.admit, fixture.text + ': ' + (r.reason ?? 'admitted'));
  const row = {text: r.text, note: fixture.note, admitted: r.admitted, reason: r.reason,
    recorded: r.recorded && formatRpn(r.recorded), rewritten: r.rpn && formatRpn(r.rpn), rewrites: r.log,
    facts: r.facts?.map(formatDescriptor), code: r.lines, checks: r.checks};
  const referable = r.recorded && r.recorded.every(o => o.op !== 'div' && (o.op !== 'load' || o.name === 'I%'));
  if (referable) hostChecks(r);
  if (r.admitted) Object.assign(row, runNative(r));
  if (bazc && referable) row.baseline = runBaseline(r);
  rows.push(row);
  console.log(JSON.stringify({text: row.text, admitted: row.admitted, reason: row.reason, bytes: row.bytes,
    cycles: row.minCycles === undefined ? undefined : row.minCycles + '..' + row.maxCycles, checks: row.checks,
    errors: row.errors, baseline: row.baseline}));
}
for (const [p, q] of RANGE_PAIRS) {
  const [a, b] = [p, q].map(t => rows.find(row => row.text === t).code.join(':'));
  assert.notEqual(a, b, p + ' and ' + q + ' should get different code');
}
writeFileSync(reportPath, JSON.stringify({kind: 'range-pipeline-qualification', inputs: inputs.length,
  baselineCompiler: bazc ?? null, rows}, null, 1) + '\n');
console.log(JSON.stringify({fixtures: rows.length, admitted: rows.filter(r => r.admitted).length,
  native: rows.filter(r => r.bytes !== undefined).length, baselineChecked: rows.filter(r => r.baseline).length}));
