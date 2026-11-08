// Saved-DATA discriminators only. Source offer: UNRUN until root allocation.
import { readFileSync, openSync, writeFileSync, fsyncSync, closeSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual as same } from 'node:util';
import { PIN } from './observe.mjs';
import { WitnessError, hash, projectTrace, validateTrace, compareDeclarations, validateGenerationTarget } from './compare.mjs';

const FIXTURE_SHA = '76514e55f0383e31042a8a9b6c8f56752876d60f606332e613846b8992fa770d';
const CORE_SHA = 'b87fd8dfa4b8160b885b4b50f82c8785960b23879db3829fd66342581969a603';
const need = (value, code) => { if (!value) throw new Error(`Control source/DATA mismatch: ${code}`); };
const clone = value => structuredClone(value);
function payload(row) {
  need(row && row.mode === '0644' && typeof row.base64 === 'string', 'payload row');
  const bytes = Buffer.from(row.base64, 'base64');
  need(bytes.toString('base64') === row.base64 && bytes.length === row.bytes && hash(bytes) === row.sha256, 'exact payload bytes');
  return bytes;
}
function fixture() {
  const bytes = readFileSync(new URL('./legacy.dat', import.meta.url)); need(hash(bytes) === FIXTURE_SHA, 'fixture hash');
  const data = JSON.parse(bytes);
  need(data.kind === 'thorium-owner-legacy-fixtures-v1' && data.legacyReturnPcSpMissing === true && data.nativeComplete === false, 'legacy scope');
  need(same(data.cases.map(c => c.id), ['NO02', 'NO05', 'NO06', 'NO07B']), 'four named actual cases');
  const coreBytes = payload(data.core); need(hash(coreBytes) === CORE_SHA, 'real core container');
  const core = JSON.parse(coreBytes); need(core.artifactSha256 === PIN.coreArtifactSha256 && Object.keys(core.symbols).length === 823, 'real core ABI');
  return { data, core };
}
function decoded(id) {
  const { data, core } = fixture(), item = data.cases.find(c => c.id === id);
  need(item?.mode === 'on' && item.legacyReturnPcSpMissing === true, 'actual observed legacy case');
  const names = ['facts.json', 'native-events.jsonl', 'raw-d8.json', 'raw-generation.json', 'raw-project.json'];
  need(same(Object.keys(item.files).sort(), names), 'five exact payloads');
  const files = new Map(Object.entries(item.files).map(([name, row]) => [name, payload(row)]));
  const text = files.get('native-events.jsonl').toString('utf8'); need(text.endsWith('\n'), 'actual JSONL EOF');
  const events = text.slice(0, -1).split('\n').map(line => JSON.parse(line));
  need(events.filter(e => e.stage === 'return').every(e => e.pc === undefined && e.sp === undefined), 'legacy returns untouched');
  return { events, core, project: JSON.parse(files.get('raw-project.json')), generation: JSON.parse(files.get('raw-generation.json')),
    d8: JSON.parse(files.get('raw-d8.json')), facts: JSON.parse(files.get('facts.json')) };
}
function projected(id) {
  const c = decoded(id);
  const p = projectTrace({ ...c, symbols: c.core.symbols, legacy: true, selection: 'all', sealedEntry: c.facts.entry });
  need(same(c.facts.observation.declarations.map(d => d.call), p.declarations.map(d => d.call)), 'actual semantic call anchors');
  return p;
}
const at = (p, call) => { const d = p.declarations.find(d => d.call === call); need(d, `logical call ${call}`); return d; };

function manualAnchors(id, p) {
  const expected = { NO02: [27, 12, 6, 4, [0, 2], ['ONE', 'TWO']], NO05: [25, 11, 5, 3, [0, 1], ['ONE', 'TWO']],
    NO06: [14, 6, 3, 2, [0], ['MIXED', 'MINUS']], NO07B: [16, 7, 3, 2, [0], ['ONE']] }[id];
  need(p.events.length === expected[0] && p.raw.calls.size === expected[1] && p.raw.returns.size === expected[1] &&
    p.rawOrder.length === expected[2] && p.declarations.length === expected[3] && same(p.ownerEpochs, expected[4]) && same(p.symbolOrder, expected[5]), `${id} independent counts/order`);
  if (id === 'NO02') need(at(p, 10).record === 40952 && at(p, 23).record === 40952 && at(p, 10).owner === 1 && at(p, 23).owner === 14 &&
    at(p, 10).ownerOccurrence === 0 && at(p, 23).ownerOccurrence === 2 && at(p, 23).source.offset === 29, 'NO02 reused pointer/distinct epochs');
  if (id === 'NO05') need(at(p, 1).value === 256 && at(p, 10).value === 256 && at(p, 1).record !== at(p, 10).record &&
    at(p, 19).owner === 10 && at(p, 19).ownerOccurrence === 1, 'NO05 equal-address owners');
  if (id === 'NO06') need(at(p, 1).name === 'MiXeD' && at(p, 10).name === 'Minus' && at(p, 10).kind === 'constant' &&
    at(p, 10).value === 65535 && at(p, 10).signed === true && at(p, 10).recordSignedAtReturn === false && p.raw.end.owner === 1, 'NO06 exact spelling/signed stage/no EQU reset');
  if (id === 'NO07B') need(at(p, 1).source.part === 1 && at(p, 1).source.logicalIdentity === 'b.asm' && at(p, 10).source.part === 0 &&
    at(p, 10).source.logicalIdentity === 'a.asm' && at(p, 10).source.offset === 17 && at(p, 10).owner === 1 &&
    p.parts[0].originalBytes[0] === 37 && p.parts[0].compilerBytes[0] === 59 && p.entryEvidence.sealedEntry === 'a.asm' &&
    p.entryEvidence.rendererInputsEntry === 'b.asm' && p.entryEvidence.rendererNamesSealedRoot === false, 'NO07B native include/order/preparation/entry distinction');
}

export function runControls() {
  const results = [];
  const pass = (name, scope, action) => { const detail = action(); results.push({ name, scope, outcome: 'PASS_EXPECTED_POSITIVE', detail: detail ?? null, nativeComplete: false }); };
  const reject = (name, scope, code, action) => {
    let error;
    try { action(); } catch (e) { error = e; }
    need(error instanceof WitnessError && error.code === code, `${name}: expected ${code}, got ${error?.code ?? error?.message ?? 'no rejection'}`);
    results.push({ name, scope, outcome: 'PASS_EXPECTED_REJECTION', expectedCode: code, actualCode: error.code, nativeComplete: false });
  };
  for (const id of ['NO02', 'NO05', 'NO06', 'NO07B']) pass(`${id}-legacy-projection`, 'ACTUAL_LEGACY_DECLARATION_DATA_ONLY', () => {
    const a = projected(id), b = projected(id); manualAnchors(id, a); manualAnchors(id, b);
    return compareDeclarations(a, b);
  });
  reject('wrong-equal-address-owner', 'MUTATED_LOGICAL_PROJECTION', 'declaration-owner', () => {
    const a = projected('NO05'), b = projected('NO05'); at(b, 19).ownerOccurrence = 0; compareDeclarations(a, b);
  });
  reject('dropped-reused-pointer-local', 'MUTATED_LOGICAL_PROJECTION', 'declaration-count', () => {
    const a = projected('NO02'), b = projected('NO02'); b.declarations = b.declarations.filter(d => d.call !== 23); compareDeclarations(a, b);
  });
  reject('repeated-local-occurrence', 'MUTATED_LOGICAL_PROJECTION', 'declaration-count', () => {
    const a = projected('NO02'), b = projected('NO02'); b.declarations.push(clone(at(b, 23))); compareDeclarations(a, b);
  });
  reject('case-only-local-rename', 'MUTATED_LOGICAL_PROJECTION', 'declaration-spelling', () => {
    const a = projected('NO02'), b = projected('NO02'), d = at(b, 23); d.name = '.P'; d.source.spelling = '.P'; compareDeclarations(a, b);
  });
  reject('mixed-case-global-rename', 'MUTATED_LOGICAL_PROJECTION', 'declaration-spelling', () => {
    const a = projected('NO06'), b = projected('NO06'), d = at(b, 1); d.name = 'MIXED'; d.source.spelling = 'MIXED'; compareDeclarations(a, b);
  });
  reject('stale-include-coordinate', 'MUTATED_LOGICAL_PROJECTION', 'source-spelling', () => {
    const a = projected('NO07B'), b = projected('NO07B'), d = at(b, 10);
    d.source = { ...clone(at(b, 1).source), spelling: d.name }; compareDeclarations(a, b);
  });
  reject('out-of-range-coordinate', 'MUTATED_LOGICAL_PROJECTION', 'source-offset-range', () => {
    const a = projected('NO02'), b = projected('NO02'); at(b, 23).source.offset = 39; compareDeclarations(a, b);
  });
  reject('stale-line-coordinate', 'MUTATED_LOGICAL_PROJECTION', 'source-line-column', () => {
    const a = projected('NO02'), b = projected('NO02'); at(b, 23).source.line = 4; compareDeclarations(a, b);
  });
  reject('missing-occurrence-map-row', 'MUTATED_OCCURRENCE_MAP', 'complete-occurrence-map', () => {
    const a = projected('NO02'), b = projected('NO02');
    compareDeclarations(a, b, { mapping: [{ baseline: 0, current: 0 }, { baseline: 1, current: 1 }, { baseline: 2, current: 2 }] });
  });
  reject('wrong-native-insertion-order', 'MUTATED_LOGICAL_PROJECTION', 'native-insertion-order', () => {
    const a = projected('NO05'), b = projected('NO05'); b.symbolOrder.reverse(); compareDeclarations(a, b);
  });
  reject('lost-signed-EQU-stage', 'MUTATED_LOGICAL_PROJECTION', 'declaration-kind-value', () => {
    const a = projected('NO06'), b = projected('NO06'), d = at(b, 10); d.signed = d.recordSignedAtReturn; compareDeclarations(a, b);
  });
  reject('strict-validator-rejects-untouched-legacy', 'ACTUAL_LEGACY_SHAPE_NOT_UPGRADED', 'observed-return-pcsp-missing-or-shape', () => {
    const c = decoded('NO02'); validateTrace(c.events, c.project.parts, c.core.symbols, { legacy: false, selection: 'all' });
  });

  // Constructed return fields below test shape and pairing only. None is an
  // observation and no augmented event is written into the retained fixture.
  const synthetic = () => {
    const c = decoded('NO02'), events = clone(c.events), calls = new Map(events.filter(e => e.stage === 'call').map(e => [e.sequence, e]));
    for (const e of events) if (e.stage === 'return') { e.pc = calls.get(e.call).returnPc; e.sp = calls.get(e.call).returnSp; }
    return { ...c, events, provenance: 'SYNTHETIC_RETURN_SHAPE_CLONE', productionWitness: false };
  };
  pass('synthetic-return-shape-positive', 'SYNTHETIC_RETURN_SHAPE_CLONE', () => {
    const c = synthetic(); validateTrace(c.events, c.project.parts, c.core.symbols, { selection: 'all' });
    return { productionWitness: false, observedReturnFields: false };
  });
  const shapes = [
    ['pc-mismatch', 'observed-return-pcsp-pair', e => { e.pc = (e.pc + 1) & 65535; }],
    ['sp-mismatch', 'observed-return-pcsp-pair', e => { e.sp = (e.sp + 2) & 65535; }],
    ['pc-missing', 'observed-return-pcsp-missing-or-shape', e => { delete e.pc; }],
    ['sp-missing', 'observed-return-pcsp-missing-or-shape', e => { delete e.sp; }],
    ['pc-not-integer', 'observed-return-pcsp-missing-or-shape', e => { e.pc = 1.5; }],
    ['sp-out-of-range', 'observed-return-pcsp-missing-or-shape', e => { e.sp = 65536; }],
  ];
  for (const [name, code, mutate] of shapes) reject(`synthetic-${name}`, 'SYNTHETIC_RETURN_SHAPE_CLONE', code, () => {
    const c = synthetic(); mutate(c.events.find(e => e.stage === 'return'));
    validateTrace(c.events, c.project.parts, c.core.symbols, { selection: 'all' });
  });
  reject('changed-global-D8-range', 'MUTATED_RENDERER_DATA', 'd8-global-range', () => {
    const c = decoded('NO02'); c.d8.segments[0].end += 1;
    projectTrace({ ...c, symbols: c.core.symbols, legacy: true, selection: 'all', sealedEntry: c.facts.entry, base: c.facts.base });
  });
  reject('legacy-capacity-contradicts-fixed-capture', 'ACTUAL_LEGACY_TARGET_DIFFERENCE', 'generation-target-fixed-join', () => {
    const c = decoded('NO02');
    need(c.generation.target.start === 256 && c.generation.target.capacity === 65280, 'unchanged legacy target anchors');
    validateGenerationTarget(c.generation);
  });
  need(results.length === 25 && hash(readFileSync(new URL('./legacy.dat', import.meta.url))) === FIXTURE_SHA, 'finite census/fixture unchanged');
  return { state: 'FINITE_DATA_CONTROLS_ONLY', nativeComplete: false, productionWitness: false, fixtureSha256: FIXTURE_SHA,
    legacyPositiveCases: 4, expectedNegativeCases: 14, syntheticShapeCases: 7, results,
    retainedLegacyChronology: { events: 82, calls: 36, returns: 36, ownerResets: 6, ends: 4, rawDeclarations: 17, logicalDeclarations: 11 },
    limitations: ['Legacy returns have no observed pc/sp and remain legacy.', 'Synthetic fields are constructed shape DATA, not native observations.',
      'No complete TAS/TED baseline/current comparison or TDB local-coordinate qualification follows.'] };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [output, ...rest] = process.argv.slice(2); need(output && rest.length === 0, 'one fresh output path');
    const result = runControls(), fd = openSync(output, 'wx', 0o644);
    try { writeFileSync(fd, JSON.stringify(result) + '\n'); fsyncSync(fd); } finally { closeSync(fd); }
    console.log(JSON.stringify({ state: result.state, controls: result.results.length, nativeComplete: false }));
  } catch (error) { console.error(error.stack ?? String(error)); process.exitCode = 70; }
}
