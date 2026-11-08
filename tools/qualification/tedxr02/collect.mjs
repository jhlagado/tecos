// Baseline capture library. A reviewed
// outer and allocation are still needed.
import { createHash } from 'node:crypto';
import {
  openSync, closeSync, readSync, writeSync,
  fsyncSync, fchmodSync, fstatSync,
  lstatSync, readdirSync, realpathSync,
  mkdirSync, chmodSync, constants,
} from 'node:fs';
import { dirname, resolve, relative, isAbsolute } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { packedSymbol } from './observe.mjs';
import { PROJECTED } from './overlay.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const BASE = '/workspace/scratch/tedxr02-base01';
const COMPILER = '/workspace/scratch/tedxr02-atom01';
const OUTPUT = '/workspace/scratch/tedxrb01';
const RUNNER = 'atom/src/host/harness/native-atom-runner.mjs';
const ORIGINAL = 'atom/src/host/harness/native-atom-runner.original.mjs';
const OBSERVER = 'atom/src/host/harness/compact-native-observer.mjs';
const TARGET = Object.freeze({ start: 256, capacity: 65279 });
const MAX_ARTIFACT = 64000000;
const MAX_EVENTS = 16000000;
const MAX_TOTAL = 256000000;
const NORMAL_FILES = Object.freeze([
  'events.dat', 'program.com', 'raw.sym', 'raw.lst', 'map.d8',
  'gen.dat', 'layout.dat', 'project.dat', 'parts.dat', 'native.dat',
  'globals.dat', 'final.dat', 'inputs.dat', 'code.dat', 'source.dat', 'plan.dat',
  'baseline.dat', 'facts.dat',
]);
const CODE_FILES = Object.freeze([
  'basis.dat', 'files.dat', 'observe.mjs', 'overlay.dat', 'overlay.mjs',
  'readme.md', 'recipe.dat', 'runner.dat', 'runtime.dat', 'source.dat',
  'specimen.dat', 'collect.mjs',
]);
let used = false;
const secondaryCloseErrors = [];
const need = (ok, code) => { if (!ok) throw new Error(code); };
const sha = data => createHash('sha256').update(data).digest('hex');
const encode = value => JSON.stringify(value, function (key, item) {
  const original = this[key];
  if (ArrayBuffer.isView(original)) {
    need(original instanceof Uint8Array, 'XR02_BYTE_ARRAY_TYPE');
    return [...original];
  }
  need(!['bigint', 'function', 'symbol'].includes(typeof item) &&
    (typeof item !== 'number' || Number.isFinite(item)), 'XR02_SERIALIZABLE_VALUE');
  return item;
});
const equal = (left, right) => encode(left) === encode(right);
const stable = value => [value.dev, value.ino, value.size, value.mtimeNs,
  value.ctimeNs, value.nlink, value.mode].join(':');
const safe = name => typeof name === 'string' && name && !isAbsolute(name) &&
  !name.includes('\\') && name.split('/').every(p => p && p !== '.' && p !== '..');
function plainParents(path) {
  for (let at = dirname(path); ; at = dirname(at)) {
    need(lstatSync(at).isDirectory(), 'XR02_PLAIN_PARENT');
    if (at === dirname(at)) break;
  }
}
function exists(path) {
  try { lstatSync(path); return true; }
  catch (error) { if (error.code === 'ENOENT') return false; throw error; }
}

// A secondary close error must leave
// the original body error in flight.
function closeOwned(fd, bodyFailed, context) {
  try { closeSync(fd); }
  catch (error) {
    if (!bodyFailed) throw error;
    try { secondaryCloseErrors.push({ context, error: String(error), stack: error.stack ?? null }); }
    catch (retentionError) {
      try { console.error(retentionError.stack ?? String(retentionError)); } catch {}
    }
    try { console.error('XR02_SECONDARY_CLOSE', context, error.stack ?? String(error)); } catch {}
  }
}

// Exact descriptors and EOF checks also
// apply to files read after assembly.
function read(path, maximum, expected, retain = false) {
  plainParents(path);
  const before = lstatSync(path, { bigint: true });
  need(before.isFile() && before.nlink === 1n && before.size <= BigInt(maximum),
    'XR02_REGULAR_INPUT');
  const fd = openSync(path, constants.O_RDONLY | constants.O_NOFOLLOW);
  const hash = createHash('sha256'), chunks = [];
  let bytes = 0, after, bodyFailed = false;
  try {
    need(stable(before) === stable(fstatSync(fd, { bigint: true })), 'XR02_OPEN_IDENTITY');
    const block = Buffer.alloc(131072);
    for (;;) {
      const count = readSync(fd, block, 0, block.length, null);
      if (!count) break;
      bytes += count;
      need(bytes <= maximum, 'XR02_INPUT_CAP');
      hash.update(block.subarray(0, count));
      if (retain) chunks.push(Buffer.from(block.subarray(0, count)));
    }
    after = fstatSync(fd, { bigint: true });
  } catch (error) { bodyFailed = true; throw error; }
  finally { closeOwned(fd, bodyFailed, 'read'); }
  need(bytes === Number(before.size) && stable(before) === stable(after) &&
    stable(after) === stable(lstatSync(path, { bigint: true })), 'XR02_INPUT_EOF');
  const row = { path, realpath: realpathSync(path), bytes,
    sha256: hash.digest('hex'), mode: `0o${Number(after.mode & 0o777n).toString(8)}` };
  if (expected) need(row.realpath === path && row.bytes === expected.bytes &&
    row.sha256 === expected.sha256 && row.mode === expected.mode, 'XR02_INPUT_BINDING');
  return retain ? { row, data: Buffer.concat(chunks, bytes) } : row;
}
function object(name) {
  const value = read(resolve(HERE, name), 4000000, undefined, true);
  return { row: value.row, value: JSON.parse(value.data) };
}
function tree(root, rows, directories) {
  need(realpathSync(root) === root && lstatSync(root).isDirectory() &&
    (lstatSync(root).mode & 0o777) === 0o700, 'XR02_PRIVATE_ROOT');
  const files = [], dirs = [];
  function walk(prefix = '') {
    for (const name of readdirSync(resolve(root, prefix)).sort()) {
      const rel = prefix ? `${prefix}/${name}` : name;
      const st = lstatSync(resolve(root, rel));
      need(safe(rel) && !st.isSymbolicLink(), 'XR02_PRIVATE_PATH');
      if (st.isDirectory()) {
        need((st.mode & 0o777) === 0o700, 'XR02_PRIVATE_DIRECTORY_MODE');
        dirs.push(rel);
        need(dirs.length <= directories.length, 'XR02_PRIVATE_CENSUS_CAP');
        walk(rel);
      } else {
        need(st.isFile() && st.nlink === 1, 'XR02_PRIVATE_FILE');
        files.push(rel);
      }
      need(files.length <= rows.length && dirs.length <= directories.length,
        'XR02_PRIVATE_CENSUS_CAP');
    }
  }
  walk();
  need(new Set(rows.map(x => x.relative)).size === rows.length &&
    equal(files.sort(), rows.map(x => x.relative).sort()) &&
    equal(dirs.sort(), [...directories].sort()), 'XR02_PRIVATE_CENSUS');
  return rows.map(row => {
    need(safe(row.relative), 'XR02_PRIVATE_RELATIVE');
    return read(resolve(root, row.relative), MAX_ARTIFACT, row);
  });
}
function syncDirectory(path) {
  const fd = openSync(path, constants.O_RDONLY | constants.O_DIRECTORY | constants.O_NOFOLLOW);
  let bodyFailed = false;
  try { fsyncSync(fd); }
  catch (error) { bodyFailed = true; throw error; }
  finally { closeOwned(fd, bodyFailed, 'directory-fsync'); }
}
function completeWrite(fd, raw) {
  for (let at = 0; at < raw.length;) {
    const count = writeSync(fd, raw, at, raw.length - at);
    need(count > 0, 'XR02_POSITIVE_WRITE');
    at += count;
  }
}
function baselineSymbols(raw, expected) {
  need(raw.at(-1) === 26, 'XR02_RAW_SYM_EOF');
  const lines = raw.subarray(0, raw.length - 1).toString('latin1').split('\r\n');
  need(lines.pop() === '', 'XR02_RAW_SYM_ENDING');
  const rows = lines.map(line => {
    const match = /^([0-9A-F]{4}) ([A-Z0-9_]+)$/.exec(line);
    need(match && match[0] === line, 'XR02_RAW_SYM_ROW');
    return { name: match[2], value: parseInt(match[1], 16) };
  });
  need(rows.length === 1021 && new Set(rows.map(x => x.name)).size === 1021 &&
    equal(rows, expected.rawSymbolRows), 'XR02_RAW_SYMBOL1021');
  const values = new Map(rows.map(x => [x.name, x.value]));
  need(expected.ledgerRows.length === 589, 'XR02_LEDGER589_COUNT');
  for (const row of expected.ledgerRows)
    need(values.get(row.rawName) === row.value, 'XR02_LEDGER589_VALUE');
  need(Object.keys(expected.fixedStorage).length === 240, 'XR02_STORAGE240_COUNT');
  for (const [name, value] of Object.entries(expected.fixedStorage))
    need(values.get(name) === value, 'XR02_STORAGE240_VALUE');
  return { rawNames: rows.length, ledgerAliases: 589, storageValues: 240 };
}
function finalGlobals(result, end) {
  const records = result.nativeGlobalRecords;
  need(Array.isArray(records) && records.length <= 3040 && end?.stage === 'end',
    'XR02_FINAL_GLOBAL_SOURCE');
  const first = result.memoryLayout.symbolStart, limit = result.memoryLayout.symbolEnd;
  need(first === 0x4100 && limit === 0xa000 && end.state.globalEnd === first + records.length * 8 &&
    first + records.length * 8 <= limit, 'XR02_FINAL_GLOBAL_GEOMETRY');
  const decoded = records.map((row, index) => {
    need(row.address === first + index * 8 && ArrayBuffer.isView(row.bytes) &&
      row.bytes.length === 8, 'XR02_FINAL_GLOBAL_RECORD');
    const symbol = packedSymbol(row.bytes, 0);
    need(!symbol.private && symbol.defined, 'XR02_FINAL_GLOBAL_FLAGS');
    return { address: row.address, ...symbol, pointer: row.address };
  });
  need(equal(decoded.map(x => x.name), result.generation.symbolOrder) &&
    equal(end.symbolOrder, result.generation.symbolOrder), 'XR02_FINAL_GLOBAL_ORDER');
  return decoded;
}

// This function captures the baseline
// only. It supplies no execution grant.
export async function collectBaseline() {
  need(!used, 'XR02_ONE_API_CALL'); used = true;
  need(process.platform === 'linux' && process.env.NODE_OPTIONS === '--max-old-space-size=64',
    'XR02_EFFECTIVE_HEAP');
  const source = object('source.dat'), recipe = object('recipe.dat'), overlay = object('overlay.dat');
  const compiler = recipe.value.phases.find(x => x.phase === 'compiler692');
  const baseline = recipe.value.phases.find(x => x.phase === 'baseline27');
  need(compiler?.files === 692 && baseline?.files === 27 && compiler.root === COMPILER &&
    baseline.root === BASE && source.value.entry === 'ted.asm', 'XR02_FIXED_BASELINE_RECIPE');
  const codeBefore = CODE_FILES.map(name => read(resolve(HERE, name), 4000000, undefined, true));
  let inputRows;
  const preflight = () => {
    tree(COMPILER, compiler.rows, compiler.directories);
    inputRows = tree(BASE, baseline.rows, []);
    need(read(resolve(COMPILER, RUNNER), MAX_ARTIFACT).sha256 === PROJECTED &&
      read(resolve(COMPILER, ORIGINAL), MAX_ARTIFACT).sha256 === overlay.value.originalRunnerSha256 &&
      read(resolve(COMPILER, OBSERVER), MAX_ARTIFACT).sha256 === overlay.value.observerSha256,
      'XR02_PRIVATE_OVERLAY');
    for (const before of codeBefore)
      need(read(before.row.path, 4000000).sha256 === before.row.sha256, 'XR02_COLLECTOR_SOURCE_CHANGED');
  };
  preflight();
  need(!exists(OUTPUT) && realpathSync(dirname(OUTPUT)) === dirname(OUTPUT), 'XR02_FRESH_OUTPUT');
  plainParents(OUTPUT);
  mkdirSync(OUTPUT, { mode: 0o700 });
  chmodSync(OUTPUT, 0o700);
  let eventFd, eventBytes = 0, eventCount = 0, end, total = 0;
  const receipts = [];
  function save(name, value, binary = false) {
    need(NORMAL_FILES.includes(name) || name === 'fail.dat', 'XR02_OUTPUT_NAME');
    const raw = binary ? Buffer.from(value) : Buffer.from(encode(value) + '\n');
    need(raw.length <= (name === 'fail.dat' ? 16384 : MAX_ARTIFACT) &&
      total + raw.length <= MAX_TOTAL, 'XR02_ARTIFACT_CAP');
    total += raw.length;
    const path = resolve(OUTPUT, name);
    const fd = openSync(path, constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW, 0o600);
    let stored, bodyFailed = false;
    try {
      fchmodSync(fd, 0o600); completeWrite(fd, raw); fsyncSync(fd);
      stored = fstatSync(fd, { bigint: true });
    } catch (error) { bodyFailed = true; throw error; }
    finally { closeOwned(fd, bodyFailed, 'write-fsync'); }
    const row = read(path, raw.length, { bytes: raw.length, sha256: sha(raw), mode: '0o600' });
    need(stable(stored) === stable(lstatSync(path, { bigint: true })), 'XR02_CREATED_OUTPUT_IDENTITY');
    receipts.push({ name, ...row });
    return row;
  }
  function closeEvents() {
    if (eventFd === undefined) return [];
    const fd = eventFd; eventFd = undefined;
    const errors = [];
    try { fsyncSync(fd); } catch (error) { errors.push(error); }
    try { closeSync(fd); } catch (error) { errors.push(error); }
    return errors;
  }
  try {
    save('inputs.dat', inputRows);
    save('code.dat', codeBefore.map(x => ({ ...x.row, encoding: 'base64', sourceBytes: x.data.toString('base64') })));
    save('source.dat', source.value);
    save('plan.dat', { kind: 'XR02_BASELINE_API_CAPTURE', target: TARGET, entry: 'ted.asm',
      definitions: {}, defaultSink: true, trace: false, output: OUTPUT,
      source: source.row, recipe: recipe.row, overlay: overlay.row,
      maxArtifactBytes: MAX_ARTIFACT, maxEvents: 50000, maxEventBytes: MAX_EVENTS,
      maxDepth: 32, maxAggregateBytes: MAX_TOTAL, outputFiles: NORMAL_FILES });
    eventFd = openSync(resolve(OUTPUT, 'events.dat'),
      constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW, 0o600);
    fchmodSync(eventFd, 0o600);
    const native = await import(pathToFileURL(resolve(COMPILER, RUNNER)).href);
    native.configureCompactObservation({ selection: 'owners', maxEvents: 50000,
      maxBytes: MAX_EVENTS, maxDepth: 32, emit(event) {
        const bytes = Buffer.from(encode(event) + '\n');
        need(event.sequence === eventCount + 1 && eventCount < 50000 &&
          !end && eventBytes + bytes.length <= MAX_EVENTS &&
          total + bytes.length <= MAX_TOTAL, 'XR02_EVENT_CAP_ORDER');
        eventBytes += bytes.length; total += bytes.length;
        completeWrite(eventFd, bytes); eventCount++;
        if (event.stage === 'end') end = event;
      } });
    const { assembleAtomProject } = await import(pathToFileURL(resolve(COMPILER,
      'atom/src/host/application/assemble-atom-project.mjs')).href);
    const result = await assembleAtomProject({ root: BASE, entry: 'ted.asm', target: TARGET,
      maxInstructions: 200000000, maxCycles: 2000000000, limits: { maxParts: 255 } });
    const closingErrors = closeEvents();
    for (const error of closingErrors) console.error(error.stack ?? String(error));
    need(closingErrors.length === 0, 'XR02_EVENT_CLOSE');
    save('gen.dat', result.generation);
    save('layout.dat', { layout: result.generation.layout, segments: result.segments });
    save('project.dat', result.project); save('parts.dat', result.parts);
    save('native.dat', { execution: result.execution, native: result.native,
      core: result.core, memoryLayout: result.memoryLayout, segments: result.segments });
    save('globals.dat', { raw: result.nativeGlobalRecords });
    const eventRow = read(resolve(OUTPUT, 'events.dat'), MAX_EVENTS);
    need(eventRow.bytes === eventBytes && eventRow.mode === '0o600' && result.nativeObservation && end &&
      result.nativeObservation.events === eventCount && result.nativeObservation.bytes === eventBytes,
      'XR02_COMPLETE_EVENTS');
    receipts.push({ name: 'events.dat', ...eventRow });
    preflight();
    need(result.native.carry === 0 && result.native.status === 0 &&
      result.generation.target.start === 256 && result.generation.target.capacity === 65279,
      'XR02_NATIVE_TARGET_STATUS');
    need(result.parts.length === 27 && result.project.parts === result.parts,
      'XR02_ACTUAL_PART_COUNT');
    const partNames = new Set();
    for (const part of result.parts) {
      const row = baseline.rows.find(x => x.relative === part.logicalIdentity);
      need(row && !partNames.has(part.logicalIdentity) &&
        part.originalBytes.length === row.bytes && sha(part.originalBytes) === row.sha256 &&
        realpathSync(part.physicalPath) === resolve(BASE, row.relative), 'XR02_ACTUAL_SOURCE');
      partNames.add(part.logicalIdentity);
    }
    const addresses = (result.generation.images ?? []).map(x => x.address);
    if (result.generation.firstImageAddress !== undefined) addresses.push(result.generation.firstImageAddress);
    for (const event of result.generation.layout ?? [])
      if (event.kind === 'reserve' && event.count !== 0) addresses.push(event.address);
    const base = addresses.length ? Math.min(...addresses) : result.generation.finalCursor;
    need(base === 256, 'XR02_CLI_CONTENT_BASE');
    const { renderAtomArtifacts, writeAtomCom } = await import(pathToFileURL(resolve(COMPILER,
      'atom/src/host/artifacts/render-artifacts.mjs')).href);
    const artifacts = renderAtomArtifacts(result, { base, entryAddress: 256 });
    const com = writeAtomCom(Object.freeze({ base, end: base + artifacts.bin.length,
      bytes: artifacts.bin }), { entryAddress: 256 });
    save('program.com', com, true); save('raw.sym', Buffer.from(artifacts.sym), true);
    save('raw.lst', Buffer.from(artifacts.listing), true); save('map.d8', Buffer.from(artifacts.d8Text), true);
    const globals = finalGlobals(result, end);
    save('final.dat', { decoded: globals });
    const expected = source.value.expectedBaseline;
    need(com.length === expected.comBytes && sha(com) === expected.comSha256 &&
      sha(Buffer.from(artifacts.sym)) === expected.rawSymSha256, 'XR02_BASELINE_6F_SYM');
    const validation = baselineSymbols(Buffer.from(artifacts.sym), source.value);
    const values = new Map(source.value.rawSymbolRows.map(x => [x.name, x.value]));
    need(globals.length === 1021 && globals.every(x => values.get(x.name) === x.value),
      'XR02_FINAL_TABLE_BASELINE_VALUES');
    save('baseline.dat', { state: 'EXPECTED_BASELINE_BYTES_MATCH_PENDING_REVIEW',
      ...validation, finalGlobalRecords: globals.length, candidateUseAuthorised: false });
    save('facts.dat', { state: 'BASELINE_CAPTURE_PENDING_INDEPENDENT_REVIEW', nativeComplete: false,
      pid: process.pid, parentPid: process.ppid, cwd: process.cwd(), executable: process.execPath,
      argv: process.argv, nativeObservation: result.nativeObservation,
      sourceEntry: 'ted.asm', rendererGeneratorEntry: artifacts.d8.generator?.inputs?.entry ?? null,
      rendererEntryDoesNotReplaceSealedRoot: true, eventCount, eventBytes,
      aggregateBytesReservedBeforeFacts: total,
      receipts: [...receipts], outputFiles: NORMAL_FILES,
      missing: ['actual whole-price/ending review', 'Linux namedA positive',
        'candidate source/native comparison', 'continuous guest fixture controls', 'standing gates'] });
    need(equal(readdirSync(OUTPUT).sort(), [...NORMAL_FILES].sort()), 'XR02_OUTPUT_CENSUS');
    for (const row of receipts) read(row.path, row.bytes, row);
    syncDirectory(OUTPUT); syncDirectory(dirname(OUTPUT));
    preflight();
    return { state: 'BASELINE_CAPTURE_PENDING_REVIEW', nativeComplete: false,
      output: OUTPUT, artifacts: NORMAL_FILES.length, eventCount, eventBytes };
  } catch (error) {
    for (const closingError of closeEvents())
      console.error(closingError.stack ?? String(closingError));
    // Retain the first endpoint. The outer
    // records the complete thrown error.
    if (!exists(resolve(OUTPUT, 'fail.dat'))) {
      try { save('fail.dat', { state: 'FIRST_BASELINE_CAPTURE_FAILURE', error: String(error),
        eventCount, eventBytesReserved: eventBytes, aggregateBytesReservedBeforeFailure: total,
        secondaryCloseErrors: [...secondaryCloseErrors],
        completedFiles: receipts.map(x => x.name), retry: false,
        nativeComplete: false }); syncDirectory(OUTPUT); }
      catch (retentionError) { console.error(retentionError.stack ?? String(retentionError)); }
    }
    throw error;
  }
}
