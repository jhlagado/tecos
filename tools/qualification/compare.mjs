// Finite saved-DATA comparison. No compiler or collector invocation.
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, lstatSync, openSync, readSync, closeSync, writeFileSync } from 'node:fs';
import { resolve, relative, isAbsolute } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual as same } from 'node:util';
import { PIN, packedSymbol, pendingRecord } from './observe.mjs';
import { readNativeEvents, TARGET, LIMITS } from './collect.mjs';

export class WitnessError extends Error {
  constructor(code) { super(code); this.name = 'WitnessError'; this.code = code; }
}
const need = (value, code) => { if (!value) throw new WitnessError(code); };
export const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const u16 = n => Number.isInteger(n) && n >= 0 && n <= 65535;
const view = value => JSON.stringify(value);
const pathSafe = name => typeof name === 'string' && !isAbsolute(name) && name.split('/').every(p => p !== '' && p !== '.' && p !== '..');
const bytesOf = array => {
  need(Array.isArray(array) && array.length <= 65535 && array.every(n => Number.isInteger(n) && n >= 0 && n <= 255), 'source-bytes');
  return Buffer.from(array);
};

export function sourcePosition(source, parts, spelling) {
  const ordinal = source?.part ?? source?.ordinal;
  need(Number.isInteger(ordinal) && ordinal >= 0 && ordinal < parts.length, 'source-part');
  const part = parts[ordinal], bytes = bytesOf(part.originalBytes), offset = source.offset;
  need(part.ordinal === ordinal && source.logicalIdentity === part.logicalIdentity, 'source-identity');
  need(Number.isInteger(offset) && offset >= 0 && offset < bytes.length, 'source-offset-range');
  let line = 1, start = 0;
  for (let i = 0; i < offset; i++) {
    if (bytes[i] === 13) { line++; start = i + 1; }
    else if (bytes[i] === 10) { if (i === 0 || bytes[i - 1] !== 13) line++; start = i + 1; }
  }
  need(source.line === line && source.column === offset - start + 1, 'source-line-column');
  if (source.fileSha256 !== undefined) need(source.fileSha256 === hash(bytes), 'source-file-hash');
  if (spelling !== undefined) {
    need(typeof spelling === 'string' && spelling.length > 0 &&
      bytes.subarray(offset, offset + spelling.length).toString('latin1') === spelling, 'source-spelling');
    const next = bytes[offset + spelling.length];
    need(next === undefined || !/[A-Za-z0-9_.]/.test(String.fromCharCode(next)), 'source-token-end');
  }
  return { file: part.logicalIdentity, part: ordinal, offset, line, column: offset - start + 1, sha256: hash(bytes) };
}

function decodedRecord(record) {
  need(record && u16(record.pointer) && record.pointer <= 65528 && Array.isArray(record.bytes) && record.bytes.length === 8, 'packed-record');
  need(record.bytes.every(n => Number.isInteger(n) && n >= 0 && n <= 255), 'packed-record-bytes');
  need(same({ ...packedSymbol(Uint8Array.from(record.bytes), 0), pointer: record.pointer }, record), 'packed-record-decoding');
}

// Strict jobs require genuinely observed return PC/SP. Legacy mode is only for
// the named retained mechanism controls, never a production witness decision.
export function validateTrace(events, parts, symbols, { legacy = false, selection = 'owners' } = {}) {
  need(Array.isArray(events) && events.length > 0 && events.length <= LIMITS.maxEvents, 'event-count');
  const entries = { 'global-label': 'AtomSymbolDeclareGlobalLabel', declare: 'AtomSymbolDeclare',
    find: 'AtomSymbolFind', reference: 'AtomSymbolReference', 'pending-add': 'AtomPendingAdd', 'pending-take': 'AtomPendingTake' };
  const calls = new Map(), returns = new Map(), stack = [], resets = [], resetCalls = new Set();
  let owner = null, end;
  for (const [index, e] of events.entries()) {
    need(e && e.sequence === index + 1 && !end, 'event-order');
    if (e.stage === 'call') {
      need(entries[e.kind] && (selection === 'all' || ['global-label', 'declare'].includes(e.kind)), 'hook-selection');
      need(e.pc === symbols[entries[e.kind]] && u16(e.pc) && u16(e.sp) && u16(e.returnPc) && u16(e.returnSp), 'native-call-pcsp');
      need(e.returnSp === ((e.sp + 2) & 65535), 'saved-return-sp');
      need(e.parent === (stack.at(-1) ?? null) && e.owner === owner, 'call-parent-owner');
      sourcePosition(e.source, parts, e.source?.spelling);
      if (e.key) decodedRecord(e.key);
      if (e.pendingSymbol) decodedRecord(e.pendingSymbol);
      if (e.pendingSelected) need(same({ ...pendingRecord(Uint8Array.from(e.pendingSelected.bytes), 0), pointer: e.pendingSelected.pointer }, e.pendingSelected), 'pending-record-decoding');
      calls.set(e.sequence, e); stack.push(e.sequence);
    } else if (e.stage === 'return') {
      const c = calls.get(e.call);
      need(c && stack.pop() === e.call && !returns.has(e.call) && e.kind === c.kind, 'return-nesting');
      need([0, 1].includes(e.carry) && Number.isInteger(e.status) && e.status >= 0 && e.status <= 255 && e.ownerBefore === owner, 'return-status-owner');
      if (!legacy) {
        need(u16(e.pc) && u16(e.sp), 'observed-return-pcsp-missing-or-shape');
        need(e.pc === c.returnPc && e.sp === c.returnSp, 'observed-return-pcsp-pair');
      } else need(e.pc === undefined && e.sp === undefined, 'legacy-return-shape-changed');
      if (e.record) decodedRecord(e.record);
      if (['global-label', 'declare'].includes(e.kind)) need(e.carry === 0 && e.record?.defined === true, 'successful-native-declaration');
      returns.set(e.call, e);
    } else if (e.stage === 'owner-reset') {
      const c = calls.get(e.call), ret = returns.get(e.call);
      need(c?.kind === 'global-label' && ret?.carry === 0 && e.returnEvent === ret.sequence &&
        e.sequence === ret.sequence + 1 && !resetCalls.has(e.call), 'owner-reset-return');
      need(e.previous === owner && e.owner === e.call && same(e.record, ret.record) && !e.record.private, 'owner-reset-epoch');
      owner = e.owner; resets.push(e); resetCalls.add(e.call);
    } else if (e.stage === 'end') {
      need(stack.length === 0 && e.owner === owner && Array.isArray(e.symbolOrder), 'native-terminal');
      end = e;
    } else need(false, 'event-stage');
  }
  need(end && calls.size === returns.size && stack.length === 0, 'complete-native-calls');
  for (const c of calls.values()) if (c.kind === 'global-label') need(resetCalls.has(c.sequence), 'missing-owner-reset');
  return { calls, returns, resets, end, legacy, selection };
}

function linesOf(part) { const lines = Buffer.from(part.originalBytes).toString('utf8').split(/\r\n|\n|\r/); if (lines.at(-1) === '') lines.pop(); return lines; }
function imageKind(part, line) {
  // This is the pinned renderer's line-classification formula, not an owner
  // inference. Native declaration kinds and owner epochs come from events.
  const statement = linesOf(part)[line - 1].replace(/^\s*(?:(?:\.[_A-Za-z][_A-Za-z0-9]*|[_A-Za-z][_A-Za-z0-9]*)\s*:\s*)?/, '');
  return /^\.?(?:DB|DW|CSTR|PSTR|ISTR|ALIGN|INCBIN)\b/i.test(statement) ? 'data' : 'code';
}

function validateRendered(project, generation, d8, declarations) {
  const parts = project.parts;
  need(d8?.format === 'd8-debug-map' && d8.version === 1 && d8.arch === 'z80' && d8.addressWidth === 16 && d8.endianness === 'little', 'd8-format');
  need(same(d8.fileList, parts.map(p => p.logicalIdentity)) && same(Object.keys(d8.files).sort(), parts.map(p => p.logicalIdentity).sort()), 'd8-files');
  // Only the known lossy renderer projection is deduplicated here. The full
  // raw and logical declaration vectors below are never deduplicated.
  const rendered = new Map(), nativeSymbols = new Map();
  for (const d of declarations.toSorted((a, b) => a.call - b.call)) {
    const source = d.source, key = view([d.foldedName, d.value, source.part, source.offset]);
    if (!nativeSymbols.has(key)) nativeSymbols.set(key, { name: d.foldedName, value: d.value,
      source: { logicalIdentity: source.logicalIdentity, ordinal: source.part, offset: source.offset, line: source.line, column: source.column } });
    if (!rendered.has(key)) rendered.set(key, { name: d.name, identity: `${source.logicalIdentity}#${source.offset}:${d.name}`,
      kind: d.kind, ...(d.kind === 'constant' ? { value: d.value } : { address: d.value }),
      file: source.logicalIdentity, line: source.line, scope: d.private ? 'local' : 'global',
      visibility: d.private ? 'local' : 'source', sourceUnit: source.logicalIdentity });
  }
  need(same(generation.symbols, [...nativeSymbols.values()]), 'native-generation-declarations');
  const sort = rows => rows.toSorted((a, b) => view(a).localeCompare(view(b)));
  need(same(sort(d8.symbols), sort([...rendered.values()])), 'd8-declaration-coordinates');
  const ranges = new Map();
  const add = (source, address, count, kind) => {
    if (count === 0) return;
    sourcePosition(source, parts);
    const key = `${source.ordinal}:${source.line}`, rows = ranges.get(key) ?? [], previous = rows.at(-1);
    if (previous && previous.kind === kind && previous.address + previous.count === address) previous.count += count;
    else rows.push({ address, count, kind });
    ranges.set(key, rows);
  };
  for (const item of generation.images) {
    need(item.bank === 0 && u16(item.address) && Array.isArray(item.bytes) && item.bytes.length > 0 &&
      item.bytes.every(n => Number.isInteger(n) && n >= 0 && n <= 255) && item.address + item.bytes.length <= 65536, 'native-image-range');
    sourcePosition(item.source, parts);
    add(item.source, item.address, item.bytes.length, imageKind(parts[item.source.ordinal], item.source.line));
  }
  for (const item of generation.patches) {
    need(item.bank === 0 && u16(item.address) && Array.isArray(item.bytes) && item.bytes.length > 0 &&
      item.bytes.every(n => Number.isInteger(n) && n >= 0 && n <= 255) && item.address + item.bytes.length <= 65536, 'native-patch-range');
    sourcePosition(item.source, parts);
  }
  for (const item of generation.layout) {
    need(['org', 'reserve'].includes(item.kind) && u16(item.address) && Number.isInteger(item.count) && item.count >= 0 && item.address + item.count <= 65536, 'native-layout-range');
    sourcePosition(item.source, parts);
    add(item.source, item.address, item.count, 'directive');
  }
  const firstListingLine = new Map(); let cursor = 1;
  for (const part of parts) for (const [i] of linesOf(part).entries()) {
    const key = `${part.ordinal}:${i + 1}`; firstListingLine.set(key, cursor);
    const bytes = (ranges.get(key) ?? []).filter(r => r.kind !== 'directive').reduce((n, r) => n + r.count, 0);
    cursor += Math.max(1, Math.ceil(bytes / 8));
  }
  for (const part of parts) {
    const expected = [];
    for (const [key, rows] of ranges) {
      const [ordinal, line] = key.split(':').map(Number); if (ordinal !== part.ordinal) continue;
      for (const r of rows) expected.push({ start: r.address, end: r.address + r.count, lstLine: firstListingLine.get(key), line, column: 1, kind: r.kind, confidence: 'high' });
    }
    expected.sort((a, b) => a.start - b.start || a.line - b.line);
    const actual = d8.files[part.logicalIdentity];
    need(same(actual.segments ?? [], expected), 'd8-emitted-reserved-coordinates');
    const symbols = d8.symbols.filter(s => s.file === part.logicalIdentity).map(({ file, ...s }) => s);
    need(same(actual.symbols ?? [], symbols), 'd8-file-declarations');
  }
}

export function projectTrace({ events, project, generation, d8, symbols, legacy = false, selection = 'owners' }) {
  need(project && Array.isArray(project.parts) && project.parts.length > 0 && project.parts.length <= 255 && Array.isArray(project.segments), 'project-shape');
  need(new Set(project.parts.map(p => p.logicalIdentity)).size === project.parts.length, 'project-part-identity');
  for (const [i, p] of project.parts.entries()) {
    need(p.ordinal === i && typeof p.logicalIdentity === 'string', 'project-ordinal');
    const a = bytesOf(p.originalBytes), b = bytesOf(p.compilerBytes); need(a.length === b.length, 'compiler-part-length');
  }
  for (const s of project.segments) need(Number.isInteger(s.part) && project.parts[s.part] &&
    Number.isInteger(s.start) && Number.isInteger(s.end) && s.start >= 0 && s.end > s.start &&
    s.end <= project.parts[s.part].originalBytes.length, 'native-read-segment');
  const raw = validateTrace(events, project.parts, symbols, { legacy, selection });
  const reduced = readNativeEvents(events);
  need(same(raw.end.symbolOrder, generation.symbolOrder), 'native-insertion-order');
  for (const d of reduced.rawDeclarations) {
    sourcePosition(d.source, project.parts, d.name);
    need(project.segments.some(s => s.part === d.source.part && s.start <= d.source.offset && s.end > d.source.offset), 'declaration-not-native-read');
  }
  validateRendered(project, generation, d8, reduced.rawDeclarations);
  const logical = reduced.declarations.toSorted((a, b) => a.call - b.call);
  const logicalIndex = new Map(logical.map((d, i) => [d.call, i]));
  const ownerIndex = id => {
    if (id === null) return null;
    need(logicalIndex.has(id), 'owner-occurrence-missing');
    const d = logical[logicalIndex.get(id)]; need(!d.private && d.kind === 'label' && raw.calls.get(id).kind === 'global-label', 'owner-not-global-label');
    return logicalIndex.get(id);
  };
  const declarations = logical.map(d => ({ ...d, ownerOccurrence: ownerIndex(d.owner),
    source: { ...d.source }, visibility: d.private ? 'local' : 'source' }));
  const selected = [...raw.calls.values()].filter(c => ['global-label', 'declare'].includes(c.kind));
  const selectedIndex = new Map(selected.map((c, i) => [c.sequence, i]));
  const rawOrder = selected.map(c => ({ kind: c.kind, parent: c.parent === null ? null : selectedIndex.get(c.parent),
    logicalOccurrence: logicalIndex.get(c.sequence) ?? logicalIndex.get(c.parent), ownerOccurrence: ownerIndex(c.owner),
    declarationKind: c.declarationKind, equateSigned: c.equateSigned, inputValue: c.inputValue }));
  need(rawOrder.every(r => Number.isInteger(r.logicalOccurrence) && (r.parent === null || Number.isInteger(r.parent))), 'raw-declaration-parent-projection');
  return { legacy, raw, events, parts: project.parts, project, generation, d8, declarations, rawOrder,
    ownerEpochs: raw.resets.map(r => ownerIndex(r.owner)), symbolOrder: [...raw.end.symbolOrder] };
}

export function compareDeclarations(left, right, { mapping } = {}) {
  need(left.declarations.length === right.declarations.length, 'declaration-count');
  const n = left.declarations.length;
  const pairs = mapping ?? Array.from({ length: n }, (_, i) => ({ baseline: i, current: i }));
  need(pairs.length === n && same(pairs.map(p => p.baseline).toSorted((a, b) => a - b), Array.from({ length: n }, (_, i) => i)) &&
    same(pairs.map(p => p.current).toSorted((a, b) => a - b), Array.from({ length: n }, (_, i) => i)), 'complete-occurrence-map');
  need(pairs.every((p, i) => p.baseline === i && p.current === i), 'native-declaration-order');
  for (const p of pairs) {
    const a = left.declarations[p.baseline], b = right.declarations[p.current];
    need(a.name === b.name && a.source.spelling === b.source.spelling && a.foldedName === b.foldedName, 'declaration-spelling');
    need(a.kind === b.kind && a.value === b.value && a.private === b.private && a.visibility === b.visibility &&
      a.signed === b.signed && a.recordSignedAtReturn === b.recordSignedAtReturn, 'declaration-kind-value');
    need(a.ownerOccurrence === b.ownerOccurrence, 'declaration-owner');
    sourcePosition(a.source, left.parts, a.name); sourcePosition(b.source, right.parts, b.name);
  }
  need(same(left.rawOrder, right.rawOrder), 'raw-native-declaration-order');
  need(same(left.ownerEpochs, right.ownerEpochs), 'native-owner-epochs');
  need(same(left.symbolOrder, right.symbolOrder), 'native-insertion-order');
  return { declarations: n, rawDeclarations: left.rawOrder.length, ownerEpochs: left.ownerEpochs.length, nativeComplete: false };
}

function digestFile(path, maximum = LIMITS.maxArtifactBytes) {
  const st = lstatSync(path); need(st.isFile() && !st.isSymbolicLink() && st.nlink === 1 && st.size <= maximum, 'artifact-file');
  const fd = openSync(path, 'r'), h = createHash('sha256'), chunk = Buffer.alloc(65536); let bytes = 0;
  try { for (;;) { const n = readSync(fd, chunk, 0, chunk.length, null); if (n === 0) break; bytes += n; need(bytes <= maximum, 'artifact-size'); h.update(chunk.subarray(0, n)); } }
  finally { closeSync(fd); }
  need(bytes === st.size, 'artifact-size-changed'); return { bytes, sha256: h.digest('hex') };
}
const ARTIFACTS = ['facts.json', 'image.bin', 'native-events.jsonl', 'raw-d8.json', 'raw-generation.json', 'raw-layout.json',
  'raw-listing.txt', 'raw-native.json', 'raw-parts.json', 'raw-project.json', 'raw-symbols.txt'].sort();
const readJson = path => JSON.parse(readFileSync(path, 'utf8'));
function readCapture(spec, observed) {
  need(spec && isAbsolute(spec.root) && Array.isArray(spec.members), 'capture-binding');
  need(same(readdirSync(spec.root).sort(), ARTIFACTS) && same(spec.members.map(r => r.path).sort(), ARTIFACTS), 'capture-inventory');
  const members = new Map();
  for (const row of spec.members) {
    need(pathSafe(row.path), 'artifact-path'); const actual = digestFile(resolve(spec.root, row.path), row.path === 'native-events.jsonl' ? LIMITS.maxEventBytes : LIMITS.maxArtifactBytes);
    need(actual.bytes === row.bytes && actual.sha256 === row.sha256, 'capture-member-binding'); members.set(row.path, actual);
  }
  const facts = readJson(resolve(spec.root, 'facts.json'));
  need(facts.format === 'thorium-owner-capture-v1' && facts.state === 'INCOMPLETE' && facts.nativeComplete === false &&
    facts.observed === observed && facts.mode === (observed ? 'on' : 'off') && facts.observerSelection === 'owners' && same(facts.pin, PIN), 'capture-scope');
  need(same(facts.target, TARGET) && facts.base === 256, 'capture-target');
  need(Array.isArray(facts.receipts) && same(facts.receipts.map(r => r.file).sort(), ARTIFACTS.filter(n => n !== 'facts.json')), 'capture-receipts');
  for (const row of facts.receipts) need(same(members.get(row.file), { bytes: row.bytes, sha256: row.sha256 }), 'capture-receipt-binding');
  const eventsBytes = readFileSync(resolve(spec.root, 'native-events.jsonl'));
  let events = [];
  if (observed) {
    need(eventsBytes.length > 0 && eventsBytes.at(-1) === 10, 'event-framing');
    const lines = eventsBytes.toString('utf8').slice(0, -1).split('\n');
    need(lines.length <= LIMITS.maxEvents && lines.every(l => l.length > 0), 'event-framing'); events = lines.map(l => JSON.parse(l));
    need(facts.nativeObservation?.selection === 'owners' && facts.nativeObservation.events === events.length &&
      facts.nativeObservation.bytes === eventsBytes.length && facts.nativeObservation.maxEvents === LIMITS.maxEvents &&
      facts.nativeObservation.maxBytes === LIMITS.maxEventBytes, 'observation-summary');
  } else need(eventsBytes.length === 0 && facts.nativeObservation === null, 'off-observation-empty');
  return { spec, facts, members, events };
}

function offOn(off, on) {
  for (const name of ARTIFACTS.filter(n => !['facts.json', 'native-events.jsonl'].includes(n))) need(same(off.members.get(name), on.members.get(name)), 'off-on-artifact-equality');
  for (const key of ['unit', 'side', 'sourceCommit', 'pin', 'compilerRoot', 'root', 'entry', 'target', 'base', 'compilerBindingSha256',
    'collectorSha256', 'sourceFiles', 'runnerSha256', 'observerSha256', 'symbolOrder', 'parts', 'execution', 'native']) need(same(off.facts[key], on.facts[key]), 'off-on-fact-equality');
}

function mappedCoordinate(a, b, left, right, fileMap, role, ordinal) {
  const x = sourcePosition(a, left.parts), y = sourcePosition(b, right.parts);
  need(Array.isArray(fileMap[x.file]) && fileMap[x.file].includes(y.file), 'source-file-correspondence');
  return { role, ordinal, baseline: x, current: y };
}

export function compareUnits(left, right, fileMap) {
  need(!left.legacy && !right.legacy, 'legacy-not-production-witness');
  need(fileMap && typeof fileMap === 'object' && !Array.isArray(fileMap), 'source-map');
  const result = compareDeclarations(left, right), coordinates = [];
  for (let i = 0; i < left.declarations.length; i++) coordinates.push(mappedCoordinate(left.declarations[i].source, right.declarations[i].source, left, right, fileMap, 'declaration', i));
  for (const key of ['target', 'finalCursor', 'highWater', 'remaining', 'symbolOrder']) need(same(left.generation[key], right.generation[key]), 'generation-scalar-preservation');
  for (const kind of ['images', 'patches', 'layout']) {
    const a = left.generation[kind], b = right.generation[kind]; need(a.length === b.length, 'generation-occurrence-count');
    for (let i = 0; i < a.length; i++) {
      const { source: as, ...av } = a[i], { source: bs, ...bv } = b[i];
      need(same(av, bv), 'generation-bytes-reserves-preservation');
      coordinates.push(mappedCoordinate(as, bs, left, right, fileMap, kind, i));
    }
  }
  return { judgment: 'PASS_SCOPED_DECLARATIONS_OWNERS_COORDINATES', ...result, nativeComplete: false,
    matching: 'complete ordered native occurrences plus approved file map; no name/value deduplication or nearest-global owner inference',
    coordinates, missing: ['generic native pending/reference qualification', 'separate TDB body/loader local-coordinate witness'] };
}

export function compareJob(plan) {
  need(plan?.kind === 'thorium-owner-comparison-v1' && ['tas', 'ted'].includes(plan.unit), 'comparison-selector');
  const coreBytes = readFileSync(plan.coreFile);
  need(hash(coreBytes) === 'b87fd8dfa4b8160b885b4b50f82c8785960b23879db3829fd66342581969a603', 'real-core-container');
  const core = JSON.parse(coreBytes); need(core.artifactSha256 === PIN.coreArtifactSha256, 'real-core-artifact');
  const sides = [];
  for (const side of ['baseline', 'current']) {
    const off = readCapture(plan[side]?.off, false), on = readCapture(plan[side]?.on, true); offOn(off, on);
    need(on.facts.unit === plan.unit && on.facts.side === side && on.facts.sourceCommit ===
      (side === 'baseline' ? 'df9ff7261539cd4bb2b1ef815abb051d54a5e9a5' : '0d22c18b3217324eb311bb5d9428773b6ebb4aa8'), 'source-snapshot');
    const project = readJson(resolve(on.spec.root, 'raw-project.json')), parts = readJson(resolve(on.spec.root, 'raw-parts.json'));
    const generation = readJson(resolve(on.spec.root, 'raw-generation.json')), d8 = readJson(resolve(on.spec.root, 'raw-d8.json'));
    const layout = readJson(resolve(on.spec.root, 'raw-layout.json')), native = readJson(resolve(on.spec.root, 'raw-native.json'));
    need(same(project.parts, parts) && same(project.segments, layout.segments) && same(project.segments, native.segments) && same(generation.layout, layout.layout), 'project-layout-joins');
    need(native.native.status === 0 && native.native.carry === 0 && native.execution.instructions <= LIMITS.maxInstructions && native.execution.cycles <= LIMITS.maxCycles &&
      same(native.execution, on.facts.execution) && same(native.native, on.facts.native), 'native-ending');
    const inputRows = new Map(on.facts.sourceFiles.map(r => [r.path, r]));
    need(inputRows.size === on.facts.sourceFiles.length, 'source-manifest-duplicates');
    for (const part of parts) {
      const r = inputRows.get(part.logicalIdentity), bytes = bytesOf(part.originalBytes);
      need(r && r.bytes === bytes.length && r.sha256 === hash(bytes), 'actual-part-source-binding');
    }
    const projected = projectTrace({ events: on.events, project, generation, d8, symbols: core.symbols });
    need(same(readNativeEvents(on.events), on.facts.observation), 'independent-reducer-join');
    sides.push(projected);
  }
  return compareUnits(sides[0], sides[1], plan.fileMap);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [path, digest, output, ...rest] = process.argv.slice(2); need(path && /^[a-f0-9]{64}$/.test(digest ?? '') && output && rest.length === 0, 'comparison-plan-arguments');
    const data = readFileSync(path); need(hash(data) === digest, 'comparison-plan-hash');
    const result = compareJob(JSON.parse(data)); writeFileSync(output, view(result) + '\n', { flag: 'wx', mode: 0o644 });
    console.log(view({ judgment: result.judgment, declarations: result.declarations, coordinatePairs: result.coordinates.length, nativeComplete: false }));
  } catch (error) { console.error(error.stack ?? String(error)); process.exitCode = 70; }
}
