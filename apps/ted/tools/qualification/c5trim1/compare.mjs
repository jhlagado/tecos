// Prospective exact KD249 conjunction. This module never assembles or runs Z80.
import {createHash} from 'node:crypto';

export const sha = bytes => createHash('sha256').update(bytes).digest('hex');
export const canon = value => JSON.stringify(value && typeof value === 'object'
  ? Array.isArray(value) ? value.map(v => JSON.parse(canon(v)))
    : Object.fromEntries(Object.keys(value).sort().map(k => [k, JSON.parse(canon(value[k]))]))
  : value);
export function need(ok, message) { if (!ok) throw new Error(message); }
export function bytes64(text) {
  need(typeof text === 'string' && text.length <= 600000, 'bounded base64 string');
  const bytes = Buffer.from(text, 'base64');
  need(bytes.toString('base64') === text, 'canonical base64');
  return bytes;
}
export function deepFreeze(value) {
  if (value && typeof value === 'object') { for (const v of Object.values(value)) deepFreeze(v); Object.freeze(value); }
  return value;
}
export function rawMap(text64) {
  const bytes = bytes64(text64);
  need(bytes.length <= 32768 && bytes.at(-1) === 26, 'bounded actual SYM terminal byte');
  const text = bytes.subarray(0, -1).toString('ascii');
  need(Buffer.from(text, 'ascii').equals(bytes.subarray(0, -1)) && text.endsWith('\r\n'), 'SYM ASCII CRLF framing');
  const rows = text.slice(0, -2).split('\r\n'), map = {};
  for (const row of rows) {
    const match = /^([0-9A-F]{4}) ([A-Za-z][A-Za-z0-9_]*)$/.exec(row);
    need(match && !Object.hasOwn(map, match[2]), 'valid unique actual SYM row');
    map[match[2]] = Number.parseInt(match[1], 16);
  }
  return map;
}
export function encodeRaw(map) {
  return Buffer.from(Object.entries(map).map(([name, value]) => {
    need(/^[A-Za-z][A-Za-z0-9_]*$/.test(name) && Number.isInteger(value) && value >= 0 && value <= 65535, 'valid mutation raw row');
    return value.toString(16).toUpperCase().padStart(4, '0') + ' ' + name + '\r\n';
  }).join('') + '\x1a', 'ascii').toString('base64');
}
function json64(value) { return JSON.parse(bytes64(value).toString('utf8')); }
function exact(a, b) { return canon(a) === canon(b); }
function keys(value, expected) { return exact(Object.keys(value).sort(), Object.keys(expected).sort()); }
function scheduled(old, rows) {
  const answer = structuredClone(old);
  for (const row of rows) {
    need(row.before === null ? !Object.hasOwn(answer, row.name) : answer[row.name] === row.before, 'schedule before: ' + row.name);
    if (row.after === null) delete answer[row.name]; else answer[row.name] = row.after;
  }
  return answer;
}
export class PreservationRejection extends Error {
  constructor(code) { super(code); this.name = 'PreservationRejection'; this.code = code; }
}
function rejectUnless(ok, reason) { if (!ok) throw new PreservationRejection(reason); }

export function prepareOracle(baseline, selected, policy) {
  // Validate the complete old/new pair independently of any control invocation.
  need(baseline.schema === 'C5_EXACT_PRESERVATION_INPUT_V1' && selected.schema === baseline.schema, 'reference schema');
  const s = policy.schedule;
  need(policy.sourceNames.length === 25 && new Set(policy.sourceNames).size === 25 &&
    exact(Object.keys(selected.sources).sort(), [...policy.sourceNames].sort()) && keys(baseline.sources, selected.sources), '25-source census');
  need(sha(bytes64(baseline.sources['editor-save.asm'])) === s.sourceOnlyChange.beforeSha256 &&
    sha(bytes64(selected.sources['editor-save.asm'])) === s.sourceOnlyChange.proposedSha256, 'exact SAVE endpoints');
  need(s.unchangedSources.length === 24, '24 source schedule');
  for (const row of s.unchangedSources) need(sha(bytes64(selected.sources[row.file])) === row.sha256 &&
    baseline.sources[row.file] === selected.sources[row.file], 'unchanged source: ' + row.file);
  need(sha(bytes64(selected.sources['editor-command.asm'])) === policy.approvedCommandSha256, 'exact approved COMNAME');
  const oldRaw = rawMap(baseline.rawSymBytesBase64), raw = rawMap(selected.rawSymBytesBase64);
  need(Object.keys(oldRaw).length === 1023 && Object.keys(raw).length === 1021 && s.rawSymbolChanges.length === 20 &&
    exact(scheduled(oldRaw, s.rawSymbolChanges), raw), 'complete 20-row raw delta');
  const oldFixture = json64(baseline.fixtureBytesBase64), fixture = json64(selected.fixtureBytesBase64);
  const oldLedger = json64(baseline.ledgerBytesBase64), ledger = json64(selected.ledgerBytesBase64);
  const expectedFixture = scheduled(oldFixture.symbols, s.fixtureSymbolChanges);
  for (const row of s.newRawEntries) { need(!Object.hasOwn(expectedFixture, row.name), 'new fixture name'); expectedFixture[row.name] = row.value; }
  need(s.fixtureSymbolChanges.length === 18 && exact(expectedFixture, fixture.symbols) && Object.keys(fixture.symbols).length === 1021, 'complete fixture schedule');
  const expectedLedger = structuredClone(oldLedger);
  need(Object.keys(s.retiredPrivateEntries).length === 4, 'four retired aliases');
  for (const [alias, target] of Object.entries(s.retiredPrivateEntries)) {
    need(expectedLedger[alias] === target && !Object.hasOwn(raw, target) && !Object.hasOwn(fixture.symbols, alias), 'retired exact alias');
    delete expectedLedger[alias];
  }
  need(exact(expectedLedger, ledger) && Object.keys(oldLedger).length === 593 && Object.keys(ledger).length === 589, 'complete four-row ledger delta');
  need(Object.keys(policy.fixedStorage).length === 240 && exact(baseline.fixedStorage, policy.fixedStorage) && exact(selected.fixedStorage, policy.fixedStorage), 'fixed 240 storage declaration');
  for (const [name, value] of Object.entries(policy.fixedStorage)) need(oldRaw[name] === value && raw[name] === value, 'fixed storage reference: ' + name);
  need(sha(bytes64(baseline.nativeBytesBase64)) === s.baselineComSha256 &&
    bytes64(selected.nativeBytesBase64).length === s.proposedNative.bytes &&
    sha(bytes64(selected.nativeBytesBase64)) === s.proposedNative.sha256 &&
    sha(bytes64(selected.rawSymBytesBase64)) === s.proposedNative.symSha256, 'exact native reference bytes');
  for (const [name, value] of Object.entries(fixture.symbols)) need(raw[(ledger[name] ?? name).toUpperCase()] === value, 'all fixture/raw/ledger joins: ' + name);
  for (const [name, value] of Object.entries(oldFixture.symbols)) need(oldRaw[(oldLedger[name] ?? name).toUpperCase()] === value, 'old fixture/raw/ledger join: ' + name);
  need(exact(oldFixture.accounts, fixture.accounts), 'historical accounts unchanged');
  need(oldFixture.binaryBase64 === baseline.nativeBytesBase64 && oldFixture.sha256 === s.baselineComSha256 &&
    oldFixture.bytes === bytes64(baseline.nativeBytesBase64).length && oldFixture.artifactBytes === oldFixture.bytes, 'old fixture artifact joins');
  for (const [name, value] of Object.entries(oldFixture.sourceSha256)) need(value === sha(bytes64(baseline.sources[name])), 'old fixture source join: ' + name);
  for (const [name, value] of Object.entries(baseline.resource)) need(oldRaw[(oldLedger[name] ?? name).toUpperCase()] === value, 'old resource/raw join: ' + name);
  for (const [name, value] of Object.entries(fixture.sourceSha256)) need(value === sha(bytes64(selected.sources[name])), 'fixture source join: ' + name);
  need(fixture.binaryBase64 === selected.nativeBytesBase64 && fixture.sha256 === s.proposedNative.sha256 &&
    fixture.bytes === s.proposedNative.bytes && fixture.artifactBytes === s.proposedNative.bytes, 'fixture artifact joins');
  need(exact(selected.resource, baseline.resource) && Object.keys(selected.resource).length === 18, 'full resource reference');
  for (const [name, value] of Object.entries(selected.resource)) need(raw[(ledger[name] ?? name).toUpperCase()] === value, 'resource/raw join: ' + name);
  const r = selected.resource, f = policy.floors;
  need(r.EditorCodeBase === 256 && r.EditorCodeLimit === 9216 && r.EditorImmutableEnd === 9215 &&
    r.EditorResidentEnd === 9215 && r.EditorCodeEnd === 8835 && r.EditorSaveCodeEnd-r.EditorSaveCodeStart === s.proposedNative.saveBytes &&
    r.EditorCodeLimit-r.EditorResidentEnd === s.proposedNative.codeGap && r.EditorStackSize === f.stack &&
    r.EditorTextMinimum === f.s && r.EditorTextBase === 13802 && r.EditorResidentEnd <= f.sLimit &&
    f.textFloor === 33052 && f.growthMaximum === 160 && f.base === 8189 && f.oldEnd === 9728 &&
    f.bdos === 47110 && f.stack === 256 && f.residentRoom === 0 && f.added === 3478 && f.abiMajor === 5 &&
    f.qualificationRomSha256 === 'a3dd9ee9763d94efff6b7a93a2cc8f9d7300f04a3e57f5cd0a5f24868f8ed6bb', 'exact floors; CodeEnd is not COM length');
  need(selected.qualificationOs === policy.qualificationOs && baseline.qualificationOs === policy.qualificationOs &&
    exact(selected.floors, policy.floors) && exact(baseline.floors, policy.floors) &&
    exact(selected.historicalPolicy, policy.historicalPolicy) && exact(baseline.historicalPolicy, policy.historicalPolicy), 'OS and unchanged original floors/policy');
  need(selected.application.strategy === 'narrow-three-paths' && exact(selected.application.changedPaths, policy.applicationPaths) &&
    exact(selected.application.generatedOutputs, []) && exact(selected.application, baseline.application), 'narrow reference application');
  deepFreeze(baseline); deepFreeze(selected); deepFreeze(policy);
  return deepFreeze({baseline, selected, policy, raw, fixture, ledger});
}

export function amendedPreservation(input, oracle) {
  const {selected: expected, policy, raw: expectedRaw, fixture: expectedFixture, ledger: expectedLedger} = oracle;
  // Structural failures are not negative-control credit. Counterinputs are complete.
  need(input && input.schema === expected.schema && keys(input, expected), 'complete input schema');
  for (const name of ['sources','resource','fixedStorage','floors','historicalPolicy','application']) need(input[name] && typeof input[name] === 'object', 'input object: ' + name);
  const raw = rawMap(input.rawSymBytesBase64), fixture = json64(input.fixtureBytesBase64), ledger = json64(input.ledgerBytesBase64);
  need(fixture && typeof fixture.symbols === 'object' && ledger && typeof ledger === 'object', 'complete fixture and ledger');
  rejectUnless(input.qualificationOs === policy.qualificationOs, 'QUALIFICATION_OS');
  rejectUnless(exact(input.application, expected.application), 'APPLICATION_FENCE');
  rejectUnless(exact(input.floors, policy.floors), 'FLOOR_SCHEDULE');
  rejectUnless(exact(input.historicalPolicy, policy.historicalPolicy), 'HISTORICAL_POLICY');
  for (const [name, value] of Object.entries(expected.resource)) rejectUnless(input.resource[name] === value, 'RESOURCE_VALUE:' + name);
  rejectUnless(keys(input.resource, expected.resource), 'RESOURCE_NAMES');
  rejectUnless(keys(input.sources, expected.sources), 'SOURCE_NAMES');
  rejectUnless(sha(bytes64(input.sources['editor-command.asm'])) === policy.approvedCommandSha256, 'COMNAME_HASH');
  for (const name of policy.sourceNames) rejectUnless(sha(bytes64(input.sources[name])) === sha(bytes64(expected.sources[name])), 'SOURCE_HASH:' + name);
  rejectUnless(input.nativeBytesBase64 === expected.nativeBytesBase64, 'NATIVE_BYTES');
  for (const [alias, target] of Object.entries(policy.schedule.retiredPrivateEntries)) {
    rejectUnless(!Object.hasOwn(raw, target), 'RETIRED_RAW:' + target);
    rejectUnless(!Object.hasOwn(ledger, alias), 'RETIRED_ALIAS:' + alias);
  }
  for (const [name, value] of Object.entries(policy.fixedStorage)) rejectUnless(raw[name] === value && input.fixedStorage[name] === value, 'STORAGE_VALUE:' + name);
  rejectUnless(keys(input.fixedStorage, policy.fixedStorage), 'STORAGE_NAMES');
  for (const name of Object.keys(raw)) rejectUnless(Object.hasOwn(expectedRaw, name), 'RAW_UNEXPECTED:' + name);
  for (const [name, value] of Object.entries(expectedRaw)) {
    rejectUnless(Object.hasOwn(raw, name), 'RAW_MISSING:' + name);
    rejectUnless(raw[name] === value, 'RAW_VALUE:' + name);
  }
  rejectUnless(input.rawSymBytesBase64 === expected.rawSymBytesBase64, 'RAW_ARTIFACT_BYTES');
  for (const row of policy.schedule.fixtureSymbolChanges) rejectUnless(row.after === null ? !Object.hasOwn(fixture.symbols, row.name) : fixture.symbols[row.name] === row.after, 'FIXTURE_SYMBOL:' + row.name);
  for (const row of policy.schedule.newRawEntries) rejectUnless(fixture.symbols[row.name] === row.value, 'FIXTURE_SYMBOL:' + row.name);
  rejectUnless(exact(fixture.symbols, expectedFixture.symbols), 'FIXTURE_SYMBOL_DICTIONARY');
  rejectUnless(exact(ledger, expectedLedger), 'LEDGER_COMPLETE');
  rejectUnless(input.ledgerBytesBase64 === expected.ledgerBytesBase64, 'LEDGER_ARTIFACT_BYTES');
  rejectUnless(exact(fixture, expectedFixture) && input.fixtureBytesBase64 === expected.fixtureBytesBase64, 'FIXTURE_COMPLETE_BYTES');
  // All joins were independently established from the full pair in prepareOracle.
  // Exact artifacts above carry those joins for every candidate, with no file waiver.
  return {accepted:true, reason:'EXACT_KD249_CONJUNCTION', sources:25, rawSymbols:1021, fixtureSymbols:1021,
    ledgerAliases:589, storageValues:240, rawChanges:20, fixtureChanges:18, retiredAliases:4,
    generatedOrRebuilt:false, gateRegistered:false, productQualified:false};
}

export function mutate(selected, baseline, alternate, mutation) {
  const out = structuredClone(selected), m = mutation;
  const jsonMutation = (field, update) => { const value = json64(out[field]); update(value); out[field] = Buffer.from(JSON.stringify(value) + '\n').toString('base64'); };
  const flip = value => { const b = bytes64(value); need(Number.isInteger(m.offset) && m.offset >= 0 && m.offset < b.length && m.xor === 1, 'concrete byte mutation'); b[m.offset] ^= m.xor; return b.toString('base64'); };
  switch (m.kind) {
    case 'source-byte': need(Object.hasOwn(out.sources,m.file), 'known source mutation'); out.sources[m.file] = flip(out.sources[m.file]); break;
    case 'native-byte': out.nativeBytesBase64 = flip(out.nativeBytesBase64); break;
    case 'raw-set': { const raw=rawMap(out.rawSymBytesBase64); raw[m.name]=m.value; out.rawSymBytesBase64=encodeRaw(raw); break; }
    case 'raw-delete': { const raw=rawMap(out.rawSymBytesBase64); need(Object.hasOwn(raw,m.name),'existing raw deletion'); delete raw[m.name]; out.rawSymBytesBase64=encodeRaw(raw); break; }
    case 'ledger-set': jsonMutation('ledgerBytesBase64', v => { v[m.name]=m.value; }); break;
    case 'fixture-symbol-set': jsonMutation('fixtureBytesBase64', v => { v.symbols[m.name]=m.value; }); break;
    case 'resource-set': out.resource[m.name]=m.value; break;
    case 'trim0-source-native': out.sources['editor-save.asm']=alternate.saveBytesBase64; out.nativeBytesBase64=alternate.nativeBytesBase64; break;
    case 'qualification-os': out.qualificationOs=m.value; break;
    case 'whole-tree-restore': out.application={strategy:'restore-whole-tree',restoreCommit:m.restoreCommit,changedPaths:m.changedPaths,generatedOutputs:[]}; break;
    case 'old-fixture-native': out.fixtureBytesBase64=baseline.fixtureBytesBase64; out.nativeBytesBase64=baseline.nativeBytesBase64; break;
    default: throw new Error('unsupported mutation ' + m.kind);
  }
  return out;
}

export function verifyUnifiedPatch(original, current, diff) {
  // Literal U0 patch validation only; not an assembler or general source parser.
  need(original.endsWith('\n') && current.endsWith('\n') && diff.endsWith('\n'), 'LF patch inputs');
  const old=original.slice(0,-1).split('\n'), lines=diff.slice(0,-1).split('\n');
  need(lines[0].startsWith('--- ') && lines[1].startsWith('+++ '), 'two patch headers');
  let at=0, i=2; const result=[];
  while (i<lines.length) {
    const h=/^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@$/.exec(lines[i++]); need(h,'literal U0 hunk');
    const oc=h[2]===undefined?1:Number(h[2]), nc=h[4]===undefined?1:Number(h[4]);
    const start=Number(h[1])-(oc===0?0:1), newStart=Number(h[3])-(nc===0?0:1);
    need(start>=at && start<=old.length,'ordered patch location'); result.push(...old.slice(at,start)); at=start;
    need(result.length===newStart,'new patch location'); let removed=0,added=0;
    while(i<lines.length && !lines[i].startsWith('@@ ')) {
      const row=lines[i++];
      if(row.startsWith('-')) { need(old[at]===row.slice(1),'exact removed line'); at++;removed++; }
      else if(row.startsWith('+')) { result.push(row.slice(1));added++; }
      else throw new Error('unexpected U0 patch record');
    }
    need(removed===oc && added===nc,'exact patch counts');
  }
  result.push(...old.slice(at)); need(result.join('\n')+'\n'===current,'patch reconstructs complete candidate');
  return {hunksValidated:true, originalSha256:sha(Buffer.from(original)),candidateSha256:sha(Buffer.from(current)),patchSha256:sha(Buffer.from(diff))};
}
