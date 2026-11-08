// Compare the two capture representations.
// Saved bytes and fixed literals are oracles.
import assert from 'node:assert/strict';
import * as fs from 'node:fs';
import {join} from 'node:path';
import {createHash} from 'node:crypto';

const LIMIT = 16 * 1024 * 1024;
const TOTAL = 128 * 1024 * 1024;
const CASES = '/workspace/thorium/tools/qualification/rommem/cases.dat';
const WORK = '/workspace/scratch/r814ctl1.wrk';
const digest = bytes => createHash('sha256').update(bytes).digest('hex');
const result = {state: 'INCOMPLETE_REVIEW_REQUIRED', runtimeAuthority: false,
  nativeIntegration: false, nativeApiCalls: 0, compilerImported: false,
  pid: process.pid, ppid: process.ppid, guard: process.env.ORIGO_GUARD,
  argv: process.argv, execArgv: process.execArgv, nodeOptions: process.env.NODE_OPTIONS,
  rows: [], complete: false};

// Each factory has private counters. These
// names never perform filesystem I/O.
function shim(initial, id) {
  const io = {open: 0, write: 0, fsync: 0, close: 0};
  let opened = false;
  return {
    io,
    openSync(path, flags, mode) {
      assert.equal(path, join('/synthetic', id + '.dat'), 'shim exact destination');
      assert.equal(flags, 'wx', 'shim exclusive flags');
      assert.equal(mode, 0o600, 'shim exact mode');
      assert.equal(io.open, 0, 'shim one open');
      opened = true; io.open++; return 1;
    },
    writeFileSync(fd, bytes) {
      assert.ok(opened && fd === 1 && Buffer.isBuffer(bytes), 'shim full Buffer');
      assert.equal(io.write, 0, 'shim one write'); io.write++;
    },
    fsyncSync(fd) {
      assert.ok(opened && fd === 1 && io.write === 1, 'shim fsync after write');
      assert.equal(io.fsync, 0, 'shim one fsync'); io.fsync++;
    },
    closeSync(fd) {
      assert.ok(opened && fd === 1, 'shim close owned descriptor');
      assert.equal(io.close, 0, 'shim one close'); io.close++; opened = false;
    },
  };
}

function oldFactory(initial, id) {
  let written = initial;
  const io = shim(initial, id);
  const {openSync, writeFileSync, fsyncSync, closeSync} = io;
function serial(value) {
  let nodes = 0;
  const active = new Set();
  function convert(item, depth) {
    assert.ok(++nodes <= 1000000 && depth <= 128, 'finite capture value');
    if (item === null || typeof item === 'string' || typeof item === 'boolean') return item;
    if (typeof item === 'number') {
      assert.ok(Number.isSafeInteger(item), 'exact finite integer');
      return item;
    }
    assert.ok(typeof item === 'object' && !active.has(item), 'acyclic capture record');
    if (item instanceof Uint8Array) return {$type: 'Uint8Array', encoding: 'base64',
      byteLength: item.byteLength, data: Buffer.from(item).toString('base64')};
    assert.ok(Array.isArray(item) || Object.getPrototypeOf(item) === Object.prototype ||
      Object.getPrototypeOf(item) === null, 'plain record or array');
    active.add(item);
    let output;
    if (Array.isArray(item)) {
      assert.equal(Object.keys(item).length, item.length, 'dense ordinary array');
      output = item.map(child => convert(child, depth + 1));
    } else {
      output = Object.create(null);
      for (const [key, child] of Object.entries(item)) {
        if (child === undefined) {
          assert.equal(key, 'source', 'only the optional source may be absent');
        } else output[key] = convert(child, depth + 1);
      }
    }
    active.delete(item);
    return output;
  }
  return Buffer.from(JSON.stringify(convert(value, 0), null, 2) + '\n');
}

function put(directory, name, bytes) {
  if (typeof bytes === 'string') bytes = Buffer.from(bytes);
  assert.ok(Buffer.isBuffer(bytes) && bytes.length <= LIMIT && written + bytes.length <= TOTAL,
    'complete encoded capture size');
  const fd = openSync(join(directory, name), 'wx', 0o600);
  try { writeFileSync(fd, bytes); fsyncSync(fd); } finally { closeSync(fd); }
  written += bytes.length;
}

  return {serial, put, status: () => ({written, io: {...io.io}})};
}

function proposedFactory(initial, id) {
  let written = initial;
  const io = shim(initial, id);
  const {openSync, writeFileSync, fsyncSync, closeSync} = io;
function serial(value) {
  let nodes = 0;
  const active = new Set();
  const chunks = [];
  let staged = '';
  let encoded = 0;
  function flush() {
    assert.ok(staged.length <= 16384, 'bounded capture staging');
    if (!staged.length) return;
    const bytes = Buffer.from(staged);
    assert.ok(bytes.length <= 65536, 'bounded capture chunk');
    assert.ok(encoded + bytes.length <= LIMIT, 'complete encoded capture size');
    chunks.push(bytes);
    encoded += bytes.length;
    staged = '';
  }
  function token(text) {
    let offset = 0;
    while (offset < text.length) {
      if (staged.length === 16384) flush();
      let end = Math.min(text.length, offset + 16384 - staged.length);
      // Keep a UTF-16 pair in one conversion.
      if (end < text.length && end > offset &&
          text.charCodeAt(end - 1) >= 0xd800 && text.charCodeAt(end - 1) <= 0xdbff &&
          text.charCodeAt(end) >= 0xdc00 && text.charCodeAt(end) <= 0xdfff) end--;
      if (end === offset) { flush(); continue; }
      staged += text.slice(offset, end);
      offset = end;
      assert.ok(staged.length <= 16384, 'bounded capture staging');
    }
  }
  function indent(depth) { token('  '.repeat(depth)); }
  function tag(item, depth) {
    const byteLength = item.byteLength;
    const data = Buffer.from(item).toString('base64');
    const fields = [['$type', 'Uint8Array'], ['encoding', 'base64'],
      ['byteLength', byteLength], ['data', data]];
    token('{\n');
    for (let index = 0; index < fields.length; index++) {
      indent(depth + 1);
      token(JSON.stringify(fields[index][0]) + ': ');
      token(JSON.stringify(fields[index][1]));
      token(index + 1 === fields.length ? '\n' : ',\n');
    }
    indent(depth); token('}');
  }
  function convert(item, depth) {
    assert.ok(++nodes <= 1000000 && depth <= 128, 'finite capture value');
    if (item === null || typeof item === 'string' || typeof item === 'boolean') {
      token(JSON.stringify(item)); return;
    }
    if (typeof item === 'number') {
      assert.ok(Number.isSafeInteger(item), 'exact finite integer');
      token(JSON.stringify(item)); return;
    }
    assert.ok(typeof item === 'object' && !active.has(item), 'acyclic capture record');
    if (item instanceof Uint8Array) { tag(item, depth); return; }
    assert.ok(Array.isArray(item) || Object.getPrototypeOf(item) === Object.prototype ||
      Object.getPrototypeOf(item) === null, 'plain record or array');
    active.add(item);
    if (Array.isArray(item)) {
      assert.equal(Object.keys(item).length, item.length, 'dense ordinary array');
      const length = item.length;
      token(length ? '[\n' : '[]');
      for (let index = 0; index < length; index++) {
        indent(depth + 1);
        // Match map's captured length and
        // per-index presence checks.
        if (index in item) convert(item[index], depth + 1);
        else token('null');
        token(index + 1 === length ? '\n' : ',\n');
      }
      if (length) { indent(depth); token(']'); }
    } else {
      // Capture entry values once, before
      // visiting their child records.
      const entries = Object.entries(item);
      let count = 0;
      token('{');
      for (const [key, child] of entries) {
        if (child === undefined) {
          assert.equal(key, 'source', 'only the optional source may be absent');
        } else {
          token(count++ ? ',\n' : '\n');
          indent(depth + 1); token(JSON.stringify(key) + ': ');
          convert(child, depth + 1);
        }
      }
      if (count) { token('\n'); indent(depth); }
      token('}');
    }
    active.delete(item);
  }
  convert(value, 0);
  token('\n'); flush();
  const bytes = Buffer.concat(chunks, encoded);
  chunks.length = 0;
  return bytes;
}

function put(directory, name, bytes) {
  if (typeof bytes === 'string') bytes = Buffer.from(bytes);
  assert.ok(Buffer.isBuffer(bytes) && bytes.length <= LIMIT && written + bytes.length <= TOTAL,
    'complete encoded capture size');
  const fd = openSync(join(directory, name), 'wx', 0o600);
  try { writeFileSync(fd, bytes); fsyncSync(fd); } finally { closeSync(fd); }
  written += bytes.length;
}

  return {serial, put, status: () => ({written, io: {...io.io}})};
}

const EXPECTED_ARGV = ["/opt/tool/runtime/dependencies/node/bin/node", "/workspace/thorium/tools/qualification/rommem/check.mjs", "/workspace/thorium/tools/qualification/rommem/cases.dat", "/workspace/scratch/r814ctl1.wrk"];
const EXPECTED_EXECARGV = ["--permission", "--allow-fs-read=/workspace/thorium/tools/qualification/rommem", "--allow-fs-read=/opt/tool/runtime/dependencies/node/bin/node", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/probe/project.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/probe/generat.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/probe/native.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/probe/map.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/probe/symbols.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/final/project.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/final/generat.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/final/native.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/final/map.dat", "--allow-fs-read=/workspace/scratch/p5-dbe53-rom81403/capture/final/symbols.dat", "--allow-fs-write=/workspace/scratch/r814ctl1.wrk"];
const EXPECTED_IDS = ["S01", "S02", "S03", "S04", "S05", "S06", "S07", "S08", "S09", "S10", "P01", "P02", "P03", "P04", "P05", "P06", "P07", "P08", "P09", "P10", "P11", "P12", "P13", "P14", "P15", "P16", "P17", "P18", "P19", "P20", "P21", "P22", "P23", "P24", "P25", "P26", "P27", "P28", "P29", "P30", "P31", "P32", "N01", "N02", "N03", "N04", "N05", "N06", "N07", "N08", "N09", "N10", "N11", "N12", "N13", "N14", "N15", "N16", "N17", "N18", "N19", "N20", "C01", "C02", "C03", "C04", "C05", "C06", "C07", "C08", "C09", "C10", "C11", "C12", "C13", "C14", "C15", "C16"];
const CASE_SHA256 = "bd76134993d42bf361e5c448934f68cea962fd58e65bebbfef9c6e7f7d2c25ea";
// Rebuild every input for each candidate.
// This includes mutable getter fixtures.
function construct(id, spec) {
  let reads = 0, hooks = 0, value;
  let post = () => ({});
  switch (id) {
    case 'S01': case 'S02': case 'S03': case 'S04': case 'S05':
    case 'S06': case 'S07': case 'S08': case 'S09': case 'S10': {
      const raw = fs.readFileSync(spec.path);
      assert.equal(raw.length, spec.oracle.bytes, 'saved exact length');
      assert.equal(digest(raw), spec.oracle.sha256, 'saved exact hash');
      value = JSON.parse(raw.toString('utf8'), (_key, item) => {
        if (item === null || typeof item !== 'object' || !Object.hasOwn(item, '$type')) return item;
        assert.deepEqual(Object.keys(item), ['$type', 'encoding', 'byteLength', 'data'], 'exact saved tag keys');
        assert.equal(item.$type, 'Uint8Array', 'exact saved tag type');
        assert.equal(item.encoding, 'base64', 'exact saved tag encoding');
        assert.ok(Number.isSafeInteger(item.byteLength) && item.byteLength >= 0, 'saved byte length');
        assert.equal(typeof item.data, 'string', 'saved base64 text');
        const bytes = Buffer.from(item.data, 'base64');
        assert.equal(bytes.length, item.byteLength, 'saved decoded length');
        assert.equal(bytes.toString('base64'), item.data, 'canonical saved base64');
        return new Uint8Array(bytes);
      });
      return {value, post, original: raw};
    }
    case 'P01': value = null; break;
    case 'P02': value = false; break;
    case 'P03': value = true; break;
    case 'P04': case 'C07': case 'C08': value = 0; break;
    case 'P05': value = -0; break;
    case 'P06': value = 9007199254740991; break;
    case 'P07': value = -9007199254740991; break;
    case 'P08': value = ''; break;
    case 'P09': value = String.fromCharCode(34,92,47,0,8,9,10,12,13,31); break;
    case 'P10': value = String.fromCharCode(233,8364,55357,56832,8232,8233); break;
    case 'P11': value = String.fromCharCode(55296); break;
    case 'P12': value = String.fromCharCode(56320); break;
    case 'P13': value = []; break;
    case 'P14': value = {}; break;
    case 'P15': value = {source: undefined}; break;
    case 'P16': value = {a: 1, source: undefined, b: 2}; break;
    case 'P17': value = {source: null}; break;
    case 'P18': value = Object.create(null); value.__proto__ = 1; value.constructor = 'x'; break;
    case 'P19': value = {}; value['10'] = 10; value['2'] = 2; value['01'] = 1;
      value.b = 4; value.a = 5; break;
    case 'P20': value = {a: 1}; value[Symbol('x')] = 99; break;
    case 'P21': { const child = {v: 7}; value = {left: child, right: child}; break; }
    case 'P22': value = new Uint8Array(); break;
    case 'P23': value = Uint8Array.from({length: 256}, (_, index) => index); break;
    case 'P24': value = new Uint8Array([99,0,255,88]).subarray(1,3); break;
    case 'P25': { const t = new Uint8Array([1,2,3]); value = [{buf: t}, {buf: t}]; break; }
    case 'P26': case 'P27':
      value = new Array(2); value[1] = 7; value.x = 9;
      if (id === 'P27') {
        const prototype = Object.create(Array.prototype); prototype[0] = 3;
        Object.setPrototypeOf(value, prototype);
      }
      break;
    case 'P28':
      value = {};
      Object.defineProperty(value, 'a', {enumerable: true, get() { reads++; value.b = 9; return reads; }});
      value.b = 2; post = () => ({getterReads: reads, b: value.b}); break;
    case 'P29': case 'P30': case 'P31':
      value = new Array(2);
      Object.defineProperty(value, '0', {enumerable: true, get() {
        reads++;
        if (id === 'P29') value[1] = 9;
        else if (id === 'P30') { delete value[1]; value.x = 9; }
        else value.push(9);
        return 3;
      }});
      value[1] = 7;
      post = () => id === 'P29' ? {getterReads: reads, length: value.length, index1: value[1]}
        : id === 'P30' ? {getterReads: reads, length: value.length, hasIndex1: 1 in value, x: value.x}
          : {getterReads: reads, length: value.length, index2: value[2]};
      break;
    case 'P32':
      value = new Uint8Array([1,2]);
      value.toJSON = () => { hooks++; throw new Error('unexpected toJSON'); };
      post = () => ({hookCalls: hooks}); break;
    case 'N01': value = 9007199254740992; break;
    case 'N02': value = -9007199254740992; break;
    case 'N03': value = 0.5; break;
    case 'N04': value = NaN; break;
    case 'N05': value = Infinity; break;
    case 'N06': value = -Infinity; break;
    case 'N07': value = undefined; break;
    case 'N08': value = 1n; break;
    case 'N09': value = () => 1; break;
    case 'N10': value = Symbol('x'); break;
    case 'N11': value = {bad: undefined}; break;
    case 'N12': value = [undefined]; break;
    case 'N13': value = {}; value.self = value; break;
    case 'N14': value = new Date(0); break;
    case 'N15': value = new Map(); break;
    case 'N16': value = new Set(); break;
    case 'N17': value = new Number(1); break;
    case 'N18': value = new (class Box {})(); break;
    case 'N19': value = new Array(2); value[1] = 7; break;
    case 'N20': value = {source: () => 1}; break;
    case 'C01': case 'C02': case 'C09':
      value = id === 'C09' ? new Uint8Array() : 0;
      for (let index = 0; index < (id === 'C02' ? 129 : 128); index++) value = [value];
      break;
    case 'C03': value = new Array(999999).fill(0); break;
    case 'C04': value = new Array(1000000).fill(0); break;
    case 'C05': value = 'a'.repeat(16777213); break;
    case 'C06': value = 'a'.repeat(16777214); break;
    case 'C10': value = 'a'.repeat(16382) + String.fromCharCode(55357,56832,98); break;
    case 'C11': value = 'a'.repeat(65534) + String.fromCharCode(55357,56832,98); break;
    case 'C12': value = 'a'.repeat(16382) + String.fromCharCode(55296,122,56320); break;
    case 'C13': value = 'a'.repeat(65534) + String.fromCharCode(55296,122,56320); break;
    case 'C14': value = new Array(999998).fill(0); value.push(new Uint8Array()); break;
    case 'C15': value = String.fromCharCode(233).repeat(8388606) + 'a'; break;
    case 'C16': value = String.fromCharCode(233).repeat(8388607); break;
    default: assert.fail('unallocated case');
  }
  return {value, post};
}
function errorRecord(error) {
  return {name: error?.name, code: error?.code, message: String(error?.message ?? error),
    stack: String(error?.stack ?? ''), actual: error?.actual, expected: error?.expected,
    operator: error?.operator, assertion: error instanceof assert.AssertionError};
}
function attempt(spec, candidate, row) {
  let factory, built, bytes, caught = null;
  try {
    built = construct(spec.id, spec);
    factory = candidate === 'old' ? oldFactory(spec.initialWritten, spec.id)
      : proposedFactory(spec.initialWritten, spec.id);
    row.phase = 'serial'; bytes = factory.serial(built.value);
    assert.ok(Buffer.isBuffer(bytes), 'complete returned Buffer');
    row.buffer = {bytes: bytes.length, sha256: digest(bytes)};
    const oracle = spec.oracle ?? spec.attemptedEncodingOracle;
    if (oracle) {
      assert.equal(bytes.length, oracle.bytes, 'exact oracle length');
      assert.equal(row.buffer.sha256, oracle.sha256, 'exact oracle hash');
      if (oracle.hex !== undefined) assert.ok(bytes.equals(Buffer.from(oracle.hex, 'hex')), 'complete fixed hex bytes');
      if (built.original) assert.ok(bytes.equals(built.original), 'complete saved original bytes');
      row.bytesEqualOracle = true;
    }
    row.phase = 'put'; factory.put('/synthetic', spec.id + '.dat', bytes);
  } catch (error) { caught = error; row.error = errorRecord(error); }
  if (factory) Object.assign(row, factory.status());
  if (built) row.postconditions = built.post();
  if (spec.expect === 'specific_assertion_refusal') {
    assert.ok(caught instanceof assert.AssertionError && caught.code === spec.assertionCode &&
      caught.message.startsWith(spec.messageStartsWith), 'specific assertion refusal required');
    const allowed = spec.allowedRefusalPhase;
    assert.ok(row.phase === allowed ||
      (allowed === 'old:put; proposed:serial_or_put' &&
        (candidate === 'old' ? row.phase === 'put' : ['serial', 'put'].includes(row.phase))),
      'exact refusal phase');
    for (const [key, value] of Object.entries(spec.expectedAssertionFields ?? {})) assert.equal(caught[key], value);
  } else {
    if (caught) throw caught;
    assert.equal(row.phase, 'put', 'complete put reached');
    assert.equal(row.bytesEqualOracle, true, 'complete byte oracle');
  }
  assert.deepEqual(row.io, spec.expectedIo, 'exact shim counts');
  assert.equal(row.written, spec.expectedWritten, 'exact final written');
  assert.deepEqual(row.postconditions, spec.expectedPostconditions ?? {}, 'exact getter and hook effects');
  row.matched = true;
  return row;
}

let failure = null;
try {
  assert.deepEqual(process.argv, EXPECTED_ARGV, 'exact control argv');
  assert.deepEqual(process.execArgv, EXPECTED_EXECARGV, 'exact control execArgv');
  assert.equal(process.env.NODE_OPTIONS, '--max-old-space-size=64', 'exact inherited heap');
  assert.match(process.env.ORIGO_GUARD ?? '', /^[1-9][0-9]*$/, 'numeric guard parent');
  assert.equal(Number(process.env.ORIGO_GUARD), process.ppid, 'actual guard parent');
  assert.equal(process.permission.has('child'), false, 'child denied');
  assert.equal(process.permission.has('worker'), false, 'worker denied');
  result.childDenied = true; result.workerDenied = true;
  const raw = fs.readFileSync(CASES);
  assert.ok(raw.length <= 65536, 'fixed case source bound');
  assert.equal(digest(raw), CASE_SHA256, 'fixed case source identity');
  const cases = JSON.parse(raw.toString('utf8'));
  const specs = [...cases.savedCases, ...cases.syntheticCases];
  assert.deepEqual(specs.map(spec => spec.id), EXPECTED_IDS, 'exact ordered cases');
  assert.deepEqual(cases.candidateOrder, ['old', 'proposed'], 'exact candidates');
  for (const spec of specs) {
    const row = {id: spec.id, attempts: []}; result.rows.push(row);
    for (const candidate of ['old', 'proposed']) {
      result.active = {id: spec.id, candidate};
      const observation = {candidate, initialWritten: spec.initialWritten, phase: 'construct', matched: false};
      row.attempts.push(observation);
      attempt(spec, candidate, observation);
    }
  }
  result.counts = {cases: 78, attempts: 156, completeBufferPut: 0, specificRefusals: 0,
    io: {open: 0, write: 0, fsync: 0, close: 0}};
  for (const row of result.rows) for (const attempt of row.attempts) {
    if (attempt.error) result.counts.specificRefusals++;
    else result.counts.completeBufferPut++;
    for (const key of Object.keys(result.counts.io)) result.counts.io[key] += attempt.io[key];
  }
  assert.equal(result.counts.completeBufferPut, 106); assert.equal(result.counts.specificRefusals, 50);
  assert.deepEqual(result.counts.io, {open: 106, write: 106, fsync: 106, close: 106});
  result.state = 'FINITE_SERIALIZER_CONTROL_COMPLETE_REVIEW_REQUIRED'; result.complete = true;
} catch (error) {
  failure = errorRecord(error); result.failure = failure; process.exitCode = 1;
}
const raw = Buffer.from(JSON.stringify(result, null, 2) + '\n');
assert.ok(raw.length <= 262144, 'complete result bound');
const fd = fs.openSync(join(WORK, 'result.dat'),
  fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_EXCL | fs.constants.O_SYNC, 0o600);
try {
  let offset = 0;
  while (offset < raw.length) {
    const count = fs.writeSync(fd, raw, offset, raw.length - offset);
    assert.ok(count > 0, 'complete result progress'); offset += count;
  }
} finally { fs.closeSync(fd); }
const summary = JSON.stringify({kind: 'ROMMEM_CONTROL', pid: process.pid, ppid: process.ppid,
  guard: process.env.ORIGO_GUARD, complete: result.complete, cases: result.rows.length,
  resultBytes: raw.length, resultSha256: digest(raw), nativeApiCalls: 0, compilerImported: false});
assert.ok(Buffer.byteLength(summary + '\n') <= 512, 'summary bound');
console.log(summary);
