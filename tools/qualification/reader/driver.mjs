// Direct reader model and four controls.
// Every offer is inactive source only.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {closeSync, constants, existsSync, lstatSync, mkdirSync, openSync, readFileSync, writeSync} from 'node:fs';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const names = new Set(['hash', 'permit', 'nonzero', 'overrun', 'control', 'matrix']);
const [job, ...rest] = process.argv.slice(2);
assert.ok(names.has(job) && rest.length === 0, 'one closed selector');
const offer = JSON.parse(readFileSync(join(here, job + '.dat')));
const bundle = JSON.parse(readFileSync(join(here, 'bundle.dat')));
assert.equal(offer.job, job);
const out = offer.work, rows = [], completed = [];
let modelImportAttempted = false, modelImportCompleted = false, modelApiCalls = 0;
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
class Refusal extends Error {
  constructor(code, message = code) { super(message); this.code = code; }
}
const need = (condition, code) => { if (!condition) throw new Refusal(code); };
function put(name, bytes, bound = 4194304) {
  if (!Buffer.isBuffer(bytes)) bytes = Buffer.from(JSON.stringify(bytes, null, 2) + '\n');
  need(bytes.length > 0 && bytes.length <= bound, 'OUTPUT_BOUND');
  const destination = join(out, name);
  mkdirSync(dirname(destination), {recursive: true, mode: 0o700});
  const bits = [constants.O_TRUNC, constants.O_CREAT, constants.O_WRONLY, constants.O_EXCL, constants.O_SYNC];
  assert.ok(bits.every(n => Number.isInteger(n) && n > 0), 'Linux synchronous exclusive-create flags required');
  const fd = openSync(destination, bits.reduce((flags, n) => flags | n, 0), 0o600);
  try {
    let offset = 0;
    while (offset < bytes.length) {
      const count = writeSync(fd, bytes, offset, bytes.length - offset);
      assert.ok(Number.isInteger(count) && count > 0 && count <= bytes.length - offset,
        'synchronous output write made invalid progress');
      offset += count;
    }
  } finally { closeSync(fd); }
  rows.push({path: name, bytes: bytes.length, sha256: sha(bytes), mode: '0o600'});
}
function source(row) {
  need(typeof row.path === 'string' && !row.path.startsWith('/') &&
    row.path.split('/').every(p => p && p !== '.' && p !== '..'), 'CONTAINED_SOURCE');
  const path = join(here, row.path), st = lstatSync(path);
  need(st.isFile() && !st.isSymbolicLink() && st.size === row.bytes, 'INPUT_TYPE_SIZE');
  const bytes = readFileSync(path);
  need(sha(bytes) === row.sha256, 'INPUT_HASH_MISMATCH');
  return bytes;
}
function historical(matrix) {
  const old = JSON.parse(readFileSync(join(here, 'prior/cases.dat')));
  assert.equal(old.cases.length, 64);
  assert.equal(matrix.cases.length, 115);
  assert.deepEqual(matrix.request, old.request);
  assert.deepEqual(matrix.request, bundle.defaultRequest);
  assert.equal(Object.keys(matrix.fixtures).length, 20);
  assert.deepEqual(matrix.cases.map(c => c.id), bundle.orderedCaseIDs);
  assert.equal(new Set(matrix.cases.map(c => c.id)).size, 115);
  for (const [name, fixture] of Object.entries(old.fixtures)) assert.deepEqual(matrix.fixtures[name], fixture);
  for (const prior of old.cases) {
    const current = matrix.cases.find(c => c.id === prior.id);
    assert.ok(current);
    assert.deepEqual(Object.keys(current).sort(), Object.keys(prior).sort());
    for (const [field, value] of Object.entries(prior)) {
      if (field === 'dbgPath' || field === 'imagePath') {
        const original = 'studies/p5-tdb/evidence/dbs2/' + value;
        const row = bundle.payload.find(r => r.originalPath === original);
        assert.ok(row);
        assert.ok(source(row).equals(readFileSync(resolve(out, current[field]))));
      } else if (prior.id === 'A-odd-base-alignment' && field === 'expect') {
        assert.equal(value['arena.arenaBytes'], 1253);
        assert.deepEqual(current[field], {...value, 'arena.arenaBytes': 1255});
      } else assert.deepEqual(current[field], value);
    }
  }
}

async function main() {
  need(!existsSync(out), 'FRESH_FIRST_ATTEMPT');
  mkdirSync(out, {mode: 0o700});
  try {
    const guard = process.env.ORIGO_GUARD;
    need(/^[1-9][0-9]*$/.test(guard ?? '') && Number(guard) === process.ppid, 'ACTUAL_GUARD_PARENT');
    const childPermission = process.permission?.has('child') ?? null;
    put('entry.dat', {job, nodePid: process.pid, nodeParent: process.ppid, guard,
      childPermission, argv: process.argv, execArgv: process.execArgv, cwd: process.cwd(),
      nodeExecPath: process.execPath, nodeOptions: process.env.NODE_OPTIONS, modelImportAttempted: false, modelImportCompleted: false, modelApiCalls: 0}, 16384);
    if (job === 'permit') assert.equal(childPermission, true, 'permit control requires effective child permission');
    need(childPermission === false, 'CHILD_PERMISSION_REQUIRED');
    if (job === 'nonzero') throw new Refusal('INERT_NONZERO');
    if (job === 'overrun') {
      const began = process.hrtime.bigint();
      while (process.hrtime.bigint() - began < 30000000000n) {}
      throw new Refusal('OVERRUN_RETURNED');
    }
    if (job === 'hash') {
      const row = bundle.payload.find(r => r.path === 'model.mjs');
      assert.ok(row);
      assert.equal(row.sha256, bundle.modelSha256);
      assert.match(row.sha256, /^[0-9a-f]{64}$/);
      const wrong = (row.sha256[0] === '0' ? '1' : '0') + row.sha256.slice(1);
      source({...row, sha256: wrong});
      throw new Refusal('HASH_CONTROL_DID_NOT_REFUSE');
    }
    need(bundle.kind === 'DIRECT_READER_MODEL_SOURCE_BUNDLE' && bundle.semanticFiles === 13 &&
      bundle.semanticBytes === 224234 && bundle.payload.length === 13, 'EXACT_BUNDLE');
    need(new Set(bundle.payload.map(r => r.path)).size === 13 &&
      new Set(bundle.payload.map(r => r.alias)).size === 13, 'UNIQUE_INPUT_MAP');
    const ledgerRaw = readFileSync(join(here, 'prior.dat'));
    need(sha(ledgerRaw) === bundle.priorLedgerSha256, 'PRIOR_LEDGER');
    const ledger = JSON.parse(ledgerRaw);
    need(ledger.files.length === 11, 'ELEVEN_PRIOR_PINS');
    for (const pin of ledger.files) {
      const row = bundle.payload.find(r => r.originalPath === pin.path);
      need(row && row.bytes === pin.bytes && row.sha256 === pin.sha256, 'PRIOR_PIN_MAPPING');
    }
    const identities = [];
    for (const row of bundle.payload) {
      need(!row.alias.startsWith('/') && row.alias.split('/').every(p => p && p !== '.' && p !== '..'), 'CONTAINED_ALIAS');
      const bytes = source(row);
      put(row.alias, bytes, row.bytes);
      identities.push({path: row.path, alias: row.alias, bytes: row.bytes, sha256: row.sha256});
    }
    put('input.dat', identities);
    need(sha(readFileSync(join(here, 'model.mjs'))) === bundle.modelSha256 &&
      sha(readFileSync(join(here, 'cases.dat'))) === bundle.casesSha256, 'ACTIVE_MODEL_CASES');
    const matrix = JSON.parse(readFileSync(join(here, 'cases.dat')));
    historical(matrix);
    modelImportAttempted = true;
    const api = await import(pathToFileURL(join(here, 'model.mjs')).href);
    modelImportCompleted = true;
    let readings;
    if (job === 'control') {
      assert.equal(typeof api.runCase, 'function');
      for (const id of bundle.controlIDs) {
        modelApiCalls++;
        const result = api.runCase(matrix, out, id);
        completed.push(result);
        put('case' + completed.length + '.dat', result);
      }
      assert.deepEqual(completed.map(c => c.id), bundle.controlIDs);
      readings = {cases: completed, nativeIntegration: false};
    } else {
      need(job === 'matrix', 'MODEL_SELECTOR');
      assert.equal(typeof api.matrix, 'function');
      modelApiCalls++;
      readings = api.matrix(matrix, out);
      assert.deepEqual(readings.cases.map(c => c.id), bundle.orderedCaseIDs);
    }
    need(readings.nativeIntegration === false && readings.cases.every(c => typeof c.ok === 'boolean'), 'ACTUAL_TYPED_READINGS');
    put('reads.dat', readings);
    for (const row of bundle.payload) source(row);
    need(sha(readFileSync(join(here, 'prior.dat'))) === bundle.priorLedgerSha256, 'POST_MODEL_LEDGER');
    put('result.dat', {state: 'HOST_MODEL_COLLECTED_REVIEW_REQUIRED', job, retry: false,
      nodePid: process.pid, nodeParent: process.ppid, guard,
      modelImportAttempted, modelImportCompleted, modelApiCalls,
      declaredCases: readings.cases.length, matrixCases: 115, historicalCases: 64,
      caseIDs: readings.cases.map(c => c.id), modelSha256: bundle.modelSha256, casesSha256: bundle.casesSha256,
      nativeIntegration: false, newNativeMeasurements: false, sharedWireSelected: false,
      productGateAcceptance: false, nextJobAllocated: false}, 16384);
  } catch (error) {
    try {
      put('fail.dat', {state: 'ACTUAL_DRIVER_REFUSAL_REVIEW_REQUIRED', job,
        code: error instanceof Refusal ? error.code : 'UNEXPECTED_ERROR',
        name: String(error?.name), message: String(error?.message).slice(0, 8192),
        modelImportAttempted, modelImportCompleted, modelApiCalls,
        completedControlIDs: completed.map(c => c.id), fullMatrixPartialRowsObserved: false,
        nativeIntegration: false, retry: false}, 16384);
    } catch (retentionError) { console.error(retentionError.stack ?? String(retentionError)); }
    console.error(error.stack ?? String(error));
    process.exitCode = job === 'nonzero' && error.code === 'INERT_NONZERO' ? 71 : 70;
  } finally {
    put('manifest.dat', {kind: 'COMPLETE_ACTUAL_READER_OUTPUT', excludesOnlySelf: true,
      files: rows.toSorted((a, b) => a.path.localeCompare(b.path))}, 1048576);
  }
}

try { await main(); } catch (error) {
  console.error(error.stack ?? String(error));
  process.exitCode = 70;
}
