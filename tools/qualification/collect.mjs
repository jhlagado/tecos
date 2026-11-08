// Fact collection offer. Importing this file does not import or run ATOM.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, openSync, closeSync, fsyncSync, mkdirSync, realpathSync, lstatSync, readdirSync, copyFileSync, chmodSync, constants } from 'node:fs';
import { resolve, dirname, relative, isAbsolute } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { PIN, instrumentRunner } from './observe.mjs';

const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const incomplete = message => { throw new Error(`INCOMPLETE native facts: ${message}`); };
const json = value => JSON.stringify(value, (_key, v) => ArrayBuffer.isView(v) ? [...v] : v);
export const TARGET = Object.freeze({ name: 'cpm22', start: 256, capacity: 65279, entryAddress: 256 });
// These instruction/cycle bounds are the unchanged pinned compiler defaults.
export const LIMITS = Object.freeze({ maxInstructions: 200000000, maxCycles: 2000000000,
  maxEvents: 50000, maxEventBytes: 16000000, maxDepth: 32, maxArtifactBytes: 64000000 });
const compilerBindingBytes = readFileSync(new URL('./comp.dat', import.meta.url));
const compilerBinding = JSON.parse(compilerBindingBytes);
if (compilerBinding.compilerCommit !== PIN.commit || compilerBinding.files?.length !== 690) incomplete('frozen compiler binding');
const validRelative = name => typeof name === 'string' && !isAbsolute(name) &&
  name.split('/').every(p => p !== '' && p !== '.' && p !== '..') && !name.includes('\\');
const within = (parent, child) => { const r = relative(parent, child); return r === '' || (!r.startsWith('..') && !isAbsolute(r)); };
function inventory(root, prefix = '') {
  const names = [];
  for (const name of readdirSync(resolve(root, prefix))) {
    const rel = prefix ? `${prefix}/${name}` : name, st = lstatSync(resolve(root, rel));
    if (st.isSymbolicLink()) incomplete(`linked input ${rel}`);
    if (st.isDirectory()) names.push(...inventory(root, rel));
    else if (st.isFile() && st.nlink === 1) names.push(rel);
    else incomplete(`special/shared input ${rel}`);
  }
  return names.sort();
}
function sealedFiles(root, rows, extra = []) {
  if (!Array.isArray(rows) || new Set(rows.map(r => r.path)).size !== rows.length) incomplete('input manifest');
  const expected = rows.map(r => r.path).concat(extra).sort();
  if (json(inventory(root)) !== json(expected)) incomplete('input inventory');
  for (const row of rows) {
    if (!validRelative(row.path) || !Number.isSafeInteger(row.bytes) || row.bytes < 0 || !/^[a-f0-9]{64}$/.test(row.sha256)) incomplete('input row');
    const path = resolve(root, row.path);
    if (!within(root, realpathSync(path))) incomplete('input escape');
    const data = readFileSync(path);
    if (data.length !== row.bytes || sha(data) !== row.sha256) incomplete(`input changed ${row.path}`);
  }
}
function planOptions(plan) {
  plan = JSON.parse(json(plan));
  if (!plan || plan.kind !== 'thorium-owner-job-v1' || !['tas', 'ted'].includes(plan.unit) ||
      !['baseline', 'current'].includes(plan.side) || !['off', 'on'].includes(plan.mode)) incomplete('closed job selector');
  const commit = plan.side === 'current' ? '0d22c18b3217324eb311bb5d9428773b6ebb4aa8' : 'df9ff7261539cd4bb2b1ef815abb051d54a5e9a5';
  if (plan.sourceCommit !== commit || plan.side === 'baseline' && plan.unit === 'ted' &&
      plan.editCommit !== 'ca9a00fefbc32684d595094206315ee6ef0f6e69') incomplete('frozen source identity');
  const count = plan.unit === 'tas' ? 22 : plan.side === 'baseline' ? 25 : 27;
  if (!Array.isArray(plan.sourceFiles) || plan.sourceFiles.length !== count ||
      !validRelative(plan.entry) || !plan.sourceFiles.some(r => r.path === plan.entry)) incomplete('source closure/entry');
  if (plan.target !== undefined || plan.base !== undefined || plan.limits !== undefined ||
      plan.definitions !== undefined || plan.trace !== undefined || plan.nativeCore !== undefined) incomplete('fixed assembly options');
  for (const key of ['compilerRoot', 'root', 'output']) if (typeof plan[key] !== 'string' || !isAbsolute(plan[key])) incomplete(`absolute ${key}`);
  return { ...plan, target: TARGET, base: 256, observed: plan.mode === 'on', limits: { ...LIMITS, compilerFiles: compilerBinding.files } };
}

// DATA preparation only. No compiler module is imported by this operation.
export function prepareCompiler(plan) {
  const c = planOptions(plan);
  if (typeof c.compilerSourceRoot !== 'string' || !isAbsolute(c.compilerSourceRoot)) incomplete('absolute compiler source');
  const source = realpathSync(c.compilerSourceRoot), requested = resolve(c.compilerRoot);
  const destination = resolve(realpathSync(dirname(requested)), requested.split('/').at(-1));
  if (within(source, destination) || within(destination, source)) incomplete('compiler copy overlap');
  sealedFiles(source, compilerBinding.files);
  mkdirSync(destination, { recursive: false });
  for (const row of compilerBinding.files) {
    const to = resolve(destination, row.path);
    mkdirSync(dirname(to), { recursive: true });
    copyFileSync(resolve(source, row.path), to, constants.COPYFILE_EXCL);
    chmodSync(to, 0o644);
  }
  const runner = resolve(destination, 'atom/src/host/harness/native-atom-runner.mjs');
  const original = readFileSync(runner, 'utf8'), patched = instrumentRunner(original);
  writeFileSync(runner.replace('.mjs', '.original.mjs'), original, { flag: 'wx', mode: 0o644 });
  copyFileSync(fileURLToPath(new URL('./observe.mjs', import.meta.url)), resolve(dirname(runner), 'compact-native-observer.mjs'), constants.COPYFILE_EXCL);
  chmodSync(resolve(dirname(runner), 'compact-native-observer.mjs'), 0o644);
  writeFileSync(runner, patched);
  return { state: 'PRIVATE_OWNER_OBSERVER_PREPARED_NOT_EXECUTED', pin: PIN,
    compilerRoot: destination, originalRunnerSha256: sha(Buffer.from(original)),
    patchedRunnerSha256: sha(Buffer.from(patched)), observerSha256: sha(readFileSync(new URL('./observe.mjs', import.meta.url))),
    compilerBindingSha256: sha(compilerBindingBytes), nativeComplete: false };
}

// This reducer records native call relationships; it never discovers scope by
// walking lexical declarations. Stream input order and every raw call survive.
export function readNativeEvents(events, { maxEvents = 50000 } = {}) {
  const calls = new Map(), returns = new Map(), declarations = [], references = [], resets = [];
  let count = 0, end;
  for (const event of events) {
    if (++count > maxEvents || event.sequence !== count || end) incomplete('event order/count');
    if (event.stage === 'call') {
      if (event.parent !== null && !calls.has(event.parent)) incomplete('missing call parent');
      calls.set(event.sequence, event);
    } else if (event.stage === 'return') {
      const call = calls.get(event.call);
      if (!call || returns.has(event.call) || call.kind !== event.kind) incomplete('unmatched return');
      returns.set(event.call, event);
      if (event.carry !== 0 && event.carry !== 1) incomplete('carry');
      if (!event.carry && ['global-label', 'declare'].includes(call.kind)) {
        const parent = calls.get(call.parent);
        // syLabel calls syDecl internally. Both calls remain in raw events;
        // this is an explicit native nesting relation, never name deduplication.
        const nestedGlobal = call.kind === 'declare' && parent?.kind === 'global-label';
        if (!event.record || !event.record.defined) incomplete('undefined successful declaration');
        if (call.source.spelling.toUpperCase() !== event.record.name) incomplete('definition spelling/key mismatch');
        declarations.push({ call: call.sequence, returnEvent: event.sequence, source: call.source,
          name: call.source.spelling, foldedName: event.record.name, kind: call.declarationKind,
          value: event.record.value, private: event.record.private,
          signed: call.declarationKind === 'constant' ? Boolean(call.equateSigned) : event.record.signed,
          recordSignedAtReturn: event.record.signed, record: event.record.pointer,
          owner: event.record.private ? call.owner : null,
          nestedGlobal, outerDeclaration: nestedGlobal ? parent.sequence : null });
      }
      if (call.expressionLookup || call.kind === 'pending-add' || call.kind === 'pending-take') {
        references.push({ call: call.sequence, returnEvent: event.sequence, kind: call.kind,
          source: call.source, owner: call.owner, carry: event.carry, status: event.status,
          key: call.key, record: event.record, pending: event.pending,
          pendingSelected: call.pendingSelected, pendingSymbol: call.pendingSymbol });
      }
    } else if (event.stage === 'owner-reset') {
      const call = calls.get(event.call), ret = returns.get(event.call);
      if (call?.kind !== 'global-label' || ret?.carry !== 0 || ret.sequence !== event.returnEvent) incomplete('unproved owner reset');
      resets.push(event);
    } else if (event.stage === 'end') end = event;
    else incomplete('unknown event');
  }
  if (!end || calls.size !== returns.size) incomplete('missing terminal/return');
  const semantic = declarations.filter(d => !d.nestedGlobal);
  const slot = (pointer, privateName, owner) => `${pointer}:${privateName ? owner : 'global'}`;
  const definitions = new Map();
  for (const d of semantic) {
    const key = slot(d.record, d.private, d.owner);
    if (definitions.has(key)) incomplete('record epoch reused without native owner reset');
    definitions.set(key, d.call);
  }
  const missing = [];
  for (const ref of references) {
    if (ref.carry) { missing.push({ call: ref.call, reason: 'native lookup/pending failure needs explicit source occurrence accounting' }); continue; }
    const pointer = ref.record?.pointer ?? ref.pending?.symbol ?? ref.pendingSelected?.symbol;
    const record = ref.record ?? ref.pendingSymbol;
    if (!record) { missing.push({ call: ref.call, reason: 'missing native record key' }); continue; }
    ref.targetDeclaration = definitions.get(slot(pointer, record.private, ref.owner));
    if (ref.targetDeclaration === undefined) missing.push({ call: ref.call, reason: 'record has no observed definition' });
  }
  return { state: 'INCOMPLETE', rawCalls: calls.size, rawDeclarations: declarations, declarations: semantic,
    references, ownerResets: resets, symbolOrder: [...end.symbolOrder],
    missing: [...missing, { reason: 'expected expanded occurrence coverage and allocated observer qualification not supplied' }] };
}

let invoked = false;
/** One assembly per process. compilerRoot contains atom/ and node_modules/ in
 * an isolated, presealed copy; patch installation belongs to preparation. */
export async function collectFacts(plan) {
  let { compilerRoot, root, entry, target, base, observed, output, limits, sourceFiles, unit, side, sourceCommit, mode } = planOptions(plan);
  if (invoked) incomplete('one collection per process required');
  invoked = true;
  if (typeof observed !== 'boolean' || !limits || !Number.isSafeInteger(limits.maxInstructions) || limits.maxInstructions <= 0 ||
      !Number.isSafeInteger(limits.maxCycles) || limits.maxCycles <= 0) incomplete('explicit finite native limits required');
  if (!Number.isInteger(base) || base < 0 || base > 65535 || !target || typeof entry !== 'string') incomplete('target/base/entry');
  const maxArtifactBytes = limits.maxArtifactBytes ?? 64000000;
  if (!Number.isSafeInteger(maxArtifactBytes) || maxArtifactBytes <= 0 || maxArtifactBytes > 64000000) incomplete('artifact ceiling');
  compilerRoot = realpathSync(compilerRoot); root = realpathSync(root); output = resolve(output);
  const within = (parent, child) => { const r = relative(parent, child); return r === '' || (!r.startsWith('..') && !isAbsolute(r)); };
  const parent = realpathSync(dirname(output));
  if (within(compilerRoot, parent) || within(root, parent)) incomplete('output overlaps inputs');
  output = resolve(parent, output.split('/').at(-1));
  const runner = resolve(compilerRoot, 'atom/src/host/harness/native-atom-runner.mjs');
  const original = readFileSync(runner.replace('.mjs', '.original.mjs'), 'utf8');
  const patched = instrumentRunner(original);
  if (readFileSync(runner, 'utf8') !== patched) incomplete('runner transform mismatch');
  const observerPath = resolve(dirname(runner), 'compact-native-observer.mjs');
  const ownObserver = readFileSync(fileURLToPath(new URL('./observe.mjs', import.meta.url)));
  const ownCollector = readFileSync(fileURLToPath(import.meta.url));
  if (sha(readFileSync(observerPath)) !== sha(ownObserver)) incomplete('observer copy mismatch');
  const artifactPath = resolve(compilerRoot, 'atom/assets/native-core.json');
  const artifactBytes = readFileSync(artifactPath);
  if (sha(artifactBytes) !== 'b87fd8dfa4b8160b885b4b50f82c8785960b23879db3829fd66342581969a603') incomplete('core file changed');
  const closure = limits.compilerFiles;
  if (!Array.isArray(closure) || closure.length !== 690) incomplete('sealed 690-file compiler closure required');
  const names = new Set();
  const preflight = () => {
    if (readFileSync(runner.replace('.mjs', '.original.mjs'), 'utf8') !== original ||
        sha(readFileSync(observerPath)) !== sha(ownObserver) ||
        sha(readFileSync(new URL('./observe.mjs', import.meta.url))) !== sha(ownObserver) ||
        sha(readFileSync(fileURLToPath(import.meta.url))) !== sha(ownCollector) ||
        sha(readFileSync(new URL('./comp.dat', import.meta.url))) !== sha(compilerBindingBytes)) incomplete('collector/overlay input changed');
    sealedFiles(root, sourceFiles);
    const expected = closure.map(r => r.path).concat(['atom/src/host/harness/native-atom-runner.original.mjs',
      'atom/src/host/harness/compact-native-observer.mjs']).sort();
    if (json(inventory(compilerRoot)) !== json(expected)) incomplete('private compiler inventory');
    for (const row of closure) {
      if (typeof row.path !== 'string' || isAbsolute(row.path) || row.path.split('/').some(p => p === '..' || p === '' || p === '.') || names.has(row.path)) incomplete('closure path/duplicate');
      names.add(row.path);
      const path = resolve(compilerRoot, row.path);
      if (!within(compilerRoot, realpathSync(path)) || !lstatSync(path).isFile()) incomplete('closure file');
      const data = readFileSync(path);
      // Original closure rows remain unchanged except the single declared
      // copied-runner transform. Its original bytes are checked independently.
      const expected = path === runner ? sha(Buffer.from(patched)) : row.sha256;
      if (sha(data) !== expected || (path !== runner && data.length !== row.bytes)) incomplete(`closure hash ${row.path}`);
      if (path === runner && sha(Buffer.from(original)) !== row.sha256) incomplete('original runner closure hash');
    }
    names.clear();
  };
  preflight();
  const eventPath = resolve(output, 'native-events.jsonl');
  const events = [], receipts = [];
  const save = (name, value, binary = false) => {
    const data = binary ? Buffer.from(value) : Buffer.from(json(value) + '\n');
    if (data.length > maxArtifactBytes) incomplete(`artifact overflow ${name}`);
    const file = openSync(resolve(output, name), 'wx', 0o644);
    try { writeFileSync(file, data); fsyncSync(file); } finally { closeSync(file); }
    receipts.push({ file: name, bytes: data.length, sha256: sha(data) });
  };
  let result, artifacts;
  mkdirSync(output, { recursive: false });
  const fd = openSync(eventPath, 'wx', 0o644);
  try {
    // Only these imports execute the frozen compiler. No top-level compiler
    // import, shell, subprocess, build or CLI fallback is present here.
    const native = await import(pathToFileURL(runner).href);
    if (observed) native.configureCompactObservation({
      selection: 'owners',
      maxEvents: limits.maxEvents ?? 50000, maxBytes: limits.maxEventBytes ?? 16000000,
      maxDepth: limits.maxDepth ?? 32,
      emit(event) { const text = json(event) + '\n'; writeFileSync(fd, text); events.push(event); },
    });
    const { assembleAtomProject } = await import(pathToFileURL(resolve(compilerRoot, 'atom/src/host/application/assemble-atom-project.mjs')).href);
    result = await assembleAtomProject({ root, entry, target, maxInstructions: limits.maxInstructions,
      maxCycles: limits.maxCycles, limits: { maxParts: 255 } });
    if (observed && !result.nativeObservation) incomplete('public API failed to reach configured runner');
    const { renderAtomArtifacts } = await import(pathToFileURL(resolve(compilerRoot, 'atom/src/host/artifacts/render-artifacts.mjs')).href);
    artifacts = renderAtomArtifacts(result, { base, entryAddress: base });
  } finally { try { fsyncSync(fd); } finally { closeSync(fd); } }
  preflight();
  const inputRows = new Map(sourceFiles.map(r => [r.path, r]));
  for (const part of result.parts) {
    const expected = inputRows.get(part.logicalIdentity);
    if (!expected || sha(part.originalBytes) !== expected.sha256 || part.originalBytes.length !== expected.bytes ||
        realpathSync(part.physicalPath) !== resolve(root, expected.path)) incomplete('actual native part not sealed');
  }
  const eventBytes = readFileSync(eventPath);
  receipts.push({ file: 'native-events.jsonl', bytes: eventBytes.length, sha256: sha(eventBytes) });
  save('raw-generation.json', result.generation);
  save('raw-d8.json', artifacts.d8);
  save('raw-layout.json', { layout: result.generation.layout, segments: result.segments });
  save('image.bin', artifacts.bin, true);
  save('raw-symbols.txt', Buffer.from(artifacts.sym), true);
  save('raw-listing.txt', Buffer.from(artifacts.listing), true);
  save('raw-project.json', result.project);
  save('raw-parts.json', result.parts);
  save('raw-native.json', { execution: result.execution, native: result.native, core: result.core,
    memoryLayout: result.memoryLayout, segments: result.segments });
  const observation = observed ? readNativeEvents(events) : { state: 'INCOMPLETE', missing: ['observation disabled'] };
  const facts = { format: 'thorium-owner-capture-v1', state: 'INCOMPLETE', nativeComplete: false,
    unit, side, sourceCommit, mode, observed, observerSelection: 'owners', pin: PIN,
    compilerRoot, root, entry, target, base, execution: result.execution, native: result.native,
    compilerBindingSha256: sha(compilerBindingBytes),
    collectorSha256: sha(ownCollector),
    sourceFiles,
    nativeObservation: result.nativeObservation ?? null,
    runnerSha256: sha(Buffer.from(patched)), observerSha256: sha(ownObserver),
    observation, symbolOrder: result.generation.symbolOrder,
    parts: result.parts.map(p => ({ ordinal: p.ordinal, logicalIdentity: p.logicalIdentity,
      bytes: p.originalBytes.length, sha256: sha(p.originalBytes) })), receipts,
    missing: ['independent baseline/current declaration-owner and coordinate comparison',
      'complete reference-edge accounting is outside this capture', 'reviewed off/on artifact equality'] };
  save('facts.json', { ...facts, receipts: [...receipts] });
  return JSON.parse(json(facts));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [action, planPath, digest, ...rest] = process.argv.slice(2);
    if (!['prepare', 'collect'].includes(action) || !planPath || !/^[a-f0-9]{64}$/.test(digest ?? '') || rest.length) incomplete('action plan sha256 required');
    const bytes = readFileSync(planPath);
    if (sha(bytes) !== digest) incomplete('job plan digest');
    const plan = JSON.parse(bytes);
    const result = action === 'prepare' ? prepareCompiler(plan) : await collectFacts(plan);
    console.log(json(action === 'prepare' ? result : {
      state: 'SCOPED_CAPTURE_UNQUALIFIED', nativeComplete: false,
      unit: result.unit, side: result.side, mode: result.mode, output: result.output ?? plan.output,
      events: result.observation.rawCalls ?? 0, artifacts: result.receipts.length,
    }));
  } catch (error) {
    console.error(error.stack ?? String(error));
    process.exitCode = 70;
  }
}
