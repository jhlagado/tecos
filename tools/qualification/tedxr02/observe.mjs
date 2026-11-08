// Bounded observation offer for the frozen ATOM host runner. No executable CLI.
import { createHash } from 'node:crypto';

export const PIN = Object.freeze({
  commit: '505cee164816845e78f3549ad16a138eeb596f0e',
  runnerSha256: '715c6ef75a16ef37db774cfff1534700fead4537d9de7030265df973e4253f0c',
  coreArtifactSha256: '86758804795d5b02f7fc86b55e649cc7d58f120deeee55d8a8f67c83c5551d4e',
});
const sha = text => createHash('sha256').update(text).digest('hex');
const fail = message => { throw new Error(`INCOMPLETE native observation: ${message}`); };
export function word(memory, at) {
  if (!Number.isInteger(at) || at < 0 || at + 2 > memory.length) fail('word bounds');
  return memory[at] | memory[at + 1] << 8;
}
export function packedSymbol(memory, at) {
  if (!Number.isInteger(at) || at < 0 || at + 8 > memory.length) fail('symbol bounds');
  const alphabet = ' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';
  const triplet = value => [Math.floor(value / 1600), Math.floor(value / 40) % 40, value % 40];
  const tail = memory[at + 4] | (memory[at + 5] & 7) << 8;
  const codes = [...triplet(word(memory, at)), ...triplet(word(memory, at + 2)), Math.floor(tail / 40), tail % 40];
  if (codes.some(n => n >= alphabet.length)) fail('invalid RADIX40');
  const privateName = Boolean(memory[at + 5] & 128);
  const name = (privateName ? '.' : '') + codes.map(n => alphabet[n]).join('').trimEnd();
  if (name === '' || name === '.') fail('empty key');
  return { pointer: at, name, private: privateName, defined: Boolean(memory[at + 5] & 64),
    signed: Boolean(memory[at + 5] & 32), value: word(memory, at + 6), bytes: [...memory.slice(at, at + 8)] };
}
export function pendingRecord(memory, at) {
  if (!Number.isInteger(at) || at < 0 || at + 11 > memory.length) fail('pending bounds');
  return { pointer: at, symbol: word(memory, at), patch: word(memory, at + 2),
    kind: memory[at + 4] & 7, anchor: Boolean(memory[at + 4] & 128),
    addend: memory[at + 5] << 24 >> 24, part: memory[at + 6],
    offset: word(memory, at + 7), line: word(memory, at + 9), bytes: [...memory.slice(at, at + 11)] };
}

// Exact whole-file hash plus unique literal anchors; caller writes only a copied
// runner and copies this module beside it as compact-native-observer.mjs.
export function instrumentRunner(source) {
  if (sha(source) !== PIN.runnerSha256) fail('runner digest');
  const replace = (before, after) => {
    if (source.split(before).length !== 2) fail('runner anchor cardinality');
    source = source.replace(before, after);
  };
  replace('  const symbols = core.symbols;', `  const symbols = core.symbols;
  const observationOptions = compactObservationOptions;
  compactObservationOptions = undefined;
  if (observationOptions && (options.trace === true || options.nativeCore !== undefined || core.artifactSha256 !== '${PIN.coreArtifactSha256}')) throw new Error('INCOMPLETE observer core/trace binding');
  const compactObserver = observationOptions === undefined ? null : createNativeObserver({ ...observationOptions, symbols });`);
  replace('  while (runtime.cpu.pc !== RETURN_SENTINEL) {', `  while (runtime.cpu.pc !== RETURN_SENTINEL) {
    compactObserver?.before(runtime.cpu, memory, files);`);
  replace('    parts: Object.freeze(files.slice()),', `    ...(compactObserver === null ? {} : { nativeObservation: compactObserver.finish(runtime.cpu, memory, files, globalSymbolOrder(memory, symbols)) }),
    parts: Object.freeze(files.slice()),`);
  return `import { createNativeObserver } from "./compact-native-observer.mjs";
let compactObservationOptions;
export function configureCompactObservation(options) {
  if (compactObservationOptions !== undefined || !options) throw new Error('INCOMPLETE observer configuration');
  compactObservationOptions = options;
}
` + source;
}

export function createNativeObserver({ symbols: s, emit, maxEvents = 50000, maxBytes = 16000000, maxDepth = 32, selection = 'all' }) {
  for (const n of [maxEvents, maxBytes, maxDepth]) if (!Number.isSafeInteger(n) || n <= 0) fail('positive finite bound required');
  if (maxEvents > 50000 || maxBytes > 16000000 || maxDepth > 32 || typeof emit !== 'function') fail('observer ceiling/sink');
  if (!['all', 'owners'].includes(selection)) fail('unknown hook selection');
  const needed = ['AtomSymbolFind', 'AtomSymbolDeclare', 'AtomSymbolDeclareGlobalLabel', 'AtomSymbolReference',
    'AtomSymbolArenaBase', 'AtomSymbolGlobalEnd', 'AtomSymbolArenaEnd', 'AtomSymbolLocalBegin', 'AtomSymbolScopeActive',
    'AtomStatementNext', 'AtomStatementEquate', 'AtomStatementEquateSigned', 'AtomStatementErrorPart', 'AtomStatementErrorOffset',
    'AtomStatementErrorLine', 'AtomExpressionPrimaryName', 'AtomExpressionNamePart', 'AtomExpressionNameOffset',
    'AtomPendingAdd', 'AtomPendingTake', 'AtomPendingArenaBase', 'AtomPendingArenaEnd', 'AtomPendingNext'];
  for (const key of needed) if (!Number.isInteger(s[key]) || s[key] < 0 || s[key] > 65535) fail(`ABI symbol ${key}`);
  let sequence = 0, bytes = 0, owner = null, equate = false, ended = false, broken = false;
  const calls = [], sourceHashes = new Map();
  const send = event => {
    if (ended || broken) fail('closed observation');
    const row = { sequence: sequence + 1, ...event };
    const size = Buffer.byteLength(JSON.stringify(row), 'utf8') + 1;
    if (sequence >= maxEvents || bytes + size > maxBytes) { broken = true; fail('event overflow'); }
    try { emit(row); } catch (error) { broken = true; throw error; }
    sequence++; bytes += size;
    return row.sequence;
  };
  const sourceAt = (memory, files, expression = false) => {
    const part = memory[expression ? s.AtomExpressionNamePart : s.AtomStatementErrorPart];
    const offset = word(memory, expression ? s.AtomExpressionNameOffset : s.AtomStatementErrorOffset);
    // exIdLine is the two bytes following exIdOff (exdata.asm:36-38).
    const line = word(memory, expression ? s.AtomExpressionNameOffset + 2 : s.AtomStatementErrorLine);
    const file = files[part];
    if (!file || !Number.isInteger(offset) || offset >= file.originalBytes.length) fail('source position');
    let end = offset;
    while (end < file.originalBytes.length && /[A-Za-z0-9_.]/.test(String.fromCharCode(file.originalBytes[end]))) end++;
    const spelling = Buffer.from(file.originalBytes.slice(offset, end)).toString('latin1');
    if (!spelling) fail('source spelling');
    let start = offset;
    while (start > 0 && ![10, 13].includes(file.originalBytes[start - 1])) start--;
    if (!sourceHashes.has(file)) {
      if (sourceHashes.size >= 255) fail('source-part bound');
      sourceHashes.set(file, sha(file.originalBytes));
    }
    return { part, logicalIdentity: file.logicalIdentity, offset, line, column: offset - start + 1,
      spelling, fileSha256: sourceHashes.get(file) };
  };
  const state = memory => ({ scopeActive: memory[s.AtomSymbolScopeActive],
    globalEnd: word(memory, s.AtomSymbolGlobalEnd), localBegin: word(memory, s.AtomSymbolLocalBegin),
    arenaEnd: word(memory, s.AtomSymbolArenaEnd), pendingEnd: word(memory, s.AtomPendingNext) });
  const entries = new Map([[s.AtomSymbolDeclareGlobalLabel, 'global-label'], [s.AtomSymbolDeclare, 'declare'],
    [s.AtomSymbolFind, 'find'], [s.AtomSymbolReference, 'reference'],
    [s.AtomPendingAdd, 'pending-add'], [s.AtomPendingTake, 'pending-take']]);
  // The owner witness observes real declaration entries only. Return pairing,
  // EQU state, nested declarations and owner resets use the unchanged path.
  if (selection === 'owners') {
    for (const [pc, kind] of entries) if (!['global-label', 'declare'].includes(kind)) entries.delete(pc);
  }
  function before(cpu, memory, files) {
    if (ended || broken) fail('closed observation');
    const pc = cpu.pc & 65535, sp = cpu.sp & 65535;
    // Close observed calls only at both their saved return PC and SP. Tail
    // calls can share a return pair; retain every call and its parent relation.
    while (calls.length && calls.at(-1).returnPc === pc && calls.at(-1).returnSp === sp) {
      const call = calls.pop(), carry = cpu.flags.C;
      if (carry !== 0 && carry !== 1) fail('numeric carry');
      let record;
      if (!carry && ['global-label', 'declare', 'find', 'reference'].includes(call.kind)) record = packedSymbol(memory, cpu.ix);
      let pending;
      if (!carry && call.kind === 'pending-add') {
        if (word(memory, s.AtomPendingNext) !== call.pendingAt + 11) fail('pending publication');
        pending = pendingRecord(memory, call.pendingAt);
      }
      if (!carry && call.kind === 'pending-take' && (!call.pendingSelected || word(memory, s.AtomPendingNext) !== call.pendingAt - 11)) fail('pending retirement');
      const id = send({ stage: 'return', call: call.id, kind: call.kind, pc, sp, carry, status: cpu.a,
        record, pending, state: state(memory), ownerBefore: owner });
      if (!carry && call.kind === 'global-label') {
        const previous = owner; owner = call.id;
        send({ stage: 'owner-reset', call: call.id, returnEvent: id, previous, owner, record });
      }
    }
    if (pc === s.AtomStatementNext) equate = false;
    if (pc === s.AtomStatementEquate) equate = true;
    const kind = entries.get(pc);
    if (!kind) return;
    if (calls.length >= maxDepth) { broken = true; fail('call-depth overflow'); }
    const returnPc = word(memory, sp), returnSp = (sp + 2) & 65535;
    const keyAt = (cpu.h << 8 | cpu.l) & 65535;
    const source = sourceAt(memory, files, kind === 'find' && returnPc === s.AtomExpressionPrimaryName + 6);
    let key;
    if (['global-label', 'declare', 'find', 'reference'].includes(kind)) {
      // Only the six key bytes are valid at HL; value bytes there are scratch.
      if (keyAt + 6 > memory.length) fail('key bounds');
      key = packedSymbol(Uint8Array.from([...memory.slice(keyAt, keyAt + 6), 0, 0]), 0);
      key.pointer = keyAt;
    }
    let pendingSelected;
    if (kind === 'pending-take') {
      const first = word(memory, s.AtomPendingArenaBase), end = word(memory, s.AtomPendingNext);
      if (end < first || end > word(memory, s.AtomPendingArenaEnd) || (end - first) % 11) fail('pending arena geometry');
      for (let at = first; at < end; at += 11) {
        if (word(memory, at) === cpu.ix) { pendingSelected = pendingRecord(memory, at); break; }
      }
    }
    const parent = calls.at(-1)?.id ?? null;
    const id = send({ stage: 'call', kind, pc, sp, returnPc, returnSp, parent, source, key,
      owner, declarationKind: equate ? 'constant' : 'label',
      equateSigned: equate ? memory[s.AtomStatementEquateSigned] : null,
      expressionLookup: kind === 'find' && returnPc === s.AtomExpressionPrimaryName + 6,
      inputValue: (cpu.d << 8 | cpu.e) & 65535,
      symbol: cpu.ix, pendingSelected,
      pendingSymbol: ['pending-add', 'pending-take'].includes(kind) ? packedSymbol(memory, cpu.ix) : undefined,
      state: state(memory) });
    calls.push({ id, kind, returnPc, returnSp, pendingSelected, pendingAt: word(memory, s.AtomPendingNext) });
  }
  return Object.freeze({ before, finish(cpu, memory, files, symbolOrder) {
    before(cpu, memory, files);
    if (calls.length) fail('unreturned native call');
    const begin = word(memory, s.AtomSymbolArenaBase), end = word(memory, s.AtomSymbolGlobalEnd);
    if (end < begin || (end - begin) % 8) fail('global table geometry');
    const observedOrder = [];
    for (let p = begin; p < end; p += 8) observedOrder.push(packedSymbol(memory, p).name);
    if (JSON.stringify(observedOrder) !== JSON.stringify(symbolOrder)) fail('symbolOrder mismatch');
    send({ stage: 'end', symbolOrder: [...symbolOrder], owner, state: state(memory) });
    ended = true;
    return Object.freeze({ state: 'CAPTURED_NOT_QUALIFIED', selection, events: sequence, bytes, maxEvents, maxBytes,
      declarationMultiplicity: 'raw calls retained; nested global-label/declare relation explicit',
      missing: ['independent decoder review', 'allocated discriminators', 'trace-off/on artifact equality',
        'source expansion/occurrence correspondence', 'complete reference-edge accounting'] });
  } });
}
