import assert from 'node:assert/strict';
import * as fs from 'node:fs';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {symbols, comparePhase, precheck} from './compare.mjs';

const INPUT = '/workspace/scratch/tdbnat01';
const OUTPUT = '/workspace/scratch/tdbout01';
const began = process.hrtime.bigint();
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const rawSpec = fs.readFileSync(join(INPUT, 'tool/inputs.dat'));
const spec = JSON.parse(rawSpec);
const files = []; const phases = [];
let created = false; let active = 'entry'; let calls = 0;
const block = Buffer.alloc(131072);
function clock() { assert.ok(process.hrtime.bigint() - began < 105000000000n, 'single leaf interval105s'); }
function fileHash(path) {
  const value = createHash('sha256'); const fd = fs.openSync(path, 'r');
  try { for (;;) { clock(); const count = fs.readSync(fd, block, 0, block.length, null); if (!count) break; value.update(block.subarray(0, count)); } }
  finally { fs.closeSync(fd); }
  return value.digest('hex');
}
function read(name) { return fs.readFileSync(join(INPUT, name)); }
function save(name, bytes, cap) {
  const raw = Buffer.isBuffer(bytes) ? bytes : typeof bytes === 'string' ? Buffer.from(bytes, 'utf8') : Buffer.from(JSON.stringify(bytes) + '\n');
  assert.ok(raw.length <= cap, 'bounded output ' + name);
  const path = join(OUTPUT, name); const fd = fs.openSync(path, 'wx', 0o600);
  try { fs.fchmodSync(fd, 0o600); fs.writeFileSync(fd, raw); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  const row = {path: name, bytes: raw.length, mode: '0o600', sha256: hash(raw)}; files.push(row); return row;
}
function directory(name) { const path = join(OUTPUT, name); fs.mkdirSync(path, {mode: 0o700}); fs.chmodSync(path, 0o700); }
function syncOneDirectory(name) {
  const fd = fs.openSync(join(OUTPUT, name), 'r');
  try { fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
}
function syncDirectories() {
  for (const name of ['b0', 'b1', 'br', 'load', '']) {
    const path = join(OUTPUT, name);
    if (!fs.existsSync(path)) continue;
    const fd = fs.openSync(path, 'r'); try { fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  }
}

// Preserve optional values and binary types.
// No raw result field is silently omitted.
function pack(value) {
  if (value === undefined) return {type: 'undefined'};
  if (typeof value === 'bigint') return {type: 'bigint', decimal: value.toString()};
  if (value instanceof Error) return {type: 'Error', name: value.name,
    entries: Object.getOwnPropertyNames(value).map(name => [name, pack(value[name])])};
  if (value === null || typeof value === 'string' || typeof value === 'boolean') return value;
  if (typeof value === 'number') { assert.ok(Number.isFinite(value)); return value; }
  if (ArrayBuffer.isView(value)) return {type: value.constructor.name,
    byteLength: value.byteLength, byteOffset: value.byteOffset, bufferByteLength: value.buffer.byteLength, base64: Buffer.from(value.buffer, value.byteOffset, value.byteLength).toString('base64')};
  if (Array.isArray(value)) return {type: 'Array', items: value.map(pack)};
  assert.equal(typeof value, 'object', 'supported raw capture value');
  assert.ok(Object.getPrototypeOf(value) === Object.prototype || Object.getPrototypeOf(value) === null, 'plain raw result object');
  return {type: 'Object', prototype: Object.getPrototypeOf(value) === null ? 'null' : 'Object', entries: Object.entries(value).map(([name, item]) => [name, pack(item)])};
}
function checkInputs() {
  const expectedFiles = [...spec.files.map(row => row.destination), 'tool/inputs.dat', 'copied.dat'].toSorted();
  assert.equal(new Set(expectedFiles).size, 752);
  const foundFiles = []; const foundDirectories = [];
  function walk(path, prefix) {
    assert.ok(fs.lstatSync(path).isDirectory() && fs.realpathSync(path) === path &&
      (fs.lstatSync(path).mode & 0o777) === 0o755, 'plain prepared directory');
    for (const item of fs.readdirSync(path, {withFileTypes: true})) {
      const name = prefix + item.name; const full = join(path, item.name);
      if (item.isDirectory()) { foundDirectories.push(name); walk(full, name + '/'); }
      else { assert.ok(item.isFile() && (fs.lstatSync(full).mode & 0o777) === 0o644 &&
        fs.lstatSync(full).nlink === 1 && fs.realpathSync(full) === full, 'plain prepared file'); foundFiles.push(name); }
      assert.ok(foundFiles.length <= 752 && foundDirectories.length <= spec.directories.length, 'finite prepared tree');
    }
  }
  walk(INPUT, '');
  assert.deepEqual(foundFiles.toSorted(), expectedFiles);
  assert.deepEqual(foundDirectories.toSorted(), [...spec.directories].toSorted());
  for (const row of spec.files) {
    assert.ok(row.destination.split('/').every(part => part && part !== '.' && part !== '..'));
    const path = join(INPUT, row.destination); const st = fs.lstatSync(path);
    assert.ok(st.isFile() && st.nlink === 1 && st.size === row.bytes && (st.mode & 0o777) === 0o644);
    assert.equal(fs.realpathSync(path), path); assert.equal(fileHash(path), row.sha256, row.destination);
  }
  assert.equal(hash(read('tool/inputs.dat')), process.env.TDB_INPUT_SHA);
}
function sources(prefix) {
  return Object.fromEntries(spec.sourceNames.map(name => [name, read(prefix + '/' + name)]));
}
function oldPhase(name, beforeSources) {
  if (name === 'load') return {bin: read('old/out/tdb.bin'), listing: read('old/out/loader.lst').toString('utf8'),
    sources: {'loader.asm': read('old/out/loader.asm'), 'sizes.asm': read('old/out/sizes.asm')}};
  const file = {b0: 'b0', b1: 'b1', br: 'b146'}[name];
  const origin = {b0: 0x200, b1: 0x300, br: 0x9400}[name];
  const oldListing = read('old/out/' + file + '.lst').toString('utf8');
  const header = '    ORG  $' + origin.toString(16).toUpperCase().padStart(4, '0');
  assert.ok(oldListing.split('\n').includes(' '.repeat(20) + 'bodyorg.asm:1'.padEnd(24) + header), 'actual old profile header in native listing');
  return {bin: read('old/out/' + file + '.bin'), sym: read('old/out/' + file + '.sym'),
    listing: oldListing, sources: {...beforeSources, 'bodyorg.asm': Buffer.from(header + '\n')}};
}
function contentBase(generation) {
  const addresses = (generation.images ?? []).map(({address}) => address);
  if (generation.firstImageAddress !== undefined) addresses.push(generation.firstImageAddress);
  for (const event of generation.layout ?? []) if (event.kind === 'reserve' && event.count !== 0) addresses.push(event.address);
  return addresses.length ? Math.min(...addresses) : generation.finalCursor;
}
function projectInputs(raw, inputs) {
  const expected = Object.keys(inputs).filter(name => !['loader.asm', 'reloc.asm'].includes(name));
  const wanted = Object.hasOwn(inputs, 'tdb.asm') ? expected : ['loader.asm', 'sizes.asm'];
  assert.equal(raw.project.parts.length, wanted.length);
  assert.deepEqual(raw.project.parts.map(part => part.logicalIdentity).toSorted(), [...wanted].toSorted());
  for (const part of raw.project.parts) {
    assert.ok(Buffer.from(part.originalBytes).equals(inputs[part.logicalIdentity]), 'genuine native source snapshot');
    assert.ok(Buffer.from(part.compilerBytes).equals(inputs[part.logicalIdentity]), 'unchanged native compiler input');
  }
}
function symMap(bytes) { return new Map(symbols(bytes).map(row => [row.name, row.value])); }
function variableInfo(bin, sym, origin) {
  const table = symMap(sym); const bodyLen = table.get('VARBASE') - origin;
  const varLen = table.get('VAREND') - table.get('VARBASE');
  assert.ok(bodyLen > 0 && varLen >= 0 && bodyLen + varLen <= 8192);
  assert.equal(bin.length, bodyLen + varLen);
  assert.ok(table.get('TDBONCE') - table.get('TDBBODY') >= 67);
  assert.ok(bin.subarray(bodyLen).every(byte => byte === 0));
  return {table, bodyLen, varLen};
}
function recipe(values) {
  return `; Written by tools/build-tdb.mjs.\n\nBODYLEN EQU ${values.BODYLEN}\nVARLEN EQU ${values.VARLEN}\nMAPLEN EQU ${values.MAPLEN}\nARENA EQU 4096\nNPATCH EQU ${values.NPATCH}\nAPAT1 EQU ${values.APAT1}\nAPAT2 EQU ${values.APAT2}\nCACHESZ EQU ${values.CACHESZ}\nARTOP EQU ${values.ARTOP}\n`;
}

async function main() {
  assert.deepEqual(process.argv, [spec.node, join(INPUT, 'tool/build.mjs'), join(INPUT, 'tool/inputs.dat')]);
  assert.deepEqual(process.execArgv, []);
  assert.equal(process.cwd(), INPUT);
  assert.equal(process.execPath, spec.node);
  assert.equal(spec.kind, 'TDB_CURRENT_NATIVE01_INPUTS');
  assert.equal(spec.heapMB, 64);
  assert.equal(spec.standingHeapMaximumMB, 450);
  for (const [name, value] of Object.entries(spec.environment)) assert.equal(process.env[name], value);
  assert.equal(hash(rawSpec), process.env.TDB_INPUT_SHA);
  assert.equal(process.env.NODE_OPTIONS, '--max-old-space-size=' + spec.heapMB);
  const environmentKeys = ['PATH', 'LANG', 'LC_ALL', 'TMPDIR', 'TDB_INPUT_SHA', 'TDB_PREP_SHA', 'TDB_COPY_SHA', 'ORIGO_GUARD', 'NODE_OPTIONS'];
  assert.deepEqual(Object.keys(process.env).toSorted(), environmentKeys.toSorted());
  for (const name of ['TDB_INPUT_SHA', 'TDB_PREP_SHA', 'TDB_COPY_SHA']) assert.match(process.env[name], /^[0-9a-f]{64}$/);
  assert.equal(process.permission?.has('child') ?? null, null, 'no Node permission model');
  assert.match(process.env.ORIGO_GUARD ?? '', /^[1-9][0-9]*$/);
  assert.equal(Number(process.env.ORIGO_GUARD), process.ppid);
  checkInputs();
  const preparationRaw = read('copied.dat'); const preparation = JSON.parse(preparationRaw);
  assert.equal(hash(preparationRaw), process.env.TDB_PREP_SHA);
  assert.equal(preparation.copySpecSha256, process.env.TDB_COPY_SHA);
  assert.equal(preparation.copiedFiles, spec.files.length + 1);
  const expectedCopies = [...spec.files.map(row => ({path: row.destination, bytes: row.bytes, mode: '0o644', sha256: row.sha256})),
    {path: 'tool/inputs.dat', bytes: rawSpec.length, mode: '0o644', sha256: hash(rawSpec)}];
  assert.deepEqual(preparation.files, expectedCopies);
  assert.ok(!fs.existsSync(OUTPUT), 'fresh first native output');
  fs.mkdirSync(OUTPUT, {mode: 0o700}); fs.chmodSync(OUTPUT, 0o700); created = true;
  save('entry.dat', {kind: 'TDB_NATIVE_ACTUAL_ENTRY', nodePid: process.pid, nodeParent: process.ppid,
    argv: process.argv, execArgv: process.execArgv, cwd: process.cwd(), nodeExecPath: process.execPath, environment: process.env, permissionModel: false,
    inputSha256: hash(rawSpec), preparationSha256: hash(preparationRaw), nativeCalls: 0}, 16384);
  const currentSources = sources('src'); const beforeSources = sources('old/src');
  assert.equal(spec.sourceNames.length, 20);
  for (const name of spec.sourceNames) {
    if (name === 'list2.asm') {
      const old = beforeSources[name].toString('latin1'); const needle = '  ld a,1         ; One byte.\n';
      assert.equal(old.split(needle).length, 2);
      assert.equal(currentSources[name].toString('latin1'), old.replace(needle, needle + '  jr stPast\n'));
    } else assert.ok(currentSources[name].equals(beforeSources[name]), 'nineteen unchanged source files');
  }
  const previous = Object.fromEntries(['b0', 'b1', 'br', 'load'].map(name => [name, oldPhase(name, beforeSources)]));
  const grammar = [];
  for (const name of ['b0', 'b1', 'br', 'load']) grammar.push({name,
    ...precheck({kind: name === 'load' ? 'loader' : 'body', before: previous[name], sources: previous[name].sources})});
  save('precheck.dat', {kind: 'COMPLETE_BEFORE_SOURCE_GRAMMAR', phases: grammar, compilerCalls: 0}, 16384);
  active = 'compiler-import'; clock();
  const {assembleAtomProject, renderAtomArtifacts} = await import(pathToFileURL(join(INPUT, 'atom/src/host/index.mjs')));
  async function phase(name, origin, inputs, comparison = {}) {
    active = name; clock(); assert.equal(Number(process.env.ORIGO_GUARD), process.ppid); directory(name);
    for (const [file, bytes] of Object.entries(inputs)) save(name + '/' + file, bytes, 1048576);
    const root = join(OUTPUT, name); const entry = name === 'load' ? 'loader.asm' : 'tdb.asm';
    const start = process.hrtime.bigint(); calls++;
    let raw;
    try { raw = await assembleAtomProject({root, entry, definitions: Object.create(null), target: {start: 0, capacity: 65535}}); }
    catch (error) {
      try { save(name + '/error.dat', pack(error), 4194304); syncOneDirectory(name); }
      catch (retentionError) { console.error(String(retentionError)); }
      throw error;
    }
    projectInputs(raw, inputs); assert.equal(contentBase(raw.generation), origin);
    let artifacts = renderAtomArtifacts(raw, {base: contentBase(raw.generation), entryAddress: origin});
    assert.ok(artifacts.bin.length > 0 && artifacts.bin.length <= (name === 'load' ? 16384 : 8192));
    save(name + '/image.bin', Buffer.from(artifacts.bin), 16384);
    save(name + '/image.lst', artifacts.listing, 2097152);
    save(name + '/image.sym', artifacts.sym, 65536);
    save(name + '/image.d8', artifacts.d8Text, 4194304);
    save(name + '/raw.dat', pack(raw), 33554432);
    const result = comparePhase({kind: name === 'load' ? 'loader' : 'body', before: previous[name],
      current: {bin: artifacts.bin, sym: Buffer.from(artifacts.sym), listing: artifacts.listing, raw},
      oldSources: previous[name].sources, newSources: inputs, ...comparison});
    save(name + '/delta.dat', result, 8388608);
    const metadata = {name, origin, apiCall: calls, elapsedNs: String(process.hrtime.bigint() - start),
      bodyBytes: artifacts.bin.length, globalRows: result.globals.length, sourceEmissions: result.emissions.length,
      projectParts: raw.project.parts.map(part => ({name: part.logicalIdentity, bytes: part.originalBytes.length,
        sha256: hash(Buffer.from(part.originalBytes))})), native: raw.native, nativeComplete: false};
    save(name + '/phase.dat', metadata, 16384); syncOneDirectory(name); syncOneDirectory(''); phases.push(metadata);
    const minimal = {bin: Buffer.from(artifacts.bin), sym: Buffer.from(artifacts.sym), listing: artifacts.listing};
    raw = null; artifacts = null; clock();
    console.log(JSON.stringify({kind: 'TDB_PHASE_RETAINED', name, call: calls}));
    return minimal;
  }
  const header = origin => Buffer.from('    ORG  $' + origin.toString(16).toUpperCase().padStart(4, '0') + '\n');
  let first = await phase('b0', 0x200, {...currentSources, 'bodyorg.asm': header(0x200)});
  const info = variableInfo(first.bin, first.sym, 0x200);
  assert.equal(info.bodyLen, symMap(previous.b0.sym).get('VARBASE') - 0x200 + 2);
  assert.equal(info.varLen, symMap(previous.b0.sym).get('VAREND') - symMap(previous.b0.sym).get('VARBASE'));
  let second = await phase('b1', 0x300, {...currentSources, 'bodyorg.asm': header(0x300)});
  const secondInfo = variableInfo(second.bin, second.sym, 0x300);
  assert.equal(secondInfo.bodyLen, info.bodyLen); assert.equal(secondInfo.varLen, info.varLen);
  const body = Buffer.from(first.bin.subarray(0, info.bodyLen));
  const bitmap = Buffer.alloc(Math.ceil(info.bodyLen / 8)); let relocations = 0;
  for (let index = 0; index < info.bodyLen; index++) {
    const delta = (second.bin[index] - first.bin[index]) & 255; assert.ok(delta === 0 || delta === 1);
    if (delta) { bitmap[index >> 3] |= 0x80 >> (index & 7); relocations++; }
  }
  if (info.bodyLen & 7) assert.equal(bitmap.at(-1) & ((1 << (8 - (info.bodyLen & 7))) - 1), 0);
  const patchOffsets = symbols(first.sym).filter(row => /^VPAT[0-9]+$/.test(row.name)).map(row => row.value - 0x200);
  const patches = Buffer.alloc(patchOffsets.length * 2);
  patchOffsets.forEach((offset, index) => { assert.ok(offset >= 0 && offset < body.length && [0x30, 0x31, 0xf7].includes(body[offset])); patches.writeUInt16LE(offset, index * 2); });
  const a1 = info.table.get('APAT1') - 0x200; const a2 = info.table.get('APAT2') - 0x200;
  const cacheAt = body.readUInt16LE(a1); assert.equal(body.readUInt16LE(a2), 4096);
  const matches = [...first.listing.matchAll(/^ARTOP\s+=([0-9A-F]{4}) /gm)]; assert.equal(matches.length, 1);
  const artop = parseInt(matches[0][1], 16);
  const basePage = ((0xb400 - info.bodyLen - info.varLen) >> 8) & 255; assert.equal(basePage << 8, 0x9400);
  second = null;
  let relocated = await phase('br', basePage << 8, {...currentSources, 'bodyorg.asm': header(basePage << 8)});
  const relocatedInfo = variableInfo(relocated.bin, relocated.sym, basePage << 8);
  assert.equal(relocatedInfo.bodyLen, info.bodyLen); assert.equal(relocatedInfo.varLen, info.varLen);
  for (let index = 0; index < info.bodyLen; index++) {
    const marked = (bitmap[index >> 3] >> (7 - (index & 7))) & 1;
    assert.equal(relocated.bin[index], (body[index] + (marked ? basePage - 2 : 0)) & 255);
  }
  const values = {BODYLEN: info.bodyLen, VARLEN: info.varLen, MAPLEN: bitmap.length, ARENA: 4096,
    NPATCH: patchOffsets.length, APAT1: a1, APAT2: a2, CACHESZ: 4096 - cacheAt, ARTOP: artop};
  const loader = Buffer.concat([currentSources['loader.asm'], Buffer.from('\n'), currentSources['reloc.asm']]);
  const loadInputs = {'loader.asm': loader, 'sizes.asm': Buffer.from(recipe(values)),
    'body.bin': body, 'bitmap.bin': bitmap, 'patches.bin': patches};
  first = null; relocated = null;
  let loaded = await phase('load', 0x100, loadInputs, {payloads: {'body.bin': body, 'bitmap.bin': bitmap, 'patches.bin': patches}, generated: values});
  save('tdb.com', loaded.bin, 16384);
  const figures = {...values, resident: info.bodyLen + info.varLen, relocations,
    comBytes: loaded.bin.length, comSha256: hash(loaded.bin), patchOffsets,
    loaderSourceMap: {prefixBytes: currentSources['loader.asm'].length, separatorBytes: 1,
      relocStartsAt: currentSources['loader.asm'].length + 1, rawCombinedSourceRetained: 'load/loader.asm'}};
  loaded = null;
  figures.nativeRoles = Object.fromEntries(Object.entries(spec.nativeRoles).map(([role, path]) => {
    const row = files.find(item => item.path === path); assert.ok(row); return [role, {...row}];
  }));
  save('figures.dat', figures, 16384);
  checkInputs(); clock();
  assert.equal(calls, 4);
  save('result.dat', {kind: 'TDB_CURRENT_NATIVE_CANDIDATE_REVIEW_REQUIRED', calls, phases,
    sourceFiles: 20, unchangedSources: 19, soleSourceInsertion: 'list2.asm:418 JR STPAST',
    globals: [509, 509, 509, 32], resident: figures.resident, comSha256: figures.comSha256,
    nativeComplete: false, nativeOwnerQualified: false, DBE53SessionsRun: false,
    gateAccepted: false, productAccepted: false, nextJobAllocated: false, retry: false}, 16384);
  save('manifest.dat', {kind: 'TDB_CURRENT_NATIVE_OUTPUT_INVENTORY', excludesOnlySelf: 'manifest.dat', files: [...files]}, 262144);
  syncDirectories(); clock();
  console.log(JSON.stringify({kind: 'TDB_BUILD_COMPLETE', calls, pendingReview: true}));
}
try { await main(); }
catch (error) {
  if (created) {
    try { save('fail.dat', {kind: 'FIRST_TDB_NATIVE_FAILURE', active, calls,
      error: String(error.stack ?? error).slice(0, 8192), completedPhases: phases.map(phase => phase.name), retry: false}, 16384); syncDirectories(); }
    catch (retentionError) { console.error(String(retentionError)); }
  }
  console.error(error.stack ?? String(error)); process.exitCode = 70;
}
