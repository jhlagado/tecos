// Finite saved-DATA comparison. No compiler or collector invocation.
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, lstatSync, openSync, readSync, closeSync, writeFileSync, realpathSync, fsyncSync } from 'node:fs';
import { resolve, relative, isAbsolute, dirname, basename } from 'node:path';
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
const pathSafe = name => typeof name === 'string' && !isAbsolute(name) && !name.includes('\\') && name.split('/').every(p => p !== '' && p !== '.' && p !== '..');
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
  let quote = null, escaped = false;
  for (let i = start; i < offset; i++) {
    const c = String.fromCharCode(bytes[i]);
    if (quote) {
      if (escaped) escaped = false;
      else if (c === '\\') escaped = true;
      else if (c === quote) quote = null;
    } else if (c === ';') need(false, 'source-in-comment-or-literal');
    else if (c === '"' || c === "'" && (i === start || !/[A-Za-z0-9_]/.test(String.fromCharCode(bytes[i - 1])))) quote = c;
  }
  need(quote === null && ![34, 39, 59].includes(bytes[offset]), 'source-in-comment-or-literal');
  if (source.fileSha256 !== undefined) need(source.fileSha256 === hash(bytes), 'source-file-hash');
  if (spelling !== undefined) {
    need(typeof spelling === 'string' && spelling.length > 0 &&
      bytes.subarray(offset, offset + spelling.length).toString('latin1') === spelling, 'source-spelling');
    const next = bytes[offset + spelling.length];
    need(next === undefined || !/[A-Za-z0-9_.]/.test(String.fromCharCode(next)), 'source-token-end');
    need(offset === start || !/[A-Za-z0-9_.]/.test(String.fromCharCode(bytes[offset - 1])), 'source-token-start');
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
  need(typeof legacy === 'boolean' && ['owners', 'all'].includes(selection), 'trace-selector');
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
      need(stack.length < LIMITS.maxDepth, 'native-call-depth');
      need(typeof e.source?.spelling === 'string' && e.source.spelling.length > 0 &&
        /^[a-f0-9]{64}$/.test(e.source.fileSha256 ?? ''), 'call-source-binding');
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
function imageKind(lines, line) {
  // This is the pinned renderer's line-classification formula, not an owner
  // inference. Native declaration kinds and owner epochs come from events.
  const statement = lines[line - 1].replace(/^\s*(?:(?:\.[_A-Za-z][_A-Za-z0-9]*|[_A-Za-z][_A-Za-z0-9]*)\s*:\s*)?/, '');
  return /^\.?(?:DB|DW|CSTR|PSTR|ISTR|ALIGN|INCBIN)\b/i.test(statement) ? 'data' : 'code';
}

export function validateGenerationTarget(generation) {
  need(generation?.target?.start === TARGET.start && generation.target.capacity === TARGET.capacity, 'generation-target-fixed-join');
}

function validateRendered(project, generation, d8, declarations, base) {
  const parts = project.parts;
  const sourceLines = parts.map(linesOf);
  need(d8?.format === 'd8-debug-map' && d8.version === 1 && d8.arch === 'z80' && d8.addressWidth === 16 && d8.endianness === 'little', 'd8-format');
  const end = generation.highWater > base ? generation.highWater : base;
  need(u16(base) && Number.isInteger(generation.highWater) && generation.highWater >= 0 && generation.highWater <= 65536 &&
    same(d8.segments, [{ start: base, end }]), 'd8-global-range');
  need(same(d8.fileList, parts.map(p => p.logicalIdentity)) && same(Object.keys(d8.files).sort(), parts.map(p => p.logicalIdentity).sort()), 'd8-files');
  need(d8.generator?.name === 'atom' && d8.generator.tool === 'atom' && d8.generator.version === '0.3.7' &&
    d8.generator.inputs?.entry === parts.at(-1).logicalIdentity, 'renderer-last-part-entry-rule');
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
  const sort = rows => rows.toSorted((a, b) => view(a) < view(b) ? -1 : view(a) > view(b) ? 1 : 0);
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
    add(item.source, item.address, item.bytes.length, imageKind(sourceLines[item.source.ordinal], item.source.line));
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
  for (const part of parts) for (const [i] of sourceLines[part.ordinal].entries()) {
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

export function projectTrace({ events, project, generation, d8, symbols, legacy = false, selection = 'owners', sealedEntry, base = 256 }) {
  need(project && Array.isArray(project.parts) && project.parts.length > 0 && project.parts.length <= 255 && Array.isArray(project.segments), 'project-shape');
  need(new Set(project.parts.map(p => p.logicalIdentity)).size === project.parts.length, 'project-part-identity');
  for (const [i, p] of project.parts.entries()) {
    need(p.ordinal === i && typeof p.logicalIdentity === 'string', 'project-ordinal');
    const a = bytesOf(p.originalBytes), b = bytesOf(p.compilerBytes); need(a.length === b.length, 'compiler-part-length');
  }
  if (!legacy) need(typeof sealedEntry === 'string', 'sealed-root-required');
  if (sealedEntry !== undefined) need(project.parts[0].logicalIdentity === sealedEntry, 'sealed-root-part');
  for (const s of project.segments) need(Number.isInteger(s.part) && project.parts[s.part] &&
    Number.isInteger(s.start) && Number.isInteger(s.end) && s.start >= 0 && s.end > s.start &&
    s.end <= project.parts[s.part].originalBytes.length, 'native-read-segment');
  const raw = validateTrace(events, project.parts, symbols, { legacy, selection });
  const reduced = readNativeEvents(events);
  need(same(raw.end.symbolOrder, generation.symbolOrder), 'native-insertion-order');
  for (const d of reduced.rawDeclarations) {
    sourcePosition(d.source, project.parts, d.name);
    const bytes = bytesOf(project.parts[d.source.part].originalBytes), start = d.source.offset - d.source.column + 1;
    need(/^[ \t]*$/.test(bytes.subarray(start, d.source.offset).toString('latin1')), 'declaration-label-field');
    const suffix = bytes.subarray(d.source.offset + d.name.length).toString('latin1').split(/[\r\n]/, 1)[0];
    need((/^\s*:?\s*EQU\b/i.test(suffix)) === (d.kind === 'constant'), 'declaration-source-kind');
    need(project.segments.some(s => s.part === d.source.part && s.start <= d.source.offset && s.end > d.source.offset), 'declaration-not-native-read');
  }
  validateRendered(project, generation, d8, reduced.rawDeclarations, base);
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
  const entryEvidence = { sealedEntry: sealedEntry ?? null, firstNativePart: project.parts[0].logicalIdentity,
    rendererInputsEntry: d8.generator.inputs.entry, lastNativePart: project.parts.at(-1).logicalIdentity,
    rendererNamesSealedRoot: sealedEntry === undefined ? null : d8.generator.inputs.entry === sealedEntry,
    limitation: 'The pinned renderer names its last-read part as generator.inputs.entry; this field is not sealed root identity.' };
  return { legacy, raw, events, parts: project.parts, project, generation, d8, declarations, rawOrder, entryEvidence,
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
    need(facts.nativeObservation?.state === 'CAPTURED_NOT_QUALIFIED' && facts.nativeObservation.selection === 'owners' && facts.nativeObservation.events === events.length &&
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

function unchangedCapture(capture) {
  need(same(readdirSync(capture.spec.root).sort(), ARTIFACTS), 'capture-inventory-changed');
  for (const row of capture.spec.members) need(same(digestFile(resolve(capture.spec.root, row.path),
    row.path === 'native-events.jsonl' ? LIMITS.maxEventBytes : LIMITS.maxArtifactBytes), capture.members.get(row.path)), 'capture-input-changed');
}

function mappedCoordinate(a, b, left, right, fileMap, role, ordinal) {
  const x = sourcePosition(a, left.parts), y = sourcePosition(b, right.parts);
  need(Array.isArray(fileMap[x.file]) && fileMap[x.file].includes(y.file), 'source-file-correspondence');
  return { role, ordinal, baseline: x, current: y };
}

export function compareUnits(left, right, fileMap) {
  need(!left.legacy && !right.legacy, 'legacy-not-production-witness');
  need(fileMap && typeof fileMap === 'object' && !Array.isArray(fileMap), 'source-map');
  need(same(Object.keys(fileMap).sort(), left.parts.map(p => p.logicalIdentity).sort()), 'complete-source-file-map');
  const currentFiles = new Set(right.parts.map(p => p.logicalIdentity)), mappedFiles = [];
  for (const names of Object.values(fileMap)) {
    need(Array.isArray(names) && names.length > 0 && new Set(names).size === names.length && names.every(n => currentFiles.has(n)), 'source-file-map-target');
    mappedFiles.push(...names);
  }
  need(new Set(mappedFiles).size === mappedFiles.length && same(mappedFiles.toSorted(), [...currentFiles].sort()), 'complete-source-file-map');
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
    coordinates, declarationMap: left.declarations.map((_d, i) => ({ baseline: i, current: i })),
    entryEvidence: { baseline: left.entryEvidence, current: right.entryEvidence },
    limitations: ['Pinned D8 generator.inputs.entry is last-read-part metadata, not sealed root identity.'],
    missing: ['generic native pending/reference qualification', 'separate TDB body/loader local-coordinate witness'] };
}

export function compareJob(plan) {
  need(plan?.kind === 'thorium-owner-comparison-v1' && ['tas', 'ted'].includes(plan.unit), 'comparison-selector');
  need(typeof plan.coreFile === 'string' && isAbsolute(plan.coreFile), 'core-file-binding');
  const coreFile = digestFile(plan.coreFile, 70961);
  need(coreFile.bytes === 70961 && coreFile.sha256 === 'b87fd8dfa4b8160b885b4b50f82c8785960b23879db3829fd66342581969a603', 'real-core-container');
  const coreBytes = readFileSync(plan.coreFile);
  need(hash(coreBytes) === 'b87fd8dfa4b8160b885b4b50f82c8785960b23879db3829fd66342581969a603', 'real-core-container');
  const core = JSON.parse(coreBytes); need(core.artifactSha256 === PIN.coreArtifactSha256, 'real-core-artifact');
  const sides = [], images = [], globals = [], nativeRecords = [], sourceBindings = [], captures = [];
  for (const side of ['baseline', 'current']) {
    const spec = plan[side], count = plan.unit === 'tas' ? 22 : side === 'baseline' ? 25 : 27;
    need(spec && /^[a-f0-9]{40}$/.test(spec.sourceCommit ?? '') && Array.isArray(spec.sourceFiles) &&
      spec.sourceFiles.length === count && typeof spec.sourceRoot === 'string' && isAbsolute(spec.sourceRoot) &&
      pathSafe(spec.entry) && spec.sourceFiles.some(r => r.path === spec.entry), 'expected-source-binding');
    if (side === 'baseline') need(spec.sourceCommit === 'df9ff7261539cd4bb2b1ef815abb051d54a5e9a5', 'baseline-source-pin');
    if (side === 'baseline' && plan.unit === 'ted') need(spec.editCommit === 'ca9a00fefbc32684d595094206315ee6ef0f6e69', 'baseline-edit-pin');
    for (const row of spec.sourceFiles) need(pathSafe(row.path) && Number.isSafeInteger(row.bytes) && row.bytes >= 0 && /^[a-f0-9]{64}$/.test(row.sha256 ?? ''), 'expected-source-row');
    for (const key of ['collectorSha256', 'observerSha256', 'runnerSha256', 'compilerBindingSha256']) need(/^[a-f0-9]{64}$/.test(spec[key] ?? ''), 'expected-helper-binding');
    const off = readCapture(spec.off, false), on = readCapture(spec.on, true); offOn(off, on);
    captures.push(off, on);
    need(on.facts.unit === plan.unit && on.facts.side === side && on.facts.sourceCommit === spec.sourceCommit &&
      on.facts.root === spec.sourceRoot && on.facts.entry === spec.entry && same(on.facts.sourceFiles, spec.sourceFiles), 'source-snapshot');
    for (const key of ['collectorSha256', 'observerSha256', 'runnerSha256', 'compilerBindingSha256']) need(on.facts[key] === spec[key], 'capture-helper-binding');
    const project = readJson(resolve(on.spec.root, 'raw-project.json')), parts = readJson(resolve(on.spec.root, 'raw-parts.json'));
    const generation = readJson(resolve(on.spec.root, 'raw-generation.json')), d8 = readJson(resolve(on.spec.root, 'raw-d8.json'));
    validateGenerationTarget(generation);
    const layout = readJson(resolve(on.spec.root, 'raw-layout.json')), native = readJson(resolve(on.spec.root, 'raw-native.json'));
    need(same(project.parts, parts) && same(project.segments, layout.segments) && same(project.segments, native.segments) && same(generation.layout, layout.layout), 'project-layout-joins');
    need(native.native.status === 0 && native.native.carry === 0 && Number.isSafeInteger(native.execution.instructions) && native.execution.instructions > 0 &&
      Number.isSafeInteger(native.execution.cycles) && native.execution.cycles > 0 && native.execution.instructions <= LIMITS.maxInstructions && native.execution.cycles <= LIMITS.maxCycles &&
      native.execution.returnPc === 65534 && native.execution.finalSp === 65279 &&
      same(native.execution, on.facts.execution) && same(native.native, on.facts.native), 'native-ending');
    const inputRows = new Map(on.facts.sourceFiles.map(r => [r.path, r]));
    need(inputRows.size === on.facts.sourceFiles.length, 'source-manifest-duplicates');
    need(parts.length === inputRows.size, 'complete-source-part-coverage');
    for (const part of parts) {
      const r = inputRows.get(part.logicalIdentity), bytes = bytesOf(part.originalBytes);
      need(r && r.bytes === bytes.length && r.sha256 === hash(bytes) && part.physicalPath === resolve(spec.sourceRoot, r.path), 'actual-part-source-binding');
    }
    need(same(on.facts.parts, parts.map(p => ({ ordinal: p.ordinal, logicalIdentity: p.logicalIdentity,
      bytes: p.originalBytes.length, sha256: hash(Buffer.from(p.originalBytes)) }))) &&
      same(on.facts.symbolOrder, generation.symbolOrder) && d8.generator.entryAddress === on.facts.base, 'final-part-symbol-entry-joins');
    const projected = projectTrace({ events: on.events, project, generation, d8, symbols: core.symbols, sealedEntry: spec.entry, base: on.facts.base });
    need(same(readNativeEvents(on.events), on.facts.observation), 'independent-reducer-join');
    sides.push(projected);
    images.push(on.members.get('image.bin')); globals.push(on.members.get('raw-symbols.txt'));
    nativeRecords.push({ core: native.core, memoryLayout: native.memoryLayout });
    sourceBindings.push({ side, sourceCommit: spec.sourceCommit, editCommit: spec.editCommit ?? null,
      entry: spec.entry, root: spec.sourceRoot, sourceFiles: spec.sourceFiles });
  }
  need(same(images[0], images[1]) && same(globals[0], globals[1]), 'captured-image-global-preservation');
  need(same(nativeRecords[0], nativeRecords[1]), 'core-memory-layout-preservation');
  const result = compareUnits(sides[0], sides[1], plan.fileMap);
  for (const capture of captures) unchangedCapture(capture);
  need(same(digestFile(plan.coreFile, 70961), coreFile), 'core-input-changed');
  return { ...result, sourceBindings, image: images[0], globals: globals[0] };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [path, digest, output, ...rest] = process.argv.slice(2); need(path && /^[a-f0-9]{64}$/.test(digest ?? '') && output && rest.length === 0, 'comparison-plan-arguments');
    const data = readFileSync(path); need(hash(data) === digest, 'comparison-plan-hash');
    const plan = JSON.parse(data), parent = realpathSync(dirname(resolve(output))), destination = resolve(parent, basename(output));
    for (const side of ['baseline', 'current']) for (const mode of ['off', 'on']) {
      const root = realpathSync(plan[side][mode].root), r = relative(root, parent);
      need(r === '..' || r.startsWith('../') || isAbsolute(r), 'report-overlaps-capture');
    }
    const result = compareJob(plan), bytes = view(result) + '\n';
    need(Buffer.byteLength(bytes) <= LIMITS.maxArtifactBytes, 'report-size');
    const fd = openSync(destination, 'wx', 0o644);
    try { writeFileSync(fd, bytes); fsyncSync(fd); } finally { closeSync(fd); }
    console.log(view({ judgment: result.judgment, declarations: result.declarations, coordinatePairs: result.coordinates.length, nativeComplete: false }));
  } catch (error) { console.error(error.stack ?? String(error)); process.exitCode = 70; }
}
