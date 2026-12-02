// Qualify the range-analysis pipeline over every signed word input.
//
//   node tools/qualify-range-pipeline.mjs TECOS_ROOT PACKET REPORT.json [BAZC.COM]
//
// For each fixture in range-fixtures.mjs, over all 65,536 values of I%
// and, when they appear, the sampled J% and K% (environments()):
//  - the rewritten recording returns the same value or error as the
//    original, and every intermediate value lies inside its descriptor;
//  - for an admitted fixture, native TAS assembles the lowered code, which
//    runs to LD (A%),HL for every input and must store the reference
//    value, or jump to RANGEERR exactly where the reference raises
//    ILLEGAL QUANTITY;
//  - with BAZC.COM, that compiler runs the original statement under ON
//    ERROR, re-armed by its handler as BAZ requires, over every I%, or
//    every 257th with J% and K%, and its checksums must match the
//    reference, so the reference is the current compiler's behaviour.
import assert from 'node:assert/strict';
import {readFileSync, writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
import {compile, reference, bounds, formatRpn, formatDescriptor} from './range-pipeline.mjs';
import {FIXTURES, RANGE_PAIRS, SAMPLES, environments} from './range-fixtures.mjs';

const [root, packet, reportPath, bazc] = process.argv.slice(2);
assert.ok(root && packet && reportPath, 'usage: qualify-range-pipeline.mjs TECOS_ROOT PACKET REPORT.json [BAZC.COM]');
const h = await createHarness(root, packet);

const VARS = ['I%', 'J%', 'K%'];
const same = (p, q) => p.error === q.error && p.value === q.value;

function hostChecks(r) {
  const opt = {condition: r.condition};
  for (const env of environments(r.recorded)) {
    const original = reference(r.recorded, env, undefined, opt);
    assert.ok(!original.inexact, r.text + ' reaches f32 rounding at ' + JSON.stringify(env));
    if (!r.rpn) continue;
    const trace = [];
    const rewritten = reference(r.rpn, env, trace, opt);
    assert.ok(same(original, rewritten), r.text + ' rewrite changes ' + JSON.stringify([env, original, rewritten]));
    if (r.facts) trace.forEach((v, i) => {
      const [lo, hi] = bounds(r.facts[i]);
      assert.ok(v >= lo && v <= hi, r.text + ' value ' + v + ' outside ' + formatDescriptor(r.facts[i]) + ' at step ' + i);
    });
  }
}

function runNative(r) {
  // A condition's code falls through when true and jumps to FALSE when
  // not, so the store gets -1 or 0.
  const tail = r.condition ? ['  ld hl,65535', '  jr STORE', 'FALSE:', '  ld hl,0', 'STORE:'] : [];
  const source = ['  org $0100', ...r.lines.map(l => l.endsWith(':') ? l : '  ' + l), ...tail,
    '  ld (V_A),hl', 'DONE:', '  halt', 'RANGEERR:', '  halt',
    'V_I:', '  dw 0', 'V_J:', '  dw 0', 'V_K:', '  dw 0', 'V_A:', '  dw 0',
    '  db "RNGE"', '  dw DONE,RANGEERR,V_I,V_J,V_K,V_A', ''].join('\n');
  const {bytes} = h.assemble(source, 'RNGPIPE');
  const image = Buffer.from(bytes), marker = image.lastIndexOf('RNGE');
  const [done, error, ci, cj, ck, target] = [0, 1, 2, 3, 4, 5].map(i => image.readUInt16LE(marker + 4 + 2 * i));
  const machine = h.boot(h.card()), cpu = machine.cpu.cpu, write = machine.cpu.hardware.memWrite;
  for (let i = 0; i < marker; i++) write(0x100 + i, image[i]);
  const put = (cell, x) => { write(cell, x & 0xff); write(cell + 1, (x >> 8) & 0xff); };
  let minCycles = Infinity, maxCycles = 0, errors = 0, runs = 0;
  for (const env of environments(r.recorded)) {
    const expected = reference(r.recorded, env, undefined, {condition: r.condition});
    put(ci, env['I%']); put(cj, env['J%']); put(ck, env['K%']); put(target, 0x5aa5);
    cpu.pc = 0x100;
    const start = machine.cycles;
    machine.runUntil(() => machine.pc === done || machine.pc === error, 2000, r.text);
    runs++;
    const stored = machine.read(target) | machine.read(target + 1) << 8;
    const at = r.text + ' at ' + JSON.stringify(env);
    if (expected.error) {
      assert.equal(expected.error, 'IQ', r.text + ' only ILLEGAL QUANTITY is admitted');
      assert.equal(machine.pc, error, at + ' should fail');
      assert.equal(stored, 0x5aa5, at + ' stored before failing');
      errors++;
      continue;
    }
    assert.equal(machine.pc, done, at + ' failed');
    assert.equal(stored, expected.value & 0xffff, at + ' wrong');
    const cycles = machine.cycles - start;
    minCycles = Math.min(minCycles, cycles);
    maxCycles = Math.max(maxCycles, cycles);
  }
  assert.deepEqual(machine.violations, []);
  return {bytes: done - 0x100, minCycles, maxCycles, errors, runs};
}

// The current compiler, with errors trapped: every I%, or every 257th
// against each sample of J% and K%.
function runBaseline(r) {
  const names = new Set(r.recorded.filter(o => o.op === 'load').map(o => o.name));
  const js = names.has('J%') ? SAMPLES : [0], ks = names.has('K%') ? [-32768, -1, 0, 1, 32767] : [0];
  const stride = names.size > 1 ? 257 : 1;
  const program = '10 ON ERROR GOTO 100\n15 DIM S%(' + (js.length - 1) + '),T%(' + (ks.length - 1) + ')\n' +
    '16 FOR N=0 TO ' + (js.length - 1) + ':READ S%(N):NEXT N:FOR N=0 TO ' + (ks.length - 1) + ':READ T%(N):NEXT N\n' +
    '20 C%=0:E=0:F%=0:G=0\n25 FOR M=0 TO ' + (ks.length - 1) + ':K%=T%(M):FOR L=0 TO ' + (js.length - 1) + ':J%=S%(L)\n' +
    '30 FOR K=-32768 TO 32767 STEP ' + stride + ':I%=K\n' +
    (r.condition ? '40 IF ' + r.text + ' THEN A%=-1 ELSE A%=0\n45 C%=C% XOR A%\n' : '40 A%=' + r.text + ':C%=C% XOR A%\n') +
    '50 NEXT K:NEXT L:NEXT M:PRINT C%;E;F%;G:END\n' +
    '100 E=E+1:F%=F% XOR I%:G=G+ERR:ON ERROR GOTO 100:RESUME 50\n' +
    '200 DATA ' + [...js, ...ks].join(',') + '\n';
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
  // ERR is 5 for ILLEGAL QUANTITY and 11 for DIVISION BY ZERO.
  let c = 0, e = 0, f = 0, g = 0;
  for (const k of ks) for (const j of js) for (let x = -32768; x <= 32767; x += stride) {
    const ref = reference(r.recorded, {'I%': x, 'J%': j, 'K%': k}, undefined, {condition: r.condition});
    if (ref.error) { assert.ok(ref.error === 'IQ' || ref.error === 'DIV0'); e++; f ^= x; g += ref.error === 'IQ' ? 5 : 11; } else c ^= ref.value;
  }
  const signed = n => ((n & 0xffff) ^ 0x8000) - 0x8000;
  const expected = [signed(c), e, signed(f), g];
  assert.deepEqual(got.slice(1).map(Number), expected, r.text + ' reference differs from BAZC');
  return {checksum: expected[0], errors: e, stride};
}

const rows = [];
for (const fixture of FIXTURES) {
  const r = compile(fixture.text, {condition: fixture.condition});
  r.condition = !!fixture.condition;
  assert.equal(r.admitted, fixture.admit, fixture.text + ': ' + (r.reason ?? 'admitted'));
  const row = {text: r.text, note: fixture.note, admitted: r.admitted, reason: r.reason,
    recorded: r.recorded && formatRpn(r.recorded), rewritten: r.rpn && formatRpn(r.rpn), rewrites: r.log,
    facts: r.facts?.map(formatDescriptor), code: r.lines, checks: r.checks};
  // Elements need AR_ONE, BAZC's runtime, so they run natively in
  // qualify-native-slice.mjs's range group instead.
  const referable = r.recorded && r.recorded.every(o => o.op !== 'div' && o.op !== 'elem' && (o.op !== 'load' || VARS.includes(o.name)));
  if (referable) hostChecks(r);
  // Code calling the runtime's I16IDV or I16MOD runs only through the
  // compiler, in runBaseline.
  if (r.admitted && referable && !r.lines.some(l => l.startsWith('call I16'))) Object.assign(row, runNative(r));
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
writeFileSync(reportPath, JSON.stringify({kind: 'range-pipeline-qualification', inputs: 'every I%; J% and K% sampled',
  baselineCompiler: bazc ?? null, rows}, null, 1) + '\n');
console.log(JSON.stringify({fixtures: rows.length, admitted: rows.filter(r => r.admitted).length,
  native: rows.filter(r => r.bytes !== undefined).length, baselineChecked: rows.filter(r => r.baseline).length}));
